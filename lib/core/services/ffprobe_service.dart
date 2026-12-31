import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/audio_file_item.dart';
import 'binary_locator.dart';
import 'log_service.dart';

/// FFprobe 解析出的單一音訊檔完整資訊。
class AudioProbeInfo {
  const AudioProbeInfo({
    required this.durationMs,
    this.sampleRate,
    this.channels,
    this.bitRate,
    this.trackNumber,
    this.formatName,
    this.codecName,
    this.channelLayout,
    this.hasCoverArt = false,
    this.coverArtSummary,
    this.tags = const <String, String>{},
  });

  final int durationMs;
  final int? sampleRate;
  final int? channels;
  final int? bitRate;
  final int? trackNumber;
  final String? formatName;
  final String? codecName;
  final String? channelLayout;
  final bool hasCoverArt;
  final String? coverArtSummary;
  final Map<String, String> tags;
}

/// 封裝 `ffprobe` 呼叫，讀取精準毫秒時長、取樣率、聲道數、封面軌與全部 ID3 標籤。
class FfprobeService {
  FfprobeService({String? ffprobePath, this._logService})
    : _ffprobePathOverride = ffprobePath;

  final String? _ffprobePathOverride;
  final LogService? _logService;

  String get _ffprobePath =>
      _ffprobePathOverride ?? BinaryLocator.resolveFfprobe();

  /// 使用規格指令讀取精準毫秒時長：
  /// `ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 <filePath>`
  Future<int> probeDurationMs(String filePath) async {
    final result = await Process.run(_ffprobePath, <String>[
      '-v',
      'error',
      '-show_entries',
      'format=duration',
      '-of',
      'default=noprint_wrappers=1:nokey=1',
      filePath,
    ]);

    if (result.exitCode != 0) {
      final err = (result.stderr as String? ?? '').trim();
      throw ProcessException(
        _ffprobePath,
        <String>[filePath],
        err.isEmpty ? 'ffprobe 讀取時長失敗' : err,
        result.exitCode,
      );
    }

    final raw = (result.stdout as String? ?? '').trim();
    final seconds = double.tryParse(raw);
    if (seconds == null || seconds.isNaN || seconds.isInfinite || seconds < 0) {
      throw FormatException('無法解析 ffprobe 時長輸出: "$raw"');
    }

    return (seconds * 1000).round();
  }

