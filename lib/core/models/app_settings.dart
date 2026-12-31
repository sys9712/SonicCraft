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
    this.minimizeToTrayOnClose = false,
  });

  final String themeId;

  /// 介面基準字型大小（11.0 ~ 17.0 px）。
  final double uiFontSize;

  /// 使用者手動指定的 `ffmpeg` / `ffprobe` 所在目錄。
  final String? customFfmpegDir;

  /// 偵測到簡體中文時，是否自動轉換為繁體中文（非 UTF-8 轉 UTF-8 一律自動啟用）。
  final bool autoConvertS2T;

  /// 點選視窗關閉按鈕時是否縮至系統匣而非結束程式。
  final bool minimizeToTrayOnClose;

  double get textScaleFactor => (uiFontSize / 13.0).clamp(0.85, 1.35);

  AppSettings copyWith({
    String? themeId,
    double? uiFontSize,
    String? customFfmpegDir,
    bool clearCustomFfmpegDir = false,
    bool? autoConvertS2T,
    bool? minimizeToTrayOnClose,
  }) {
    return AppSettings(
      themeId: themeId ?? this.themeId,
      uiFontSize: (uiFontSize ?? this.uiFontSize).clamp(11.0, 17.0),
      customFfmpegDir: clearCustomFfmpegDir
          ? null
          : (customFfmpegDir ?? this.customFfmpegDir),
      autoConvertS2T: autoConvertS2T ?? this.autoConvertS2T,
      minimizeToTrayOnClose:
          minimizeToTrayOnClose ?? this.minimizeToTrayOnClose,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'themeId': themeId,
      'uiFontSize': uiFontSize,
      'customFfmpegDir': customFfmpegDir,
      'autoConvertS2T': autoConvertS2T,
      'minimizeToTrayOnClose': minimizeToTrayOnClose,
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
      minimizeToTrayOnClose: json['minimizeToTrayOnClose'] as bool? ?? false,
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
