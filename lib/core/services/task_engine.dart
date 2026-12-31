import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:path/path.dart' as p;

import '../models/task_session.dart';
import 'binary_locator.dart';
import 'log_service.dart';
import 'session_service.dart';

/// 單一任務項目的執行回呼。
typedef TaskItemExecutor = Future<void> Function(
  TaskItem item,
  bool Function() isCancelled,
  void Function(Process process) registerProcess,
);

/// 共用背景任務引擎：動態 CPU 並發控制、行程優先權降級、斷點狀態寫入與取消控制。
class TaskEngine {
  TaskEngine({
    required this._sessionService,
    required this._logService,
    int? maxConcurrent,
  }) : maxConcurrent = maxConcurrent ?? defaultMaxConcurrent();

  final SessionService _sessionService;
  final LogService _logService;

  /// 最大並發任務數（預設為邏輯核心數的一半，最少 1）。
  final int maxConcurrent;

  final Set<Process> _activeProcesses = <Process>{};
  bool _isRunning = false;
  bool _cancelRequested = false;

  bool get isRunning => _isRunning;
  bool get isCancelRequested => _cancelRequested;

  /// 依規格計算預設最大並發數：`max(1, (Platform.numberOfProcessors * 0.5).floor())`。
  static int defaultMaxConcurrent() {
    return math.max(1, (Platform.numberOfProcessors * 0.5).floor());
  }

  /// 以跨平台低優先權方式啟動外部子行程（全程使用參數陣列，禁止拼接 Shell 字串）。
  Future<ProcessResult> runLowPriorityCommand(
    String executable,
    List<String> args, {
    void Function(Process process)? onProcessStarted,
  }) async {
    final wrapped = BinaryLocator.wrapLowPriorityCommand(executable, args);
    final process = await Process.start(wrapped.executable, wrapped.arguments);
    _activeProcesses.add(process);
    onProcessStarted?.call(process);

    final stdoutBuffer = StringBuffer();
    final stderrBuffer = StringBuffer();

    final stdoutDone = process.stdout
        .transform(const SystemEncoding().decoder)
        .listen(stdoutBuffer.write)
        .asFuture<void>();
    final stderrDone = process.stderr
        .transform(const SystemEncoding().decoder)
        .listen(stderrBuffer.write)
        .asFuture<void>();

    try {
      final exitCode = await process.exitCode;
      await Future.wait([stdoutDone, stderrDone]);
      return ProcessResult(
        process.pid,
        exitCode,
        stdoutBuffer.toString(),
        stderrBuffer.toString(),
      );
    } finally {
      _activeProcesses.remove(process);
    }
  }