  /// 讀取音訊檔的完整中繼資訊（精準毫秒時長、取樣率、聲道數、位元率、封面與所有 ID3 標籤）。
  Future<AudioProbeInfo> probeAudioInfo(String filePath) async {
    final result = await Process.run(
      _ffprobePath,
      <String>[
        '-v',
        'error',
        '-print_format',
        'json',
        '-show_format',
        '-show_streams',
        filePath,
      ],
      stdoutEncoding: null,
      stderrEncoding: utf8,
    );

    if (result.exitCode != 0) {
      final err = (result.stderr as String? ?? '').trim();
      throw ProcessException(
        _ffprobePath,
        <String>[filePath],
        err.isEmpty ? 'ffprobe 讀取音訊資訊失敗' : err,
        result.exitCode,
      );
    }

    final rawBytes = result.stdout as List<int>;
    // 允許 malformed 以保留可能存在於舊標籤內的異常位元組，後續交由 TextEncodingFixer 辨識。
    final rawJson = utf8.decode(rawBytes, allowMalformed: true).trim();
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;

    final format = decoded['format'] as Map<String, dynamic>?;
    final streams = (decoded['streams'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();

    Map<String, dynamic>? audioStream;
    Map<String, dynamic>? coverStream;
    for (final stream in streams) {
      final codecType = stream['codec_type']?.toString();
      if (codecType == 'audio' && audioStream == null) {
        audioStream = stream;
      } else if (codecType == 'video' && coverStream == null) {
        coverStream = stream;
      }
    }

    final durationStr =
        format?['duration']?.toString() ?? audioStream?['duration']?.toString();
    int durationMs;
    final parsedSeconds = durationStr != null
        ? double.tryParse(durationStr)
        : null;
    if (parsedSeconds != null &&
        !parsedSeconds.isNaN &&
        !parsedSeconds.isInfinite &&
        parsedSeconds >= 0) {
      durationMs = (parsedSeconds * 1000).round();
    } else {
      durationMs = await probeDurationMs(filePath);
    }

    final sampleRate = int.tryParse(
      audioStream?['sample_rate']?.toString() ?? '',
    );
    final channels = (audioStream?['channels'] as num?)?.toInt();
    final bitRate = int.tryParse(
      format?['bit_rate']?.toString() ??
          audioStream?['bit_rate']?.toString() ??
          '',
    );
    final formatName =
        format?['format_long_name']?.toString() ??
        format?['format_name']?.toString();
    final codecName =
        audioStream?['codec_long_name']?.toString() ??
        audioStream?['codec_name']?.toString();
    final channelLayout = audioStream?['channel_layout']?.toString();

    final hasCoverArt = coverStream != null;
    String? coverArtSummary;
    if (coverStream != null) {
      final cCodec = coverStream['codec_name']?.toString() ?? 'image';
      final cw = coverStream['width'];
      final ch = coverStream['height'];
      coverArtSummary = (cw != null && ch != null)
          ? '$cCodec · $cw×$ch'
          : cCodec;
    }

    final tags = <String, String>{};
    final rawFormatTags = format?['tags'] as Map<String, dynamic>?;
    if (rawFormatTags != null) {
      for (final entry in rawFormatTags.entries) {
        tags[entry.key] = entry.value?.toString() ?? '';
      }
    }
    final rawStreamTags = audioStream?['tags'] as Map<String, dynamic>?;
    if (rawStreamTags != null) {
      for (final entry in rawStreamTags.entries) {
        tags.putIfAbsent(entry.key, () => entry.value?.toString() ?? '');
      }
    }

    final trackRaw = tags['track'] ?? tags['TRACK'];
    final trackNumber = _parseTrackNumber(trackRaw);

    return AudioProbeInfo(
      durationMs: durationMs,
      sampleRate: sampleRate,
      channels: channels,
      bitRate: bitRate,
      trackNumber: trackNumber,
      formatName: formatName,
      codecName: codecName,
      channelLayout: channelLayout,
      hasCoverArt: hasCoverArt,
      coverArtSummary: coverArtSummary,
      tags: tags,
    );
  }

  /// 分批於背景掃描清單中的音訊時長與完整規格（預設最大併發數為 4）。
  Future<void> scanBatch(
    List<AudioFileItem> items, {
    int maxConcurrent = 4,
    required void Function(AudioFileItem updatedItem) onItemUpdated,
    bool Function()? isCancelled,
  }) async {
    if (items.isEmpty) return;

    final pendingQueue = List<AudioFileItem>.from(items);
    final workerCount = maxConcurrent < 1
        ? 1
        : (maxConcurrent > pendingQueue.length
              ? pendingQueue.length
              : maxConcurrent);

    Future<void> worker() async {
      while (pendingQueue.isNotEmpty) {
        if (isCancelled?.call() == true) return;
        final item = pendingQueue.removeAt(0);
        onItemUpdated(
          item.copyWith(
            probeStatus: AudioProbeStatus.scanning,
            clearError: true,
          ),
        );

        try {
          final info = await probeAudioInfo(item.path);
          if (isCancelled?.call() == true) return;
          onItemUpdated(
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
              clearError: true,
            ),
          );
        } catch (e) {
          _logService?.error('FFPROBE', '無法讀取 ${item.fileName}: $e');
          if (isCancelled?.call() == true) return;
          onItemUpdated(
            item.copyWith(
              probeStatus: AudioProbeStatus.error,
              errorMessage: '錯誤／無法讀取',
            ),
          );
        }
      }
    }

    await Future.wait(List.generate(workerCount, (_) => worker()));
  }

  static int? _parseTrackNumber(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final head = raw.trim().split('/').first.trim();
    return int.tryParse(head);
  }
}
