import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'binary_locator.dart';
import 'log_service.dart';

/// 輕量跨平台音訊試聽服務：優先呼叫 `ffplay`，找不到時自動退回系統預設播放器。
class AudioPreviewService {
  AudioPreviewService({this._logService});

  final LogService? _logService;
  Process? _process;
  final ValueNotifier<String?> playingPathNotifier = ValueNotifier<String?>(
    null,
  );

  String? get playingPath => playingPathNotifier.value;

  bool isPlaying(String filePath) => playingPathNotifier.value == filePath;

  /// 組裝 `ffplay` 參數陣列（無視窗、播畢自動退出、靜默日誌）。
  static List<String> buildFfplayArgs(String filePath) {
    return <String>['-nodisp', '-autoexit', '-loglevel', 'quiet', filePath];
  }

  /// 組裝系統預設播放器開啟參數陣列（禁止拼接 Shell 字串）。
  static ({String executable, List<String> arguments}) buildSystemOpenCommand(
    String filePath, {
    bool? isMacOSOverride,
    bool? isWindowsOverride,
  }) {
    final isMac = isMacOSOverride ?? Platform.isMacOS;
    final isWin = isWindowsOverride ?? Platform.isWindows;
    if (isMac) {
      return (executable: 'open', arguments: <String>[filePath]);
    }
    if (isWin) {
      return (
        executable: 'cmd',
        arguments: <String>['/c', 'start', '""', filePath],
      );
    }
    return (executable: 'xdg-open', arguments: <String>[filePath]);
  }

  /// 切換指定檔案播放／停止狀態；回傳使用者提示訊息。
  Future<({bool usedFallback, String message})> toggle(String filePath) async {
    if (isPlaying(filePath)) {
      await stop();
      return (usedFallback: false, message: '已停止試聽');
    }

    await stop();
    final ffplayPath = BinaryLocator.resolveFfplay();
    try {
      final proc = await Process.start(ffplayPath, buildFfplayArgs(filePath));
      _process = proc;
      playingPathNotifier.value = filePath;
      unawaited(
        proc.exitCode.then((_) {
          if (_process == proc) {
            _process = null;
            playingPathNotifier.value = null;
          }
        }),
      );
      return (usedFallback: false, message: '正在試聽');
    } catch (e) {
      _logService?.warn('PREVIEW', '未偵測到 ffplay（$e），改用系統預設播放器開啟');
      final cmd = buildSystemOpenCommand(filePath);
      try {
        await Process.start(cmd.executable, cmd.arguments);
        return (usedFallback: true, message: '未偵測到 ffplay，已改用系統預設播放器開啟');
      } catch (openError) {
        _logService?.error('PREVIEW', '系統播放器開啟失敗：$openError');
        return (usedFallback: true, message: '無法播放此檔案：$openError');
      }
    }
  }

  /// 停止目前進行中的 `ffplay` 試聽。
  Future<void> stop() async {
    final proc = _process;
    _process = null;
    playingPathNotifier.value = null;
    if (proc != null) {
      proc.kill(ProcessSignal.sigterm);
    }
  }

  void dispose() {
    unawaited(stop());
    playingPathNotifier.dispose();
  }
}
