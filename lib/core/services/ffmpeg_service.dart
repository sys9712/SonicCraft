import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/audio_file_item.dart';
import '../utils/path_utils.dart';
import '../utils/time_formatter.dart';
import 'binary_locator.dart';
import 'ffprobe_service.dart';
import 'log_service.dart';
import 'task_engine.dart';

/// 合併結果資訊。
class MergeResult {
  const MergeResult({
    required this.outputAudioPath,
    required this.chapterTxtPath,
    required this.usedLosslessCopy,
    required this.totalDurationMs,
    required this.chapterLines,
  });

  final String outputAudioPath;
  final String chapterTxtPath;
  final bool usedLosslessCopy;
  final int totalDurationMs;
  final List<String> chapterLines;
}

/// 封裝 FFmpeg 音訊處理指令（EBU R128 音量平均化、MP3 合併、時間紀錄檔與 ID3 標籤修復）。
class FfmpegService {
  FfmpegService({
    required this._taskEngine,
    required this._ffprobeService,
    required this._logService,
    String? ffmpegPath,
  }) : _ffmpegPathOverride = ffmpegPath;

  final TaskEngine _taskEngine;
  final FfprobeService _ffprobeService;
  final LogService _logService;
  final String? _ffmpegPathOverride;

  String get _ffmpegPath =>
      _ffmpegPathOverride ?? BinaryLocator.resolveFfmpeg();

  /// 工具 1：EBU R128 音量平均化（`loudnorm`）。
  ///
  /// - 加上 `-map 0:a:0 -map 0:v? -map_metadata 0 -id3v2_version 3 -c:v copy`
  ///   保留 ID3 標籤與內嵌專輯封面軌。
  /// - 嚴禁原地讀寫同一檔案：覆蓋原檔或同路徑時一律先輸出至 `*.tmp.mp3`，
  ///   確認 `exitCode == 0` 且檔案大小大於 0 後，再執行原子 `rename` 替換原檔。
  Future<void> normalizeFile({
    required String inputPath,
    required String outputPath,
    double targetLufs = -16.0,
    double truePeak = -1.5,
    double lra = 11.0,
    int bitrateKbps = 192,
    Map<String, String>? overrideTags,
    bool Function()? isCancelled,
    void Function(Process process)? onProcessStarted,
  }) async {
    final outputDir = Directory(p.dirname(outputPath));
    if (!await outputDir.exists()) {
      await outputDir.create(recursive: true);
    }

    final samePath = p.canonicalize(inputPath) == p.canonicalize(outputPath);
    final tempOutputPath = PathUtils.buildTempMp3Path(outputPath);
    final effectiveOutput = samePath ? tempOutputPath : outputPath;

    final filter =
        'loudnorm=I=${targetLufs.toStringAsFixed(1)}'
        ':TP=${truePeak.toStringAsFixed(1)}'
        ':LRA=${lra.toStringAsFixed(1)}';

    final args = buildNormalizeArgs(
      inputPath: inputPath,
      outputPath: effectiveOutput,
      loudnormFilter: filter,
      bitrateKbps: bitrateKbps,
      overrideTags: overrideTags,
    );

    try {
      final result = await _taskEngine.runLowPriorityCommand(
        _ffmpegPath,
        args,
        onProcessStarted: onProcessStarted,
      );

      if (isCancelled?.call() == true) {
        if (samePath) {
          await PathUtils.safeDelete(tempOutputPath);
        }
        return;
      }

      if (result.exitCode != 0) {
        if (samePath) {
          await PathUtils.safeDelete(tempOutputPath);
        }
        final stderr = (result.stderr as String? ?? '').trim();
        throw ProcessException(
          _ffmpegPath,
          args,
          stderr.isEmpty ? 'ffmpeg loudnorm 執行失敗' : _tailError(stderr),
          result.exitCode,
        );
      }

      if (samePath) {
        await PathUtils.atomicReplaceFile(
          tempPath: tempOutputPath,
          targetPath: outputPath,
        );
      } else {
        final outFile = File(outputPath);
        if (!await outFile.exists() || await outFile.length() <= 0) {
          throw FileSystemException('輸出音訊檔不存在或大小為 0', outputPath);
        }
      }
    } catch (_) {
      if (samePath) {
        await PathUtils.safeDelete(tempOutputPath);
      }
      rethrow;
    }
  }

