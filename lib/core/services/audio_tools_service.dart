import 'dart:io';

import 'package:path/path.dart' as p;

import '../utils/path_utils.dart';
import '../utils/time_formatter.dart';
import 'binary_locator.dart';
import 'task_engine.dart';

/// 檔案健檢單項結果。
class HealthCheckResult {
  const HealthCheckResult({
    required this.filePath,
    required this.isHealthy,
    required this.issues,
    this.durationMs,
    this.sizeBytes = 0,
  });

  final String filePath;
  final bool isHealthy;
  final List<String> issues;
  final int? durationMs;
  final int sizeBytes;

  String get summary => isHealthy ? '正常' : issues.join('；');
}

/// 單一音訊片段（由靜音偵測計算出的起訖時間，單位毫秒）。
class AudioSegment {
  const AudioSegment({required this.startMs, required this.endMs});

  final int startMs;
  final int endMs;

  int get durationMs => endMs - startMs;
}

/// Wave 2 & Wave 3 音訊工具共用 FFmpeg 封裝與純函數輔助器。
class AudioToolsService {
  AudioToolsService({required this._taskEngine, String? ffmpegPath})
    : _ffmpegPathOverride = ffmpegPath;

  final TaskEngine _taskEngine;
  final String? _ffmpegPathOverride;

  String get _ffmpegPath =>
      _ffmpegPathOverride ?? BinaryLocator.resolveFfmpeg();

  // ---------------------------------------------------------------------------
  // 純函數輔助器（便於單元測試）
  // ---------------------------------------------------------------------------

  /// 從檔名自動解析曲目編號與標題（例如 `01 - My Song.mp3`、`02_開場.mp3`、`3. Track.mp3`）。
  static ({int? trackNumber, String title}) parseTrackAndTitleFromFilename(
    String fileName,
  ) {
    final stem = p.basenameWithoutExtension(fileName).trim();
    final match = RegExp(r'^(\d{1,3})\s*[-._、\s]\s*(.+)$').firstMatch(stem);
    if (match != null) {
      return (
        trackNumber: int.tryParse(match.group(1)!),
        title: match.group(2)!.trim(),
      );
    }
    return (trackNumber: null, title: stem);
  }

  /// 組裝 ID3 批次編輯參數（支援替換內嵌封面圖並保留音訊流無損拷貝）。
  static List<String> buildId3EditArgs({
    required String inputPath,
    required String outputPath,
    required Map<String, String> tags,
    String? coverImagePath,
  }) {
    final hasCover = coverImagePath != null && coverImagePath.trim().isNotEmpty;
    return <String>[
      '-hide_banner',
      '-loglevel',
      'error',
      '-y',
      '-i',
      inputPath,
      if (hasCover) ...<String>['-i', coverImagePath],
      '-map',
      '0:a:0',
      if (hasCover) ...<String>['-map', '1:v:0'] else ...<String>[
        '-map',
        '0:v?',
      ],
      '-map_metadata',
      '0',
      '-c:a',
      'copy',
      '-c:v',
      'copy',
      if (hasCover) ...<String>[
        '-disposition:v:0',
        'attached_pic',
        '-metadata:s:v',
        'title=Album cover',
        '-metadata:s:v',
        'comment=Cover (front)',
      ],
      '-id3v2_version',
      '3',
      for (final entry in tags.entries) ...<String>[
        '-metadata',
        '${entry.key}=${entry.value}',
      ],
      outputPath,
    ];
  }

  /// 組裝音質規格批次轉換參數（保留 metadata 與封面）。
  static List<String> buildConvertFormatArgs({
    required String inputPath,
    required String outputPath,
    required int bitrateKbps,
    int? sampleRateHz,
    int? channels,
  }) {
    return <String>[
      '-hide_banner',
      '-loglevel',
      'error',
      '-y',
      '-i',
      inputPath,
      '-map',
      '0:a:0',
      '-map',
      '0:v?',
      '-map_metadata',
      '0',
      '-id3v2_version',
      '3',
      '-c:v',
      'copy',
      if (sampleRateHz != null) ...<String>['-ar', '$sampleRateHz'],
      if (channels != null) ...<String>['-ac', '$channels'],
      '-c:a',
      'libmp3lame',
      '-b:a',
      '${bitrateKbps}k',
      outputPath,
    ];
  }

