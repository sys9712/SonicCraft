import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

import 'app/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
    final window = WindowManager.instance.getCurrent();
    if (window != null) {
      window.title = '音律工坊 · SonicCraft';
      window.titleBarStyle = TitleBarStyle.hidden;
      window.backgroundColor = const Color(0xFF111113).toNative();
      window.minimumSize = const Size(1040, 680).toNative();
      window.setSize(const Size(1200, 760).toNative(), false);
      window.center();
      window.show();
      window.focus();
    }
  }

  runApp(const Mp3ToolboxApp());
}
