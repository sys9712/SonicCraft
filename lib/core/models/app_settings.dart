import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../utils/path_utils.dart';

/// 應用程式使用者設定（持久化於 App Support 目錄的 `settings.json`）。
class AppSettings {
  const AppSettings({
    this.themeId = 'dark_studio',
    this.uiFontSize = 13.0,
    this.customFfmpegDir,
    this.autoConvertS2T = false,
    this.applyTextFixInTools = false,
    this.fixFolderNames = false,
    this.preserveFolderStructure = true,
    this.minimizeToTrayOnClose = false,
    this.lastTargetLufs = -16.0,
    this.lastNormalizeOverwrite = true,
    this.lastNormalizeOutputDir,
    this.lastMergeGapSeconds = 0.0,
    this.lastMergeNormalizeBefore = false,
    this.lastExtractBitrateKbps = 192,
    this.lastExtractSaveBeside = true,
    this.lastExtractOutputDir,
    this.lastDenoisePreset = 'lightNoise',
    this.lastDenoiseOverwrite = true,
    this.lastDenoiseOutputDir,
  });

  final String themeId;

  /// 介面基準字型大小（11.0 ~ 17.0 px）。
  final double uiFontSize;

  /// 使用者手動指定的 `ffmpeg` / `ffprobe` 所在目錄。
  final String? customFfmpegDir;

  /// 偵測到簡體中文時，是否自動轉換為繁體中文（非 UTF-8 亂碼一律自動修復為 UTF-8）。
  final bool autoConvertS2T;

  /// 執行音訊批次工具時是否同步套用編碼修復與繁簡設定。
  final bool applyTextFixInTools;

  /// 資料夾名稱若為亂碼（中／日文）或簡體中文時，是否一併修復／轉換。
  final bool fixFolderNames;

  /// 另存至指定目錄時，是否保留原始資料夾結構（預設 `true`）。
  final bool preserveFolderStructure;

  /// 點選視窗關閉按鈕時是否縮至系統匣而非結束程式。
  final bool minimizeToTrayOnClose;

  // 記憶上次工具參數
  final double lastTargetLufs;
  final bool lastNormalizeOverwrite;
  final String? lastNormalizeOutputDir;
  final double lastMergeGapSeconds;
  final bool lastMergeNormalizeBefore;
  final int lastExtractBitrateKbps;
  final bool lastExtractSaveBeside;
  final String? lastExtractOutputDir;
  final String lastDenoisePreset;
  final bool lastDenoiseOverwrite;
  final String? lastDenoiseOutputDir;

  double get textScaleFactor => (uiFontSize / 13.0).clamp(0.85, 1.35);

  /// 供主頁唯讀顯示的目前編碼設定摘要。
  String get encodingStatusLabel {
    if (!applyTextFixInTools && !fixFolderNames) {
      return '編碼修正：未啟用（至設定調整）';
    }
    final parts = <String>[
      if (applyTextFixInTools) (autoConvertS2T ? '亂碼修復＋簡轉繁' : '僅修復亂碼'),
      if (fixFolderNames) '含資料夾名稱',
    ];
    return '編碼修正：${parts.join('・')}';
  }