  /// 組裝頭尾靜音自動裁切濾鏡字串（使用 `areverse` 雙向切除前後靜音）。
  static String buildTrimSilenceFilter({
    double thresholdDb = -40.0,
    double minDurationSec = 0.5,
  }) {
    final db = thresholdDb.toStringAsFixed(1);
    final dur = minDurationSec.toStringAsFixed(2);
    return 'silenceremove=start_periods=1:start_duration=$dur:start_threshold=${db}dB:detection=peak,'
        'areverse,'
        'silenceremove=start_periods=1:start_duration=$dur:start_threshold=${db}dB:detection=peak,'
        'areverse';
  }

  /// 組裝 `atempo` 濾鏡鏈（支援超出 0.5~2.0 的安全串接）。
  static String buildAtempoFilter(double speed) {
    final clamped = speed.clamp(0.25, 4.0);
    final filters = <String>[];
    var remaining = clamped;
    while (remaining > 2.0) {
      filters.add('atempo=2.0');
      remaining /= 2.0;
    }
    while (remaining < 0.5) {
      filters.add('atempo=0.5');
      remaining *= 2.0;
    }
    if ((remaining - 1.0).abs() > 0.001 || filters.isEmpty) {
      filters.add('atempo=${remaining.toStringAsFixed(3)}');
    }
    return filters.join(',');
  }

  /// 解析剪輯時間輸入（支援 `HH:MM:SS`、`MM:SS` 或純秒數如 `12.5`）。
  static double? parseTimeToSeconds(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    if (!text.contains(':')) {
      final sec = double.tryParse(text);
      return (sec != null && sec >= 0) ? sec : null;
    }
    final parts = text
        .split(':')
        .map((e) => double.tryParse(e.trim()))
        .toList();
    if (parts.any((e) => e == null || e < 0)) return null;
    if (parts.length == 2) {
      return parts[0]! * 60 + parts[1]!;
    }
    if (parts.length == 3) {
      return parts[0]! * 3600 + parts[1]! * 60 + parts[2]!;
    }
    return null;
  }

  /// 組裝無損剪輯／淡入淡出／變速參數（無濾鏡且倍速為 1.0 時自動採無損 `-c copy`）。
  static List<String> buildEditTrimFadeArgs({
    required String inputPath,
    required String outputPath,
    double? startSec,
    double? endSec,
    double fadeInSec = 0,
    double fadeOutSec = 0,
    double speed = 1.0,
    int? sourceDurationMs,
    int bitrateKbps = 192,
  }) {
    final needsSpeed = (speed - 1.0).abs() > 0.001;
    final needsFadeIn = fadeInSec > 0.01;
    final needsFadeOut = fadeOutSec > 0.01;
    final needsReencode = needsSpeed || needsFadeIn || needsFadeOut;

    final filters = <String>[];
    if (needsFadeIn) {
      filters.add('afade=t=in:st=0:d=${fadeInSec.toStringAsFixed(2)}');
    }
    if (needsFadeOut) {
      final effectiveStart = startSec ?? 0;
      final totalSec =
          endSec ??
          (sourceDurationMs != null ? sourceDurationMs / 1000.0 : 0.0);
      final clipLen = totalSec - effectiveStart;
      if (clipLen > fadeOutSec) {
        final fadeStart = (clipLen - fadeOutSec).clamp(0.0, double.infinity);
        filters.add(
          'afade=t=out:st=${fadeStart.toStringAsFixed(2)}:d=${fadeOutSec.toStringAsFixed(2)}',
        );
      }
    }
    if (needsSpeed) {
      filters.add(buildAtempoFilter(speed));
    }

    return <String>[
      '-hide_banner',
      '-loglevel',
      'error',
      '-y',
      if (startSec != null && startSec > 0) ...<String>[
        '-ss',
        startSec.toStringAsFixed(3),
      ],
      if (endSec != null && endSec > 0) ...<String>[
        '-to',
        endSec.toStringAsFixed(3),
      ],
      '-i',
      inputPath,
      '-map',
      '0:a:0',
      '-map',
      '0:v?',
      '-map_metadata',
      '0',
      '-id3v2_version',
      '3',
      '-c:v',
      'copy',
      if (needsReencode) ...<String>[
        '-af',
        filters.join(','),
        '-c:a',
        'libmp3lame',
        '-b:a',
        '${bitrateKbps}k',
      ] else ...<String>['-c:a', 'copy'],
      outputPath,
    ];
  }