  /// 依並發池排程執行整個 [TaskSession] 中的待處理項目。
  Future<TaskSession> runSession({
    required TaskSession session,
    required TaskItemExecutor executor,
    void Function(TaskSession updatedSession)? onSessionUpdated,
  }) async {
    if (_isRunning) {
      throw StateError('已有任務正在執行中');
    }

    _isRunning = true;
    _cancelRequested = false;

    var currentSession = session.copyWith(
      status: SessionStatus.running,
      updatedAt: DateTime.now(),
    );
    await _sessionService.save(currentSession);
    onSessionUpdated?.call(currentSession);

    final tag = currentSession.toolType.logTag;
    final pendingIndices = <int>[];
    for (var i = 0; i < currentSession.items.length; i++) {
      if (currentSession.items[i].status == TaskStatus.pending) {
        pendingIndices.add(i);
      }
    }

    _logService.info(
      tag,
      '開始執行任務（待處理 ${pendingIndices.length} / 總計 ${currentSession.totalCount}，併發上限 $maxConcurrent）',
    );

    final workerCount = math.min(maxConcurrent, pendingIndices.length);
    var cursor = 0;

    Future<void> worker() async {
      while (true) {
        if (_cancelRequested || cursor >= pendingIndices.length) return;
        final itemIndex = pendingIndices[cursor++];
        final item = currentSession.items[itemIndex];
        final displayName = p.basename(item.sourcePath);

        currentSession = _updateItem(
          currentSession,
          itemIndex,
          item.copyWith(status: TaskStatus.processing, clearError: true),
        );
        await _sessionService.save(currentSession);
        onSessionUpdated?.call(currentSession);
        _logService.info(tag, '開始處理：$displayName');

        try {
          await executor(
            currentSession.items[itemIndex],
            () => _cancelRequested,
            (proc) => _activeProcesses.add(proc),
          );

          if (_cancelRequested) {
            currentSession = _updateItem(
              currentSession,
              itemIndex,
              currentSession.items[itemIndex].copyWith(
                status: TaskStatus.cancelled,
              ),
            );
            _logService.warn(tag, '已取消：$displayName');
          } else {
            currentSession = _updateItem(
              currentSession,
              itemIndex,
              currentSession.items[itemIndex].copyWith(
                status: TaskStatus.completed,
                clearError: true,
              ),
            );
            _logService.info(tag, '完成：$displayName');
          }
        } catch (e) {
          if (_cancelRequested) {
            currentSession = _updateItem(
              currentSession,
              itemIndex,
              currentSession.items[itemIndex].copyWith(
                status: TaskStatus.cancelled,
              ),
            );
            _logService.warn(tag, '已中止：$displayName');
          } else {
            currentSession = _updateItem(
              currentSession,
              itemIndex,
              currentSession.items[itemIndex].copyWith(
                status: TaskStatus.failed,
                errorMessage: e.toString(),
              ),
            );
            _logService.error(tag, '處理失敗（$displayName）：$e');
          }
        }

        if (currentSession.items[itemIndex].status == TaskStatus.completed ||
            currentSession.items[itemIndex].status == TaskStatus.cancelled) {
          final cleaned = await SessionService.cleanupTempFilesForItem(
            currentSession.items[itemIndex],
          );
          if (cleaned > 0) {
            _logService.info(tag, '已自動清理 $cleaned 個暫存檔：$displayName');
          }
        }

        await _sessionService.save(currentSession);
        onSessionUpdated?.call(currentSession);
      }
    }

    try {
      if (workerCount > 0) {
        await Future.wait(List.generate(workerCount, (_) => worker()));
      }

      if (_cancelRequested) {
        final cancelledItems = currentSession.items
            .map(
              (item) =>
                  item.status == TaskStatus.pending ||
                      item.status == TaskStatus.processing
                  ? item.copyWith(status: TaskStatus.cancelled)
                  : item,
            )
            .toList();
        currentSession = currentSession.copyWith(items: cancelledItems);
      }

      final cancelledCount = currentSession.items
          .where((item) => item.status == TaskStatus.cancelled)
          .length;

      final finalStatus = _cancelRequested
          ? SessionStatus.cancelled
          : (currentSession.failedCount > 0 &&
                    currentSession.completedCount == 0
                ? SessionStatus.failed
                : SessionStatus.completed);

      if (finalStatus == SessionStatus.completed ||
          finalStatus == SessionStatus.cancelled) {
        final cleanedTotal = await SessionService.cleanupTempFilesForSession(
          currentSession,
        );
        if (cleanedTotal > 0) {
          _logService.info(tag, '任務結束已清理 $cleanedTotal 個殘留暫存檔');
        }
      }

      currentSession = currentSession.copyWith(
        status: finalStatus,
        updatedAt: DateTime.now(),
      );
      await _sessionService.save(currentSession);
      onSessionUpdated?.call(currentSession);

      _logService.info(
        tag,
        _cancelRequested
            ? '任務已停止：已完成 ${currentSession.completedCount}、已取消 $cancelledCount、失敗 ${currentSession.failedCount}（總計 ${currentSession.totalCount}）'
            : '任務結束：成功 ${currentSession.completedCount}、失敗 ${currentSession.failedCount}（總計 ${currentSession.totalCount}）',
      );
      return currentSession;
    } finally {
      _isRunning = false;
      _cancelRequested = false;
      _activeProcesses.clear();
    }
  }

  /// 請求取消目前執行中的任務並終止活躍子行程。
  void cancel() {
    if (!_isRunning) return;
    _cancelRequested = true;
    for (final proc in List<Process>.from(_activeProcesses)) {
      proc.kill(ProcessSignal.sigterm);
    }
  }

  TaskSession _updateItem(TaskSession session, int index, TaskItem newItem) {
    final nextItems = List<TaskItem>.from(session.items);
    nextItems[index] = newItem;
    return session.copyWith(items: nextItems, updatedAt: DateTime.now());
  }
}
