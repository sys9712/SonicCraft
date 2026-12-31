import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:nativeapi/nativeapi.dart';

/// 系統匣服務：透過既有的 `nativeapi` 提供縮至系統匣與即時進度檢視。
class TrayService {
  TrayService({
    required this.onShowWindow,
    required this.onCancelTask,
    required this.onQuitApp,
  });

  final VoidCallback onShowWindow;
  final VoidCallback onCancelTask;
  final VoidCallback onQuitApp;

  TrayIcon? _trayIcon;
  MenuItem? _statusItem;
  MenuItem? _cancelItem;
  bool _initialized = false;
  bool _supported = true;

  bool get isSupported => _supported;

  Future<void> init() async {
    if (_initialized || !_supported) return;
    if (!(Platform.isMacOS || Platform.isWindows || Platform.isLinux)) {
      _supported = false;
      return;
    }

    try {
      final tray = TrayIcon.create();
      final menu = Menu.create();
      if (tray == null || menu == null) {
        _supported = false;
        return;
      }

      final iconBytes = await rootBundle.load(
        'assets/icons/tray/soniccraft_tray_dark_24.png',
      );
      final base64Icon = base64Encode(iconBytes.buffer.asUint8List());
      final trayImage = Image.fromBase64(base64Icon);
      if (trayImage != null) {
        tray.icon = trayImage;
        tray.isIconTemplate = true;
      }

      tray.setTooltip('音律工坊 · SonicCraft — 就緒');
      tray.setContextMenuTrigger(ContextMenuTrigger.rightClicked);
      tray.addListener((event) {
        if (event is TrayIconClickedEvent ||
            event is TrayIconDoubleClickedEvent) {
          onShowWindow();
        }
      });

      final statusItem = MenuItem.createWithLabelAndType(
        '狀態：就緒',
        MenuItemType.normal,
      );
      statusItem?.isEnabled = false;

      final showItem = MenuItem.createWithLabelAndType(
        '顯示主視窗',
        MenuItemType.normal,
      );
      showItem?.addListener((event) {
        if (event is MenuItemClickedEvent) onShowWindow();
      });

      final cancelItem = MenuItem.createWithLabelAndType(
        '中止目前任務',
        MenuItemType.normal,
      );
      cancelItem?.isEnabled = false;
      cancelItem?.addListener((event) {
        if (event is MenuItemClickedEvent) onCancelTask();
      });

      final quitItem = MenuItem.createWithLabelAndType(
        '結束音律工坊',
        MenuItemType.normal,
      );
      quitItem?.addListener((event) {
        if (event is MenuItemClickedEvent) onQuitApp();
      });

      menu.addItem(statusItem);
      menu.addSeparator();
      menu.addItem(showItem);
      menu.addItem(cancelItem);
      menu.addSeparator();
      menu.addItem(quitItem);

      tray.setContextMenu(menu);
      tray.setVisible(true);

      _trayIcon = tray;
      _statusItem = statusItem;
      _cancelItem = cancelItem;
      _initialized = true;
    } catch (_) {
      // 無系統匣環境（如無桌面守護程式的 Linux）靜默停用。
      _supported = false;
    }
  }

  /// 更新系統匣 Tooltip、選單進度文字與 macOS 狀態列短百分比標題。
  void updateProgress({
    required String statusText,
    required bool isRunning,
    int? progressPercent,
  }) {
    if (!_initialized || _trayIcon == null) return;
    try {
      _trayIcon!.setTooltip('音律工坊 · SonicCraft — $statusText');
      _statusItem?.label = isRunning ? '進度：$statusText' : '狀態：$statusText';
      _cancelItem?.isEnabled = isRunning;
      if (Platform.isMacOS) {
        _trayIcon!.setTitle(
          isRunning && progressPercent != null ? '$progressPercent%' : null,
        );
      }
    } catch (_) {
      // 忽略單次更新失敗
    }
  }

  void dispose() {
    try {
      _trayIcon?.setVisible(false);
    } catch (_) {
      // 忽略釋放錯誤
    }
    _trayIcon = null;
    _statusItem = null;
    _cancelItem = null;
    _initialized = false;
  }
}
