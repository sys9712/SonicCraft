import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/task_session.dart';
import '../utils/path_utils.dart';
import 'log_service.dart';

/// 管理 `task_session.json` 的原子讀寫與啟動崩潰復原。
class SessionService {
  SessionService({Directory? baseDirectory, this._logService})
    : _baseDirectoryOverride = baseDirectory;

  static const String sessionFileName = 'task_session.json';
  static const String tempSessionFileName = 'task_session.json.tmp';

  final Directory? _baseDirectoryOverride;
  final LogService? _logService;

  Future<void> _saveChain = Future<void>.value();

  Future<Directory> _resolveBaseDir() async {
    final dir =
        _baseDirectoryOverride ?? await getApplicationSupportDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 以原子方式寫入 `task_session.json`（先寫入 `.tmp` 再 `rename` 覆蓋）。
  Future<void> save(TaskSession session) {
    _saveChain = _saveChain.then((_) async {
      final baseDir = await _resolveBaseDir();
      final targetPath = p.join(baseDir.path, sessionFileName);
      final tempPath = p.join(baseDir.path, tempSessionFileName);

      final updated = session.copyWith(updatedAt: DateTime.now());
      final jsonText = const JsonEncoder.withIndent('  ')
          .convert(updated.toJson());
      final bytes = utf8.encode(jsonText);

      final tempFile = File(tempPath);
      await tempFile.writeAsBytes(bytes, flush: true);
      await PathUtils.atomicReplaceFile(
        tempPath: tempPath,
        targetPath: targetPath,
      );
    });
    return _saveChain;
  }

  /// 讀取目前的 `task_session.json`（若不存在或損毀則回傳 null）。
  Future<TaskSession?> load() async {
    final baseDir = await _resolveBaseDir();
    final file = File(p.join(baseDir.path, sessionFileName));
    if (!await file.exists()) return null;

    try {
      final content = await file.readAsString(encoding: utf8);
      final map = jsonDecode(content) as Map<String, dynamic>;
      return TaskSession.fromJson(map);
    } catch (e) {
      _logService?.warn('SESSION', '無法解析 task_session.json，將略過：$e');
      return null;
    }
  }

  /// 清理單一任務項目殘留的暫存檔（`*.tmp.mp3` 及確認目標檔健全時的 `*.bak`）。
  static Future<int> cleanupTempFilesForItem(TaskItem item) async {
    var cleaned = 0;
    final tempCandidates = <String>{
      if (item.tempPath != null && item.tempPath!.isNotEmpty) item.tempPath!,
      PathUtils.buildTempMp3Path(item.outputPath),
      PathUtils.buildTempMp3Path(item.sourcePath),
    };

    for (final candidate in tempCandidates) {
      if (await File(candidate).exists()) {
        await PathUtils.safeDelete(candidate);
        cleaned++;
      }
    }

    // Windows 安全替換備份檔僅在目標檔已存在且大小 > 0 時才清理，避免誤刪唯一副本。
    for (final targetPath in <String>{item.outputPath, item.sourcePath}) {
      final backupPath = '$targetPath.bak';
      if (await File(backupPath).exists()) {
        final targetFile = File(targetPath);
        if (await targetFile.exists() && await targetFile.length() > 0) {
          await PathUtils.safeDelete(backupPath);
          cleaned++;
        }
      }
    }

    return cleaned;
  }

  /// 清理整個工作階段所有項目的殘留暫存檔。
  static Future<int> cleanupTempFilesForSession(TaskSession session) async {
    var total = 0;
    for (final item in session.items) {
      total += await cleanupTempFilesForItem(item);
    }
    return total;
  }

  /// 啟動時檢查是否存在未完成（`status == running`）的任務快照：
  /// 1. 清理殘留的 `*.tmp.mp3` 暫存檔。
  /// 2. 將停留在 `processing` 的項目重置為 `pending`。
  /// 3. 若仍有待處理項目，回傳整理後的 [TaskSession] 供 UI 提示續傳。
  Future<TaskSession?> recoverUnfinishedSession() async {
    final session = await load();
    if (session == null || session.status != SessionStatus.running) {
      return null;
    }

    var cleanedTempCount = 0;
    final recoveredItems = <TaskItem>[];

    for (final item in session.items) {
      cleanedTempCount += await cleanupTempFilesForItem(item);

      if (item.status == TaskStatus.processing) {
        recoveredItems.add(item.copyWith(status: TaskStatus.pending));
      } else {
        recoveredItems.add(item);
      }
    }

    if (cleanedTempCount > 0) {
      _logService?.info('SESSION', '啟動復原已清理 $cleanedTempCount 個殘留暫存檔');
    }

    final hasPending = recoveredItems.any(
      (item) => item.status == TaskStatus.pending,
    );
    if (!hasPending) {
      await clear();
      return null;
    }

    final sanitized = session.copyWith(
      items: recoveredItems,
      updatedAt: DateTime.now(),
    );
    await save(sanitized);
    return sanitized;
  }

  /// 清除 `task_session.json` 與殘留 `.tmp` 檔。
  Future<void> clear() async {
    await _saveChain;
    final baseDir = await _resolveBaseDir();
    await PathUtils.safeDelete(p.join(baseDir.path, sessionFileName));
    await PathUtils.safeDelete(p.join(baseDir.path, tempSessionFileName));
  }
}