  /// 無損重寫 MP3 的 ID3v2.3 UTF-8 標籤（一律先輸出至 `*.tmp.mp3` 再原子替換）。
  Future<void> rewriteMetadata({
    required String inputPath,
    required Map<String, String> overrideTags,
    bool Function()? isCancelled,
    void Function(Process process)? onProcessStarted,
  }) async {
    if (overrideTags.isEmpty) return;
    final tempOutputPath = PathUtils.buildTempMp3Path(inputPath);
    final args = <String>[
      '-hide_banner',
      '-loglevel',
      'error',
      '-y',
      '-i',
      inputPath,
      '-map',
      '0',
      '-map_metadata',
      '0',
      '-c',
      'copy',
      '-id3v2_version',
      '3',
      for (final entry in overrideTags.entries) ...<String>[
        '-metadata',
        '${entry.key}=${entry.value}',
      ],
      tempOutputPath,
    ];

    try {
      final result = await _taskEngine.runLowPriorityCommand(
        _ffmpegPath,
        args,
        onProcessStarted: onProcessStarted,
      );

      if (isCancelled?.call() == true) {
        await PathUtils.safeDelete(tempOutputPath);
        return;
      }

      if (result.exitCode != 0) {
        await PathUtils.safeDelete(tempOutputPath);
        final stderr = (result.stderr as String? ?? '').trim();
        throw ProcessException(
          _ffmpegPath,
          args,
          stderr.isEmpty ? 'ffmpeg 更新標籤失敗' : _tailError(stderr),
          result.exitCode,
        );
      }

      await PathUtils.atomicReplaceFile(
        tempPath: tempOutputPath,
        targetPath: inputPath,
      );
    } catch (_) {
      await PathUtils.safeDelete(tempOutputPath);
      rethrow;
    }
  }

  /// 產生 `loudnorm` 的 FFmpeg 參數陣列（保留 ID3 標籤與封面軌）。
  static List<String> buildNormalizeArgs({
    required String inputPath,
    required String outputPath,
    required String loudnormFilter,
    int bitrateKbps = 192,
    Map<String, String>? overrideTags,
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
      if (overrideTags != null)
        for (final entry in overrideTags.entries) ...<String>[
          '-metadata',
          '${entry.key}=${entry.value}',
        ],
      '-af',
      loudnormFilter,
      '-c:a',
      'libmp3lame',
      '-b:a',
      '${bitrateKbps}k',
      outputPath,
    ];
  }

  /// 產生 FFmpeg concat demuxer 用的 `list.txt` 內容（UTF-8 無 BOM，單引號跳脫為 `'\''`）。
  static String buildConcatListContent(List<String> filePaths) {
    final buffer = StringBuffer();
    for (final filePath in filePaths) {
      final escaped = PathUtils.escapeForConcatList(filePath);
      buffer.writeln("file '$escaped'");
    }
    return buffer.toString();
  }

  /// 產生合併時間紀錄檔（`.txt`）行內容：使用整數毫秒累加，輸出時才格式化為 `HH:MM:SS 檔案名稱`。
  static ({List<String> lines, int totalDurationMs}) buildChapterTimeline(
    List<({String title, int durationMs})> entries,
  ) {
    var currentOffsetMs = 0;
    final lines = <String>[];

    for (final entry in entries) {
      final timestamp = TimeFormatter.formatDurationMs(currentOffsetMs);
      lines.add('$timestamp ${entry.title}');
      currentOffsetMs += entry.durationMs;
    }

    return (lines: lines, totalDurationMs: currentOffsetMs);
  }