  /// 解析 `ffmpeg silencedetect` 輸出，回傳非靜音分段清單。
  static List<AudioSegment> parseSilenceSegments({
    required String stderr,
    required int totalDurationMs,
    int minSegmentMs = 500,
  }) {
    if (totalDurationMs <= 0) return const <AudioSegment>[];
    final startRe = RegExp(r'silence_start:\s*([0-9.]+)');
    final endRe = RegExp(r'silence_end:\s*([0-9.]+)');

    final silences = <({int startMs, int endMs})>[];
    int? pendingStart;

    for (final line in stderr.split('\n')) {
      final sm = startRe.firstMatch(line);
      if (sm != null) {
        pendingStart = (double.parse(sm.group(1)!) * 1000).round();
        continue;
      }
      final em = endRe.firstMatch(line);
      if (em != null) {
        final endMs = (double.parse(em.group(1)!) * 1000).round();
        final startMs = pendingStart ?? 0;
        silences.add((startMs: startMs, endMs: endMs));
        pendingStart = null;
      }
    }
    if (pendingStart != null) {
      silences.add((startMs: pendingStart, endMs: totalDurationMs));
    }

    if (silences.isEmpty) {
      return <AudioSegment>[AudioSegment(startMs: 0, endMs: totalDurationMs)];
    }

    final segments = <AudioSegment>[];
    var cursor = 0;
    for (final s in silences) {
      if (s.startMs - cursor >= minSegmentMs) {
        segments.add(AudioSegment(startMs: cursor, endMs: s.startMs));
      }
      if (s.endMs > cursor) cursor = s.endMs;
    }
    if (totalDurationMs - cursor >= minSegmentMs) {
      segments.add(AudioSegment(startMs: cursor, endMs: totalDurationMs));
    }
    return segments;
  }

  /// 產生健檢報告 TXT 文字。
  static String buildHealthReportTxt(List<HealthCheckResult> results) {
    final unhealthy = results.where((r) => !r.isHealthy).length;
    final buf = StringBuffer()
      ..writeln('音律工坊 · SonicCraft 檔案健檢報告')
      ..writeln(
        '總計：${results.length} 檔｜正常：${results.length - unhealthy}｜異常：$unhealthy',
      )
      ..writeln('------------------------------------------------------------');
    for (final r in results) {
      final dur = r.durationMs != null
          ? TimeFormatter.formatDurationMs(r.durationMs!)
          : '--:--:--';
      buf.writeln(
        '[${r.isHealthy ? '正常' : '異常'}] ${r.filePath} ($dur) — ${r.summary}',
      );
    }
    return buf.toString();
  }

  /// 產生健檢報告 CSV 文字（UTF-8 無 BOM，安全跳脫引號）。
  static String buildHealthReportCsv(List<HealthCheckResult> results) {
    String q(String v) => '"${v.replaceAll('"', '""')}"';
    final buf = StringBuffer()..writeln('狀態,檔案路徑,大小(bytes),時長,問題說明');
    for (final r in results) {
      final dur = r.durationMs != null
          ? TimeFormatter.formatDurationMs(r.durationMs!)
          : '';
      buf.writeln(
        '${q(r.isHealthy ? '正常' : '異常')},${q(r.filePath)},${r.sizeBytes},${q(dur)},${q(r.summary)}',
      );
    }
    return buf.toString();
  }

  // ---------------------------------------------------------------------------
  // 執行方法（一律走安全 .tmp.mp3 原子替換 + 低優先權參數陣列）
  // ---------------------------------------------------------------------------