  AppSettings copyWith({
    String? themeId,
    double? uiFontSize,
    String? customFfmpegDir,
    bool clearCustomFfmpegDir = false,
    bool? autoConvertS2T,
    bool? applyTextFixInTools,
    bool? fixFolderNames,
    bool? preserveFolderStructure,
    bool? minimizeToTrayOnClose,
    double? lastTargetLufs,
    bool? lastNormalizeOverwrite,
    String? lastNormalizeOutputDir,
    double? lastMergeGapSeconds,
    bool? lastMergeNormalizeBefore,
    int? lastExtractBitrateKbps,
    bool? lastExtractSaveBeside,
    String? lastExtractOutputDir,
    String? lastDenoisePreset,
    bool? lastDenoiseOverwrite,
    String? lastDenoiseOutputDir,
  }) {
    return AppSettings(
      themeId: themeId ?? this.themeId,
      uiFontSize: (uiFontSize ?? this.uiFontSize).clamp(11.0, 17.0),
      customFfmpegDir: clearCustomFfmpegDir
          ? null
          : (customFfmpegDir ?? this.customFfmpegDir),
      autoConvertS2T: autoConvertS2T ?? this.autoConvertS2T,
      applyTextFixInTools: applyTextFixInTools ?? this.applyTextFixInTools,
      fixFolderNames: fixFolderNames ?? this.fixFolderNames,
      preserveFolderStructure:
          preserveFolderStructure ?? this.preserveFolderStructure,
      minimizeToTrayOnClose:
          minimizeToTrayOnClose ?? this.minimizeToTrayOnClose,
      lastTargetLufs: lastTargetLufs ?? this.lastTargetLufs,
      lastNormalizeOverwrite:
          lastNormalizeOverwrite ?? this.lastNormalizeOverwrite,
      lastNormalizeOutputDir:
          lastNormalizeOutputDir ?? this.lastNormalizeOutputDir,
      lastMergeGapSeconds: lastMergeGapSeconds ?? this.lastMergeGapSeconds,
      lastMergeNormalizeBefore:
          lastMergeNormalizeBefore ?? this.lastMergeNormalizeBefore,
      lastExtractBitrateKbps:
          lastExtractBitrateKbps ?? this.lastExtractBitrateKbps,
      lastExtractSaveBeside:
          lastExtractSaveBeside ?? this.lastExtractSaveBeside,
      lastExtractOutputDir: lastExtractOutputDir ?? this.lastExtractOutputDir,
      lastDenoisePreset: lastDenoisePreset ?? this.lastDenoisePreset,
      lastDenoiseOverwrite: lastDenoiseOverwrite ?? this.lastDenoiseOverwrite,
      lastDenoiseOutputDir: lastDenoiseOutputDir ?? this.lastDenoiseOutputDir,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'themeId': themeId,
      'uiFontSize': uiFontSize,
      'customFfmpegDir': customFfmpegDir,
      'autoConvertS2T': autoConvertS2T,
      'applyTextFixInTools': applyTextFixInTools,
      'fixFolderNames': fixFolderNames,
      'preserveFolderStructure': preserveFolderStructure,
      'minimizeToTrayOnClose': minimizeToTrayOnClose,
      'lastTargetLufs': lastTargetLufs,
      'lastNormalizeOverwrite': lastNormalizeOverwrite,
      'lastNormalizeOutputDir': lastNormalizeOutputDir,
      'lastMergeGapSeconds': lastMergeGapSeconds,
      'lastMergeNormalizeBefore': lastMergeNormalizeBefore,
      'lastExtractBitrateKbps': lastExtractBitrateKbps,
      'lastExtractSaveBeside': lastExtractSaveBeside,
      'lastExtractOutputDir': lastExtractOutputDir,
      'lastDenoisePreset': lastDenoisePreset,
      'lastDenoiseOverwrite': lastDenoiseOverwrite,
      'lastDenoiseOutputDir': lastDenoiseOutputDir,
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      themeId: json['themeId'] as String? ?? 'dark_studio',
      uiFontSize: ((json['uiFontSize'] as num?)?.toDouble() ?? 13.0).clamp(
        11.0,
        17.0,
      ),
      customFfmpegDir: json['customFfmpegDir'] as String?,
      autoConvertS2T: json['autoConvertS2T'] as bool? ?? false,
      applyTextFixInTools: json['applyTextFixInTools'] as bool? ?? false,
      fixFolderNames: json['fixFolderNames'] as bool? ?? false,
      preserveFolderStructure: json['preserveFolderStructure'] as bool? ?? true,
      minimizeToTrayOnClose: json['minimizeToTrayOnClose'] as bool? ?? false,
      lastTargetLufs: (json['lastTargetLufs'] as num?)?.toDouble() ?? -16.0,
      lastNormalizeOverwrite: json['lastNormalizeOverwrite'] as bool? ?? true,
      lastNormalizeOutputDir: json['lastNormalizeOutputDir'] as String?,
      lastMergeGapSeconds:
          (json['lastMergeGapSeconds'] as num?)?.toDouble() ?? 0.0,
      lastMergeNormalizeBefore:
          json['lastMergeNormalizeBefore'] as bool? ?? false,
      lastExtractBitrateKbps:
          (json['lastExtractBitrateKbps'] as num?)?.toInt() ?? 192,
      lastExtractSaveBeside: json['lastExtractSaveBeside'] as bool? ?? true,
      lastExtractOutputDir: json['lastExtractOutputDir'] as String?,
      lastDenoisePreset: json['lastDenoisePreset'] as String? ?? 'lightNoise',
      lastDenoiseOverwrite: json['lastDenoiseOverwrite'] as bool? ?? true,
      lastDenoiseOutputDir: json['lastDenoiseOutputDir'] as String?,
    );
  }
}

/// 原子讀寫 `settings.json`。
class SettingsService {
  SettingsService({Directory? baseDirectory})
    : _baseDirectoryOverride = baseDirectory;

  static const String settingsFileName = 'settings.json';
  static const String tempSettingsFileName = 'settings.json.tmp';

  final Directory? _baseDirectoryOverride;

  Future<Directory> _resolveBaseDir() async {
    final dir =
        _baseDirectoryOverride ?? await getApplicationSupportDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<AppSettings> load() async {
    final baseDir = await _resolveBaseDir();
    final file = File(p.join(baseDir.path, settingsFileName));
    if (!await file.exists()) return const AppSettings();
    try {
      final raw = await file.readAsString(encoding: utf8);
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> save(AppSettings settings) async {
    final baseDir = await _resolveBaseDir();
    final targetPath = p.join(baseDir.path, settingsFileName);
    final tempPath = p.join(baseDir.path, tempSettingsFileName);
    final text = const JsonEncoder.withIndent('  ').convert(settings.toJson());
    await File(tempPath).writeAsBytes(utf8.encode(text), flush: true);
    await PathUtils.atomicReplaceFile(
      tempPath: tempPath,
      targetPath: targetPath,
    );
  }
}
