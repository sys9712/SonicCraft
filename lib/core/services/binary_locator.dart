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

/// FFmpeg 更新檢查結果。
class FfmpegUpdateStatus {
  const FfmpegUpdateStatus({
    required this.checked,
    required this.updateAvailable,
    this.currentVersion,
    this.latestVersion,
    required this.message,
  });

  final bool checked;
  final bool updateAvailable;
  final String? currentVersion;
  final String? latestVersion;
  final String message;
}

/// 跨平台外部二進位檔（`ffmpeg` / `ffprobe`）路徑解析、偵測、安裝、更新檢查與低優先權包裝器。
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

  /// 解析 `ffplay` 可執行檔路徑：手動目錄 → 隨 App 打包 → 系統 PATH。
  static String resolveFfplay({String? customDir}) =>
      _resolveBinary('ffplay', customDir: customDir ?? customDirectory);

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
      final result = await Process.run(
        resolvedPath,
        const <String>['-version'],
        stdoutEncoding: null,
        stderrEncoding: null,
      );
      if (result.exitCode != 0) {
        return BinaryCheckInfo(
          name: name,
          installed: false,
          resolvedPath: resolvedPath,
          error: '執行失敗（exitCode ${result.exitCode}）',
        );
      }
      final stdoutText = utf8
          .decode(result.stdout as List<int>, allowMalformed: true)
          .trim();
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

  /// 解析 `apt-cache policy ffmpeg` 輸出，回傳 `(installed, candidate)`。
  static ({String? installed, String? candidate}) parseAptPolicy(String text) {
    String? installed;
    String? candidate;
    for (final rawLine in text.split('\n')) {
      final line = rawLine.trim();
      if (line.startsWith('Installed:') || line.startsWith('已安裝：')) {
        final value = line.split(RegExp(r'[:：]')).skip(1).join(':').trim();
        if (value != '(none)' && value != '（無）' && value.isNotEmpty) {
          installed = value;
        }
      } else if (line.startsWith('Candidate:') || line.startsWith('候選：')) {
        final value = line.split(RegExp(r'[:：]')).skip(1).join(':').trim();
        if (value != '(none)' && value != '（無）' && value.isNotEmpty) {
          candidate = value;
        }
      }
    }
    return (installed: installed, candidate: candidate);
  }

  /// 依平台非阻塞檢查 FFmpeg 是否有可更新版本。
  static Future<FfmpegUpdateStatus> checkForFfmpegUpdate() async {
    try {
      if (Platform.isMacOS) {
        final res = await Process.run(
          'brew',
          const <String>['outdated', '--json=v2', 'ffmpeg'],
          stdoutEncoding: null,
          stderrEncoding: null,
        ).timeout(const Duration(seconds: 15));
        if (res.exitCode != 0) {
          return const FfmpegUpdateStatus(
            checked: false,
            updateAvailable: false,
            message: '無法檢查更新（請確認已安裝 Homebrew 與網路連線）',
          );
        }
        final raw = utf8.decode(res.stdout as List<int>, allowMalformed: true);
        final json = jsonDecode(raw) as Map<String, dynamic>;
        final formulae = (json['formulae'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .toList();
        for (final f in formulae) {
          if (f['name'] == 'ffmpeg') {
            final cur = (f['installed_versions'] as List<dynamic>?)?.join(', ');
            final latest = f['current_version']?.toString();
            return FfmpegUpdateStatus(
              checked: true,
              updateAvailable: true,
              currentVersion: cur,
              latestVersion: latest,
              message: '發現可更新版本：${latest ?? '新版'}（目前：${cur ?? '未知'}）',
            );
          }
        }
        return const FfmpegUpdateStatus(
          checked: true,
          updateAvailable: false,
          message: 'FFmpeg 已是最新版本（Homebrew）',
        );
      }

      if (Platform.isWindows) {
        final res = await Process.run(
          'winget',
          const <String>['upgrade', '--id', 'Gyan.FFmpeg', '-e'],
          stdoutEncoding: null,
          stderrEncoding: null,
        ).timeout(const Duration(seconds: 20));
        final out = utf8.decode(res.stdout as List<int>, allowMalformed: true);
        final hasUpgrade =
            out.contains('Gyan.FFmpeg') &&
            !out.toLowerCase().contains('no available upgrade');
        return FfmpegUpdateStatus(
          checked: true,
          updateAvailable: hasUpgrade,
          message: hasUpgrade
              ? '發現 Gyan.FFmpeg 有可用更新，可點選更新按鈕升級。'
              : 'FFmpeg 已是最新版本（或未透過 winget 安裝）',
        );
      }

      // Linux：使用 apt-cache policy 比對已安裝與候選版本
      final hasAptCache = await _commandExists('apt-cache');
      if (!hasAptCache) {
        return const FfmpegUpdateStatus(
          checked: false,
          updateAvailable: false,
          message: '找不到 apt-cache，無法自動檢查更新。',
        );
      }
      final res = await Process.run(
        'apt-cache',
        const <String>['policy', 'ffmpeg'],
        stdoutEncoding: null,
        stderrEncoding: null,
      ).timeout(const Duration(seconds: 10));
      if (res.exitCode != 0) {
        return const FfmpegUpdateStatus(
          checked: false,
          updateAvailable: false,
          message: '檢查更新失敗（apt-cache policy 回傳異常）。',
        );
      }
      final out = utf8.decode(res.stdout as List<int>, allowMalformed: true);
      final parsed = parseAptPolicy(out);
      if (parsed.installed == null || parsed.candidate == null) {
        return const FfmpegUpdateStatus(
          checked: true,
          updateAvailable: false,
          message: '尚未透過 apt 安裝 ffmpeg，無法比對套件版本。',
        );
      }
      if (parsed.installed != parsed.candidate) {
        return FfmpegUpdateStatus(
          checked: true,
          updateAvailable: true,
          currentVersion: parsed.installed,
          latestVersion: parsed.candidate,
          message: '可更新：${parsed.installed} → ${parsed.candidate}',
        );
      }
      return FfmpegUpdateStatus(
        checked: true,
        updateAvailable: false,
        currentVersion: parsed.installed,
        latestVersion: parsed.candidate,
        message: 'FFmpeg 已是 apt 套件庫最新版本（${parsed.installed}）',
      );
    } on TimeoutException {
      return const FfmpegUpdateStatus(
        checked: false,
        updateAvailable: false,
        message: '檢查更新逾時，請稍後再試。',
      );
    } catch (e) {
      return FfmpegUpdateStatus(
        checked: false,
        updateAvailable: false,
        message: '無法檢查更新：$e',
      );
    }
  }

  /// 依平台嘗試透過系統套件管理員自動安裝或更新 `ffmpeg`（內含 `ffprobe`）。
  ///
  /// - 使用 `Utf8Decoder(allowMalformed: true)` 避免非 UTF-8 輸出拋錯。
  /// - 先等待 `process.exitCode`，再以 2 秒逾時排空輸出並取消訂閱，避免子行程殘留 FD 造成卡死。
  static Future<({bool success, String message})> autoInstallFfmpeg({
    bool isUpgrade = false,
    void Function(String line)? onLog,
  }) async {
    String executable;
    List<String> args;
    String label;

    if (Platform.isMacOS) {
      executable = 'brew';
      args = <String>[isUpgrade ? 'upgrade' : 'install', 'ffmpeg'];
      label = 'Homebrew (brew ${args.join(' ')})';
    } else if (Platform.isWindows) {
      executable = 'winget';
      args = <String>[
        isUpgrade ? 'upgrade' : 'install',
        '--id',
        'Gyan.FFmpeg',
        '-e',
        '--accept-source-agreements',
        '--accept-package-agreements',
      ];
      label = 'winget (${args.first} Gyan.FFmpeg)';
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

    onLog?.call('開始執行 FFmpeg ${isUpgrade ? '更新' : '安裝'}：$label');
    StreamSubscription<String>? stdoutSub;
    StreamSubscription<String>? stderrSub;
    try {
      final process = await Process.start(executable, args);
      const decoder = Utf8Decoder(allowMalformed: true);
      stdoutSub = process.stdout
          .transform(decoder)
          .transform(const LineSplitter())
          .listen((line) => onLog?.call(line), onError: (_) {});
      stderrSub = process.stderr
          .transform(decoder)
          .transform(const LineSplitter())
          .listen((line) => onLog?.call(line), onError: (_) {});

      final code = await process.exitCode;
      // 行程結束後最多等待 2 秒排空剩餘輸出，避免子行程繼承 FD 導致永遠懸掛。
      await Future.wait(<Future<void>>[
        stdoutSub.asFuture<void>().timeout(
          const Duration(seconds: 2),
          onTimeout: () {},
        ),
        stderrSub.asFuture<void>().timeout(
          const Duration(seconds: 2),
          onTimeout: () {},
        ),
      ]);

      if (code == 0) {
        return (
          success: true,
          message: 'FFmpeg ${isUpgrade ? '更新' : '安裝／確認'}完成，已重新偵測版本。',
        );
      }
      return (
        success: false,
        message: '執行失敗（exitCode $code），請確認權限或套件管理員狀態，或改用「手動選取目錄」。',
      );
    } on ProcessException catch (e) {
      return (
        success: false,
        message: '找不到安裝工具 "$executable"（${e.message}），請手動安裝或選取目錄。',
      );
    } catch (e) {
      return (success: false, message: '安裝過程發生例外：$e');
    } finally {
      await stdoutSub?.cancel();
      await stderrSub?.cancel();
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
