import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

import 'app/app.dart';
import 'core/services/single_instance_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SingleInstanceService? singleInstance;
  if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
    singleInstance = SingleInstanceService();
    final isPrimary = await singleInstance.acquireOrNotifyExisting(
      onActivateRequested: () {
        final window = WindowManager.instance.getCurrent();
        window?.show();
        window?.focus();
      },
    );
    if (!isPrimary) {
      exit(0);
    }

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

  runApp(Mp3ToolboxApp(singleInstanceService: singleInstance));
}