  Future<void> _runAtomicFfmpeg({
    required String targetPath,
    required List<String> Function(String effectiveTempPath) argsBuilder,
    required String errorLabel,
    bool Function()? isCancelled,
    void Function(Process process)? onProcessStarted,
  }) async {
    final dir = Directory(p.dirname(targetPath));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final tempPath = PathUtils.buildTempMp3Path(targetPath);
    final args = argsBuilder(tempPath);

    try {
      final result = await _taskEngine.runLowPriorityCommand(
        _ffmpegPath,
        args,
        onProcessStarted: onProcessStarted,
      );
      if (isCancelled?.call() == true) {
        await PathUtils.safeDelete(tempPath);
        return;
      }
      if (result.exitCode != 0) {
        await PathUtils.safeDelete(tempPath);
        final err = (result.stderr as String? ?? '').trim();
        throw ProcessException(
          _ffmpegPath,
          args,
          err.isEmpty ? errorLabel : err,
          result.exitCode,
        );
      }
      await PathUtils.atomicReplaceFile(
        tempPath: tempPath,
        targetPath: targetPath,
      );
    } catch (_) {
      await PathUtils.safeDelete(tempPath);
      rethrow;
    }
  }

  Future<void> editId3Tags({
    required String inputPath,
    required String outputPath,
    required Map<String, String> tags,
    String? coverImagePath,
    bool Function()? isCancelled,
    void Function(Process process)? onProcessStarted,
  }) => _runAtomicFfmpeg(
    targetPath: outputPath,
    errorLabel: '寫入 ID3 標籤失敗',
    isCancelled: isCancelled,
    onProcessStarted: onProcessStarted,
    argsBuilder: (temp) => buildId3EditArgs(
      inputPath: inputPath,
      outputPath: temp,
      tags: tags,
      coverImagePath: coverImagePath,
    ),
  );

  Future<void> convertFormat({
    required String inputPath,
    required String outputPath,
    required int bitrateKbps,
    int? sampleRateHz,
    int? channels,
    bool Function()? isCancelled,
    void Function(Process process)? onProcessStarted,
  }) => _runAtomicFfmpeg(
    targetPath: outputPath,
    errorLabel: '轉換音質規格失敗',
    isCancelled: isCancelled,
    onProcessStarted: onProcessStarted,
    argsBuilder: (temp) => buildConvertFormatArgs(
      inputPath: inputPath,
      outputPath: temp,
      bitrateKbps: bitrateKbps,
      sampleRateHz: sampleRateHz,
      channels: channels,
    ),
  );

  Future<void> trimSilence({
    required String inputPath,
    required String outputPath,
    double thresholdDb = -40.0,
    double minDurationSec = 0.5,
    int bitrateKbps = 192,
    bool Function()? isCancelled,
    void Function(Process process)? onProcessStarted,
  }) => _runAtomicFfmpeg(
    targetPath: outputPath,
    errorLabel: '頭尾靜音裁切失敗',
    isCancelled: isCancelled,
    onProcessStarted: onProcessStarted,
    argsBuilder: (temp) => <String>[
      '-hide_banner',
      '-loglevel',
      'error',
      '-y',
      '-i',
      inputPath,
      '-map',
      '0:a:0',
      '-map',
      '0:v?',
      '-map_metadata',
      '0',
      '-id3v2_version',
      '3',
      '-c:v',
      'copy',
      '-af',
      buildTrimSilenceFilter(
        thresholdDb: thresholdDb,
        minDurationSec: minDurationSec,
      ),
      '-c:a',
      'libmp3lame',
      '-b:a',
      '${bitrateKbps}k',
      temp,
    ],
  );

