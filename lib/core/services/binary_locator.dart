import 'dart:io';

import 'package:path/path.dart' as p;

/// 跨平台外部二進位檔（`ffmpeg` / `ffprobe`）路徑解析與低優先權指令包裝器。
class BinaryLocator {
  const BinaryLocator._();

  /// 解析 `ffmpeg` 可執行檔路徑：優先尋找隨 App 打包的二進位檔，找不到時退回系統 PATH。
  static String resolveFfmpeg() => _resolveBinary('ffmpeg');

  /// 解析 `ffprobe` 可執行檔路徑：優先尋找隨 App 打包的二進位檔，找不到時退回系統 PATH。
  static String resolveFfprobe() => _resolveBinary('ffprobe');

  static String _resolveBinary(String baseName) {
    final exeName = Platform.isWindows ? '$baseName.exe' : baseName;
    final exeDir = p.dirname(Platform.resolvedExecutable);

    final candidates = <String>[
      p.join(exeDir, exeName),
      p.join(exeDir, 'bin', exeName),
      if (Platform.isMacOS)
        p.normalize(p.join(exeDir, '..', 'Resources', 'bin', exeName)),
      if (Platform.isMacOS)
        p.normalize(p.join(exeDir, '..', 'Resources', exeName)),
    ];

    for (final candidate in candidates) {
      if (File(candidate).existsSync()) {
        return candidate;
      }
    }

    return exeName;
  }

  /// 依作業系統包裝低優先權執行指令，一律回傳 `(executable, args)` 參數陣列。
  ///
  /// - macOS / Linux：`nice -n 10 <executable> <args...>`
  /// - Windows：`cmd /c start "" /B /WAIT /BELOWNORMAL <executable> <args...>`
  static ({String executable, List<String> arguments}) wrapLowPriorityCommand(
    String executable,
    List<String> args, {
    bool? isWindowsOverride,
  }) {
    final isWin = isWindowsOverride ?? Platform.isWindows;
    if (isWin) {
      return (
        executable: 'cmd',
        arguments: <String>[
          '/c',
          'start',
          '""',
          '/B',
          '/WAIT',
          '/BELOWNORMAL',
          executable,
          ...args,
        ],
      );
    }

    return (
      executable: 'nice',
      arguments: <String>['-n', '10', executable, ...args],
    );
  }
}
