import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// 跨平台單一執行實體鎖（Pure Dart `dart:io`，零額外套件）。
///
/// - 使用 OS 層級獨占檔案鎖（`FileLock.exclusive`），行程意外當機時由 OS 自動釋放。
/// - 搭配本機 loopback `ServerSocket`，第二個實體啟動時會喚起既有主視窗（含縮至系統匣狀態）。
class SingleInstanceService {
  SingleInstanceService({
    Directory? lockDirectory,
    this.lockFileName = 'soniccraft.instance.lock',
    this.portFileName = 'soniccraft.instance.port',
  }) : _lockDir = lockDirectory ?? Directory.systemTemp;

  final Directory _lockDir;
  final String lockFileName;
  final String portFileName;

  RandomAccessFile? _lockFile;
  ServerSocket? _server;

  String get _lockPath => p.join(_lockDir.path, lockFileName);
  String get _portPath => p.join(_lockDir.path, portFileName);

  /// 嘗試取得單一實體鎖。若已存在其他實體，嘗試送出 `SHOW` 喚起指令後回傳 `false`。
  Future<bool> acquireOrNotifyExisting({
    void Function()? onActivateRequested,
  }) async {
    if (!await _lockDir.exists()) {
      await _lockDir.create(recursive: true);
    }

    // 先檢查既有 loopback 埠是否存活（跨平台包含 POSIX 同行程測試皆可即時偵測並喚起）。
    if (await _notifyExistingInstance()) {
      return false;
    }

    final raf = await File(_lockPath).open(mode: FileMode.append);
    try {
      await raf.lock(FileLock.exclusive);
      _lockFile = raf;
    } on FileSystemException {
      await raf.close();
      await _notifyExistingInstance();
      return false;
    }

    // 啟動本機 loopback 喚起監聽器
    try {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      _server = server;
      await File(_portPath).writeAsString('${server.port}', flush: true);
      server.listen((socket) {
        socket
            .cast<List<int>>()
            .transform(utf8.decoder)
            .listen(
              (chunk) {
                if (chunk.contains('SHOW')) {
                  onActivateRequested?.call();
                }
              },
              onDone: socket.destroy,
              onError: (_) => socket.destroy(),
            );
      });
    } catch (_) {
      // 監聽埠失敗仍保留獨占鎖，確保不啟動第二個實體。
    }

    return true;
  }

  Future<bool> _notifyExistingInstance() async {
    try {
      final portFile = File(_portPath);
      if (!await portFile.exists()) return false;
      final port = int.tryParse((await portFile.readAsString()).trim());
      if (port == null || port <= 0) return false;

      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        port,
        timeout: const Duration(milliseconds: 500),
      );
      socket.write('SHOW\n');
      await socket.flush();
      await socket.close();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> dispose() async {
    await _server?.close();
    _server = null;
    try {
      await _lockFile?.unlock();
    } catch (_) {
      // 忽略解鎖錯誤
    }
    try {
      await _lockFile?.close();
    } catch (_) {
      // 忽略關檔錯誤
    }
    _lockFile = null;
    try {
      final portFile = File(_portPath);
      if (await portFile.exists()) await portFile.delete();
    } catch (_) {
      // 忽略清理錯誤
    }
  }
}