  /// 判斷所有來源檔案的取樣率與聲道數是否完全一致（決定是否可走無損 `concat -c copy`）。
  static bool canUseLosslessConcat(List<AudioFileItem> items) {
    if (items.isEmpty) return false;
    final firstSampleRate = items.first.sampleRate;
    final firstChannels = items.first.channels;
    if (firstSampleRate == null || firstChannels == null) return false;

    for (final item in items.skip(1)) {
      if (item.sampleRate != firstSampleRate ||
          item.channels != firstChannels) {
        return false;
      }
    }
    return true;
  }

  /// 工具 2：MP3 合併與時間紀錄檔（`.txt`）輸出。
  Future<MergeResult> mergeFiles({
    required List<AudioFileItem> items,
    required String outputMp3Path,
    List<String>? chapterTitles,
    bool normalizeBeforeMerge = false,
    double targetLufs = -16.0,
    int bitrateKbps = 192,
    bool Function()? isCancelled,
    void Function(String statusMessage)? onProgress,
  }) async {
    if (items.isEmpty) {
      throw ArgumentError('合併清單不得為空');
    }

    final outputDir = Directory(p.dirname(outputMp3Path));
    if (!await outputDir.exists()) {
      await outputDir.create(recursive: true);
    }

    final tempWorkDir = await Directory.systemTemp.createTemp(
      'soniccraft_merge_',
    );
    final tempOutputMp3Path = PathUtils.buildTempMp3Path(outputMp3Path);

    try {
      final resolvedItems = <AudioFileItem>[];
      for (final item in items) {
        if (isCancelled?.call() == true) {
          throw StateError('任務已取消');
        }
        if (item.durationMs == null ||
            item.sampleRate == null ||
            item.channels == null) {
          onProgress?.call('正在讀取音訊規格：${item.fileName}');
          final info = await _ffprobeService.probeAudioInfo(item.path);
          resolvedItems.add(
            item.copyWith(
              durationMs: info.durationMs,
              sampleRate: info.sampleRate,
              channels: info.channels,
              bitRate: info.bitRate,
              trackNumber: info.trackNumber,
              formatName: info.formatName,
              codecName: info.codecName,
              channelLayout: info.channelLayout,
              hasCoverArt: info.hasCoverArt,
              coverArtSummary: info.coverArtSummary,
              tags: info.tags,
              probeStatus: AudioProbeStatus.ready,
            ),
          );
        } else {
          resolvedItems.add(item);
        }
      }

      final mergeInputPaths = <String>[];
      final timelineEntries = <({String title, int durationMs})>[];

      String titleAt(int i, AudioFileItem item) {
        if (chapterTitles != null && i < chapterTitles.length) {
          return chapterTitles[i];
        }
        return item.baseNameWithoutExtension;
      }

      if (normalizeBeforeMerge) {
        for (var i = 0; i < resolvedItems.length; i++) {
          if (isCancelled?.call() == true) {
            throw StateError('任務已取消');
          }
          final item = resolvedItems[i];
          onProgress?.call(
            '正在平均化 (${i + 1}/${resolvedItems.length})：${item.fileName}',
          );
          _logService.info(
            'MERGE',
            '合併前平均化 (${i + 1}/${resolvedItems.length})：${item.fileName}',
          );

          final normalizedTempPath = p.join(
            tempWorkDir.path,
            'norm_${i.toString().padLeft(4, '0')}.mp3',
          );
          await normalizeFile(
            inputPath: item.path,
            outputPath: normalizedTempPath,
            targetLufs: targetLufs,
            bitrateKbps: bitrateKbps,
            isCancelled: isCancelled,
          );
          final actualDurationMs = await _ffprobeService.probeDurationMs(
            normalizedTempPath,
          );
          mergeInputPaths.add(normalizedTempPath);
          timelineEntries.add((
            title: titleAt(i, item),
            durationMs: actualDurationMs,
          ));
        }
      } else {
        for (var i = 0; i < resolvedItems.length; i++) {
          final item = resolvedItems[i];
          mergeInputPaths.add(item.path);
          timelineEntries.add((
            title: titleAt(i, item),
            durationMs: item.durationMs ?? 0,
          ));
        }
      }

      final listTxtPath = p.join(tempWorkDir.path, 'list.txt');
      final listContent = buildConcatListContent(mergeInputPaths);
      await File(listTxtPath)
          .writeAsBytes(utf8.encode(listContent), flush: true);

      final useLosslessCopy =
          !normalizeBeforeMerge && canUseLosslessConcat(resolvedItems);
      _logService.info(
        'MERGE',
        useLosslessCopy
            ? '所有來源規格一致，採用無損極速合併（concat -c copy）'
            : '來源規格不一致或啟用前置平均化，採用統一規格轉碼合併（44.1 kHz / 2ch / ${bitrateKbps}k）',
      );
      onProgress?.call(useLosslessCopy ? '正在無損合併音訊檔...' : '正在統一規格並轉碼合併音訊檔...');

      final concatArgs = <String>[
        '-hide_banner',
        '-loglevel',
        'error',
        '-y',
        '-f',
        'concat',
        '-safe',
        '0',
        '-i',
        listTxtPath,
        if (useLosslessCopy) ...<String>['-c', 'copy'] else ...<String>[
          '-vn',
          '-ar',
          '44100',
          '-ac',
          '2',
          '-c:a',
          'libmp3lame',
          '-b:a',
          '${bitrateKbps}k',
        ],
        tempOutputMp3Path,
      ];

      final result = await _taskEngine.runLowPriorityCommand(
        _ffmpegPath,
        concatArgs,
      );

      if (isCancelled?.call() == true) {
        throw StateError('任務已取消');
      }

      if (result.exitCode != 0) {
        final stderr = (result.stderr as String? ?? '').trim();
        throw ProcessException(
          _ffmpegPath,
          concatArgs,
          stderr.isEmpty ? 'ffmpeg concat 合併失敗' : _tailError(stderr),
          result.exitCode,
        );
      }

      await PathUtils.atomicReplaceFile(
        tempPath: tempOutputMp3Path,
        targetPath: outputMp3Path,
      );

      final timeline = buildChapterTimeline(timelineEntries);
      final chapterTxtPath = PathUtils.buildChapterTxtPath(outputMp3Path);
      final chapterText = '${timeline.lines.join('\n')}\n';
      await File(chapterTxtPath)
          .writeAsBytes(utf8.encode(chapterText), flush: true);

      _logService.info(
        'MERGE',
        '合併完成：${p.basename(outputMp3Path)}（總時長 ${TimeFormatter.formatDurationMs(timeline.totalDurationMs)}），時間紀錄檔已輸出至 ${p.basename(chapterTxtPath)}',
      );

      return MergeResult(
        outputAudioPath: outputMp3Path,
        chapterTxtPath: chapterTxtPath,
        usedLosslessCopy: useLosslessCopy,
        totalDurationMs: timeline.totalDurationMs,
        chapterLines: timeline.lines,
      );
    } catch (_) {
      await PathUtils.safeDelete(tempOutputMp3Path);
      rethrow;
    } finally {
      if (await tempWorkDir.exists()) {
        try {
          await tempWorkDir.delete(recursive: true);
        } catch (_) {
          // 忽略暫存目錄清理失敗
        }
      }
    }
  }

  static String _tailError(String stderr) {
    final lines = stderr
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return stderr;
    return lines.length > 3
        ? lines.sublist(lines.length - 3).join(' | ')
        : lines.join(' | ');
  }
}
