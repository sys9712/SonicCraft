import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/audio_file_item.dart';
import 'binary_locator.dart';
import 'log_service.dart';

/// FFprobe 解析出的單一音訊檔資訊。
class AudioProbeInfo {
  const AudioProbeInfo({
    required this.durationMs,
    this.sampleRate,
    this.channels,
    this.bitRate,
    this.trackNumber,
  });

  final int durationMs;
  final int? sampleRate;
  final int? channels;
  final int? bitRate;
  final int? trackNumber;
}

/// 封裝 `ffprobe` 呼叫，讀取精準毫秒時長、取樣率、聲道數與 ID3 曲目編號。
class FfprobeService {
  FfprobeService({String? ffprobePath, this._logService})
    : _ffprobePath = ffprobePath ?? BinaryLocator.resolveFfprobe();

  final String _ffprobePath;
  final LogService? _logService;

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

  /// 讀取音訊檔的完整中繼資訊（精準毫秒時長、取樣率、聲道數、位元率與曲目編號）。
  Future<AudioProbeInfo> probeAudioInfo(String filePath) async {
    final result = await Process.run(_ffprobePath, <String>[
      '-v',
      'error',
      '-print_format',
      'json',
      '-show_format',
      '-show_streams',
      filePath,
    ]);

    if (result.exitCode != 0) {
      final err = (result.stderr as String? ?? '').trim();
      throw ProcessException(
        _ffprobePath,
        <String>[filePath],
        err.isEmpty ? 'ffprobe 讀取音訊資訊失敗' : err,
        result.exitCode,
      );
    }

    final rawJson = (result.stdout as String? ?? '').trim();
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;

    final format = decoded['format'] as Map<String, dynamic>?;
    final streams = (decoded['streams'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();

    Map<String, dynamic>? audioStream;
    for (final stream in streams) {
      if (stream['codec_type'] == 'audio') {
        audioStream = stream;
        break;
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

    final tags = format?['tags'] as Map<String, dynamic>?;
    final trackRaw = tags?['track']?.toString() ?? tags?['TRACK']?.toString();
    final trackNumber = _parseTrackNumber(trackRaw);

    return AudioProbeInfo(
      durationMs: durationMs,
      sampleRate: sampleRate,
      channels: channels,
      bitRate: bitRate,
      trackNumber: trackNumber,
    );
  }

  /// 分批於背景掃描清單中的音訊時長與規格（預設最大併發數為 4）。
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
    // 支援 "3" 或 "3/12" 格式
    final head = raw.trim().split('/').first.trim();
    return int.tryParse(head);
  }
}
