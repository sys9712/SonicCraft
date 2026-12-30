import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../utils/time_formatter.dart';

/// 日誌等級。
enum LogLevel { info, warning, error }

/// 單筆日誌項目。
class LogEntry {
  const LogEntry({
    required this.timestamp,
    required this.tag,
    required this.level,
    required this.message,
  });

  final DateTime timestamp;
  final String tag;
  final LogLevel level;
  final String message;

  String formatLine() {
    final time = TimeFormatter.formatLogLineTime(timestamp);
    final levelTag = switch (level) {
      LogLevel.info => 'INFO',
      LogLevel.warning => 'WARN',
      LogLevel.error => 'ERROR',
    };
    return '[$time] [$tag] [$levelTag] $message';
  }
}

/// 統一日誌服務：同時即時推送給 UI 與非同步寫入 `logs/YYYY-MM-DD_HHMMSS.log`。
class LogService {
  LogService({Directory? baseDirectory, this._maxInMemoryEntries = 2000})
    : _baseDirectoryOverride = baseDirectory;

  final Directory? _baseDirectoryOverride;
  final int _maxInMemoryEntries;

  final List<LogEntry> _entries = [];
  final StreamController<LogEntry> _controller =
      StreamController<LogEntry>.broadcast();

  File? _logFile;
  Future<void> _writeChain = Future<void>.value();

  List<LogEntry> get entries => List.unmodifiable(_entries);
  Stream<LogEntry> get stream => _controller.stream;
  String? get currentLogFilePath => _logFile?.path;

  /// 初始化本次執行階段的 Log 檔案（`logs/YYYY-MM-DD_HHMMSS.log`）。
  Future<void> init() async {
    if (_logFile != null) return;
    final baseDir =
        _baseDirectoryOverride ?? await getApplicationSupportDirectory();
    final logsDir = Directory(p.join(baseDir.path, 'logs'));
    if (!await logsDir.exists()) {
      await logsDir.create(recursive: true);
    }
    final timestamp = TimeFormatter.formatLogFileTimestamp(DateTime.now());
    _logFile = File(p.join(logsDir.path, '$timestamp.log'));
  }

  /// 記錄一般訊息。
  void info(String tag, String message) {
    _add(tag, LogLevel.info, message);
  }

  /// 記錄警告訊息。
  void warn(String tag, String message) {
    _add(tag, LogLevel.warning, message);
  }

  /// 記錄錯誤訊息。
  void error(String tag, String message) {
    _add(tag, LogLevel.error, message);
  }

  void _add(String tag, LogLevel level, String message) {
    final entry = LogEntry(
      timestamp: DateTime.now(),
      tag: tag,
      level: level,
      message: message,
    );
    _entries.add(entry);
    if (_entries.length > _maxInMemoryEntries) {
      _entries.removeRange(0, _entries.length - _maxInMemoryEntries);
    }
    if (!_controller.isClosed) {
      _controller.add(entry);
    }
    _enqueueDiskWrite('${entry.formatLine()}\n');
  }

  void _enqueueDiskWrite(String line) {
    _writeChain = _writeChain.then((_) async {
      try {
        if (_logFile == null) {
          await init();
        }
        final file = _logFile;
        if (file != null) {
          await file.writeAsString(
            line,
            mode: FileMode.append,
            encoding: utf8,
            flush: false,
          );
        }
      } catch (_) {
        // 避免日誌寫入失敗中斷主流程
      }
    });
  }

  /// 清空記憶體中的顯示紀錄（不刪除磁碟日誌檔）。
  void clearInMemory() {
    _entries.clear();
  }

  /// 等待所有背景寫入完成。
  Future<void> flush() => _writeChain;

  Future<void> dispose() async {
    await flush();
    await _controller.close();
  }
}
