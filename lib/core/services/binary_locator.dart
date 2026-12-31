import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// 單一外部工具（`ffmpeg` / `ffprobe`）的偵測結果。
class BinaryCheckInfo {
  const BinaryCheckInfo({
    required this.name,
    required this.installed,
    required this.resolvedPath,
    this.versionLine,
    this.error,
  });

  final String name;
  final bool installed;
  final String resolvedPath;
  final String? versionLine;
  final String? error;
}

/// `ffmpeg` 與 `ffprobe` 的整體偵測狀態。
class FfmpegEnvironmentStatus {
  const FfmpegEnvironmentStatus({required this.ffmpeg, required this.ffprobe});

  final BinaryCheckInfo ffmpeg;
  final BinaryCheckInfo ffprobe;

  bool get isReady => ffmpeg.installed && ffprobe.installed;
}

/// 跨平台外部二進位檔（`ffmpeg` / `ffprobe`）路徑解析、自動偵測、自動安裝與低優先權包裝器。
class BinaryLocator {
  const BinaryLocator._();

  /// 全域目前套用的手動指定目錄（啟動時由設定檔載入）。
  static String? customDirectory;

  /// 解析 `ffmpeg` 可執行檔路徑：手動目錄 → 隨 App 打包 → 系統 PATH。
  static String resolveFfmpeg({String? customDir}) =>
      _resolveBinary('ffmpeg', customDir: customDir ?? customDirectory);

  /// 解析 `ffprobe` 可執行檔路徑：手動目錄 → 隨 App 打包 → 系統 PATH。
  static String resolveFfprobe({String? customDir}) =>
      _resolveBinary('ffprobe', customDir: customDir ?? customDirectory);

  static String _resolveBinary(String baseName, {String? customDir}) {
    final exeName = Platform.isWindows ? '$baseName.exe' : baseName;
    final exeDir = p.dirname(Platform.resolvedExecutable);

    final candidates = <String>[
      if (customDir != null && customDir.trim().isNotEmpty) ...<String>[
        p.join(customDir.trim(), exeName),
        p.join(customDir.trim(), 'bin', exeName),
      ],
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

  /// 啟動或使用者要求時偵測 `ffmpeg` 與 `ffprobe` 是否可用並取得版本字串。
  static Future<FfmpegEnvironmentStatus> detectEnvironment({
    String? customDir,
  }) async {
    final results = await Future.wait(<Future<BinaryCheckInfo>>[
      _probeVersion('ffmpeg', resolveFfmpeg(customDir: customDir)),
      _probeVersion('ffprobe', resolveFfprobe(customDir: customDir)),
    ]);
    return FfmpegEnvironmentStatus(ffmpeg: results[0], ffprobe: results[1]);
  }

  static Future<BinaryCheckInfo> _probeVersion(
    String name,
    String resolvedPath,
  ) async {
    try {
      final result = await Process.run(resolvedPath, const <String>[
        '-version',
      ]);
      if (result.exitCode != 0) {
        return BinaryCheckInfo(
          name: name,
          installed: false,
          resolvedPath: resolvedPath,
          error: '執行失敗（exitCode ${result.exitCode}）',
        );
      }
      final stdoutText = (result.stdout as String? ?? '').trim();
      final firstLine = stdoutText
          .split('\n')
          .map((l) => l.trim())
          .firstWhere((l) => l.isNotEmpty, orElse: () => '已安裝');
      return BinaryCheckInfo(
        name: name,
        installed: true,
        resolvedPath: resolvedPath,
        versionLine: firstLine,
      );
    } on ProcessException catch (e) {
      return BinaryCheckInfo(
        name: name,
        installed: false,
        resolvedPath: resolvedPath,
        error: e.message,
      );
    } catch (e) {
      return BinaryCheckInfo(
        name: name,
        installed: false,
        resolvedPath: resolvedPath,
        error: e.toString(),
      );
    }
  }

  /// 依平台嘗試透過系統套件管理員自動安裝 `ffmpeg`（內含 `ffprobe`）。
  ///
  /// 回傳 `(success, message)`，並透過 [onLog] 串流輸出安裝進度。
  static Future<({bool success, String message})> autoInstallFfmpeg({
    void Function(String line)? onLog,
  }) async {
    String executable;
    List<String> args;
    String label;

    if (Platform.isMacOS) {
      executable = 'brew';
      args = const <String>['install', 'ffmpeg'];
      label = 'Homebrew (brew install ffmpeg)';
    } else if (Platform.isWindows) {
      executable = 'winget';
      args = const <String>[
        'install',
        '--id',
        'Gyan.FFmpeg',
        '-e',
        '--accept-source-agreements',
        '--accept-package-agreements',
      ];
      label = 'winget (Gyan.FFmpeg)';
    } else {
      final hasPkexec = await _commandExists('pkexec');
      final hasApt = await _commandExists('apt-get');
      if (!hasApt) {
        return (
          success: false,
          message: '找不到 apt-get，請自行透過系統套件管理員安裝 ffmpeg 或手動指定安裝目錄。',
        );
      }
      if (hasPkexec) {
        executable = 'pkexec';
        args = const <String>['apt-get', 'install', '-y', 'ffmpeg'];
        label = 'pkexec apt-get install -y ffmpeg';
      } else {
        executable = 'sudo';
        args = const <String>['-n', 'apt-get', 'install', '-y', 'ffmpeg'];
        label = 'sudo -n apt-get install -y ffmpeg';
      }
    }

    onLog?.call('開始自動安裝 FFmpeg：$label');
    try {
      final process = await Process.start(executable, args);
      final stdoutSub = process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) => onLog?.call(line));
      final stderrSub = process.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) => onLog?.call(line));

      final code = await process.exitCode;
      await Future.wait(<Future<void>>[
        stdoutSub.asFuture<void>(),
        stderrSub.asFuture<void>(),
      ]);

      if (code == 0) {
        return (success: true, message: 'FFmpeg 自動安裝完成，正在重新偵測版本...');
      }
      return (
        success: false,
        message: '自動安裝失敗（exitCode $code），請確認已安裝套件管理員或權限，或改用「手動選取目錄」。',
      );
    } on ProcessException catch (e) {
      return (
        success: false,
        message: '找不到安裝工具 "$executable"（${e.message}），請手動安裝或選取目錄。',
      );
    }
  }

  static Future<bool> _commandExists(String cmd) async {
    try {
      final res = await Process.run('which', <String>[cmd]);
      return res.exitCode == 0;
    } catch (_) {
      return false;
    }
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