  Future<int> splitBySilence({
    required String inputPath,
    required String outputBaseDir,
    required int totalDurationMs,
    double thresholdDb = -40.0,
    double minSilenceSec = 1.5,
    bool Function()? isCancelled,
    void Function(Process process)? onProcessStarted,
  }) async {
    final detectArgs = <String>[
      '-hide_banner',
      '-i',
      inputPath,
      '-af',
      'silencedetect=noise=${thresholdDb.toStringAsFixed(1)}dB:d=${minSilenceSec.toStringAsFixed(2)}',
      '-f',
      'null',
      '-',
    ];
    final detectRes = await _taskEngine.runLowPriorityCommand(
      _ffmpegPath,
      detectArgs,
      onProcessStarted: onProcessStarted,
    );
    if (isCancelled?.call() == true) return 0;

    final segments = parseSilenceSegments(
      stderr: detectRes.stderr as String? ?? '',
      totalDurationMs: totalDurationMs,
    );
    final stem = p.basenameWithoutExtension(inputPath);
    if (!await Directory(outputBaseDir).exists()) {
      await Directory(outputBaseDir).create(recursive: true);
    }

    var written = 0;
    for (var i = 0; i < segments.length; i++) {
      if (isCancelled?.call() == true) break;
      final seg = segments[i];
      final partName = '${stem}_part${(i + 1).toString().padLeft(2, '0')}.mp3';
      final targetPath = p.join(outputBaseDir, partName);
      await _runAtomicFfmpeg(
        targetPath: targetPath,
        errorLabel: '靜音分割匯出失敗',
        isCancelled: isCancelled,
        onProcessStarted: onProcessStarted,
        argsBuilder: (temp) => <String>[
          '-hide_banner',
          '-loglevel',
          'error',
          '-y',
          '-ss',
          (seg.startMs / 1000.0).toStringAsFixed(3),
          '-to',
          (seg.endMs / 1000.0).toStringAsFixed(3),
          '-i',
          inputPath,
          '-map',
          '0:a:0',
          '-map',
          '0:v?',
          '-map_metadata',
          '0',
          '-id3v2_version',
          '3',
          '-c',
          'copy',
          temp,
        ],
      );
      written++;
    }
    return written;
  }

  Future<void> editTrimFadeSpeed({
    required String inputPath,
    required String outputPath,
    double? startSec,
    double? endSec,
    double fadeInSec = 0,
    double fadeOutSec = 0,
    double speed = 1.0,
    int? sourceDurationMs,
    int bitrateKbps = 192,
    bool Function()? isCancelled,
    void Function(Process process)? onProcessStarted,
  }) => _runAtomicFfmpeg(
    targetPath: outputPath,
    errorLabel: '剪輯／淡入淡出／變速處理失敗',
    isCancelled: isCancelled,
    onProcessStarted: onProcessStarted,
    argsBuilder: (temp) => buildEditTrimFadeArgs(
      inputPath: inputPath,
      outputPath: temp,
      startSec: startSec,
      endSec: endSec,
      fadeInSec: fadeInSec,
      fadeOutSec: fadeOutSec,
      speed: speed,
      sourceDurationMs: sourceDurationMs,
      bitrateKbps: bitrateKbps,
    ),
  );

  /// 健檢單一檔案（0 位元組、時長異常、解碼錯誤／截斷）。
  Future<HealthCheckResult> checkFileHealth({
    required String filePath,
    required int? durationMs,
    required int sizeBytes,
    required bool probeFailed,
    bool Function()? isCancelled,
    void Function(Process process)? onProcessStarted,
  }) async {
    final issues = <String>[];
    if (sizeBytes <= 0) {
      issues.add('檔案大小為 0 位元組');
    }
    if (probeFailed) {
      issues.add('無法讀取音訊中繼資訊（可能損毀）');
    } else if (durationMs == null || durationMs <= 0) {
      issues.add('時長異常（<= 0 秒）');
    }

    if (sizeBytes > 0) {
      final result = await _taskEngine.runLowPriorityCommand(
        _ffmpegPath,
        <String>[
          '-hide_banner',
          '-v',
          'error',
          '-i',
          filePath,
          '-f',
          'null',
          '-',
        ],
        onProcessStarted: onProcessStarted,
      );
      if (isCancelled?.call() != true) {
        final stderr = (result.stderr as String? ?? '').trim();
        if (result.exitCode != 0 || stderr.isNotEmpty) {
          final firstLine = stderr.isEmpty
              ? '解碼失敗（exit ${result.exitCode}）'
              : stderr.split('\n').first.trim();
          issues.add('解碼錯誤：$firstLine');
        }
      }
    }

    return HealthCheckResult(
      filePath: filePath,
      isHealthy: issues.isEmpty,
      issues: issues,
      durationMs: durationMs,
      sizeBytes: sizeBytes,
    );
  }
}
