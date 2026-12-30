import 'package:path/path.dart' as p;

/// 單一音訊檔的 FFprobe 掃描狀態。
enum AudioProbeStatus { pending, scanning, ready, error }

/// 清單中的單一 MP3 檔案項目模型。
class AudioFileItem {
  const AudioFileItem({
    required this.id,
    required this.path,
    required this.fileName,
    required this.sizeBytes,
    required this.modifiedAt,
    this.durationMs,
    this.sampleRate,
    this.channels,
    this.bitRate,
    this.trackNumber,
    this.probeStatus = AudioProbeStatus.pending,
    this.errorMessage,
  });

  final String id;
  final String path;
  final String fileName;
  final int sizeBytes;
  final DateTime modifiedAt;

  /// 精準毫秒時長（由 FFprobe 讀取後填入）。
  final int? durationMs;

  /// 取樣率（Hz），例如 44100 或 48000。
  final int? sampleRate;

  /// 聲道數，例如 2（立體聲）。
  final int? channels;

  /// 位元率（bps），例如 192000。
  final int? bitRate;

  /// ID3 曲目編號（若存在）。
  final int? trackNumber;

  final AudioProbeStatus probeStatus;
  final String? errorMessage;

  /// 不含副檔名的檔案名稱，供合併時間紀錄檔使用。
  String get baseNameWithoutExtension => p.basenameWithoutExtension(path);

  /// 音訊規格摘要，例如 `44.1 kHz / 2ch`。
  String get formatSummary {
    if (sampleRate == null && channels == null) return '--';
    final sr = sampleRate != null
        ? '${(sampleRate! / 1000).toStringAsFixed(1)} kHz'
        : '--';
    final ch = channels != null ? '${channels}ch' : '--';
    return '$sr / $ch';
  }

  AudioFileItem copyWith({
    String? id,
    String? path,
    String? fileName,
    int? sizeBytes,
    DateTime? modifiedAt,
    int? durationMs,
    int? sampleRate,
    int? channels,
    int? bitRate,
    int? trackNumber,
    AudioProbeStatus? probeStatus,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AudioFileItem(
      id: id ?? this.id,
      path: path ?? this.path,
      fileName: fileName ?? this.fileName,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      modifiedAt: modifiedAt ?? this.modifiedAt,
      durationMs: durationMs ?? this.durationMs,
      sampleRate: sampleRate ?? this.sampleRate,
      channels: channels ?? this.channels,
      bitRate: bitRate ?? this.bitRate,
      trackNumber: trackNumber ?? this.trackNumber,
      probeStatus: probeStatus ?? this.probeStatus,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'path': path,
      'fileName': fileName,
      'sizeBytes': sizeBytes,
      'modifiedAt': modifiedAt.toIso8601String(),
      'durationMs': durationMs,
      'sampleRate': sampleRate,
      'channels': channels,
      'bitRate': bitRate,
      'trackNumber': trackNumber,
      'probeStatus': probeStatus.name,
      'errorMessage': errorMessage,
    };
  }

  factory AudioFileItem.fromJson(Map<String, dynamic> json) {
    final statusName = json['probeStatus'] as String? ?? 'pending';
    return AudioFileItem(
      id: json['id'] as String,
      path: json['path'] as String,
      fileName: json['fileName'] as String,
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      modifiedAt:
          DateTime.tryParse(json['modifiedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      durationMs: (json['durationMs'] as num?)?.toInt(),
      sampleRate: (json['sampleRate'] as num?)?.toInt(),
      channels: (json['channels'] as num?)?.toInt(),
      bitRate: (json['bitRate'] as num?)?.toInt(),
      trackNumber: (json['trackNumber'] as num?)?.toInt(),
      probeStatus: AudioProbeStatus.values.firstWhere(
        (e) => e.name == statusName,
        orElse: () => AudioProbeStatus.pending,
      ),
      errorMessage: json['errorMessage'] as String?,
    );
  }
}
