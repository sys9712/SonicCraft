import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:path/path.dart' as p;
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../core/models/audio_file_item.dart';
import '../core/models/task_session.dart';
import '../core/services/ffmpeg_service.dart';
import '../core/services/ffprobe_service.dart';
import '../core/services/log_service.dart';
import '../core/services/session_service.dart';
import '../core/services/task_engine.dart';
import '../core/utils/natural_sort.dart';
import '../core/utils/path_utils.dart';
import '../features/merge/merge_view.dart';
import '../features/normalize/normalize_view.dart';
import '../features/queue/bottom_task_bar.dart';
import 'theme.dart';

/// 音律工坊 · SonicCraft 應用程式根節點（採用 `ShadApp` Dark Studio 主題）。
class Mp3ToolboxApp extends StatelessWidget {
  const Mp3ToolboxApp({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = buildDarkStudioTheme();
    return ShadApp(
      title: '音律工坊 · SonicCraft',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      theme: theme,
      darkTheme: theme,
      home: const MainShell(),
    );
  }
}

/// 三區主框架：無框頂部列 + 左側導覽欄（210px）+ 右側主工作區 + 底部可展開任務列。
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late final LogService _logService;
  late final SessionService _sessionService;
  late final FfprobeService _ffprobeService;
  late final TaskEngine _taskEngine;
  late final FfmpegService _ffmpegService;

  ToolType _activeTool = ToolType.normalize;

  // 工具 1：音量平均化狀態
  final List<AudioFileItem> _normalizeItems = <AudioFileItem>[];
  final Map<String, TaskStatus> _normalizeStatuses = <String, TaskStatus>{};
  double _targetLufs = -16.0;
  bool _overwriteOriginal = true;
  String? _normalizeOutputDir;

  // 工具 2：MP3 合併狀態
  final List<AudioFileItem> _mergeItems = <AudioFileItem>[];
  MergeSortMode _mergeSortMode = MergeSortMode.naturalName;
  bool _normalizeBeforeMerge = false;

  // 共用任務執行狀態
  TaskSession? _activeSession;
  bool _isRunning = false;
  String _statusSummary = '';
  int _scanGeneration = 0;

  @override
  void initState() {
    super.initState();
    _logService = LogService();
    _sessionService = SessionService(logService: _logService);
    _ffprobeService = FfprobeService(logService: _logService);
    _taskEngine = TaskEngine(
      sessionService: _sessionService,
      logService: _logService,
    );
    _ffmpegService = FfmpegService(
      taskEngine: _taskEngine,
      ffprobeService: _ffprobeService,
      logService: _logService,
    );

    _logService.init().then((_) {
      _logService.info(
        'SYSTEM',
        '音律工坊 · SonicCraft 已啟動（CPU 邏輯核心 ${Platform.numberOfProcessors}，任務併發上限 ${_taskEngine.maxConcurrent}）',
      );
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkUnfinishedTask();
    });
  }

  @override
  void dispose() {
    _scanGeneration++;
    _taskEngine.cancel();
    _logService.dispose();
    super.dispose();
  }

  /// 啟動復原檢查：偵測 `task_session.json` 中是否殘留未完成任務，並彈出 `ShadDialog.alert`。
  Future<void> _checkUnfinishedTask() async {
    final unfinished = await _sessionService.recoverUnfinishedSession();
    if (unfinished == null || !mounted) return;

    await showShadDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return ShadDialog.alert(
          title: const Text('偵測到未完成的任務'),
          description: Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: Text(
              '上次執行的「${unfinished.toolType.displayName}」異常中斷'
              '（已完成 ${unfinished.completedCount}/${unfinished.totalCount}，'
              '尚餘 ${unfinished.pendingCount} 個項目）。\n'
              '系統已自動清理殘留的 .tmp.mp3 暫存檔並保護原始檔案，是否要繼續執行？',
              style: StudioTypography.tabular(
                fontSize: 12.5,
                color: StudioColors.textSecondary,
                height: 1.5,
              ),
            ),
          ),
          actions: [
            ShadButton.outline(
              size: ShadButtonSize.sm,
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                await _sessionService.clear();
                _logService.info('SESSION', '使用者選擇忽略並清除未完成任務紀錄');
              },
              child: const Text('忽略並清除'),
            ),
            ShadButton(
              size: ShadButtonSize.sm,
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _resumeUnfinishedSession(unfinished);
              },
              child: const Text('繼續執行'),
            ),
          ],
        );
      },
    );
  }

  /// 續傳未完成的 `TaskSession`（目前支援音量平均化批次續傳）。
  Future<void> _resumeUnfinishedSession(TaskSession session) async {
    if (session.toolType != ToolType.normalize) {
      await _sessionService.clear();
      return;
    }

    final restoredItems = <AudioFileItem>[];
    final restoredStatuses = <String, TaskStatus>{};

    for (final taskItem in session.items) {
      final file = File(taskItem.sourcePath);
      final stat = await file.exists() ? await file.stat() : null;
      restoredItems.add(
        AudioFileItem(
          id: taskItem.id,
          path: taskItem.sourcePath,
          fileName: p.basename(taskItem.sourcePath),
          sizeBytes: stat?.size ?? 0,
          modifiedAt: stat?.modified ?? DateTime.fromMillisecondsSinceEpoch(0),
          durationMs: taskItem.durationMs,
          probeStatus: taskItem.durationMs != null
              ? AudioProbeStatus.ready
              : AudioProbeStatus.pending,
        ),
      );
      restoredStatuses[taskItem.id] = taskItem.status;
    }

    if (!mounted) return;
    setState(() {
      _activeTool = ToolType.normalize;
      _normalizeItems
        ..clear()
        ..addAll(restoredItems);
      _normalizeStatuses
        ..clear()
        ..addAll(restoredStatuses);
      _targetLufs =
          (session.options['targetLufs'] as num?)?.toDouble() ?? -16.0;
      _overwriteOriginal =
          session.options['overwriteOriginal'] as bool? ?? true;
      _normalizeOutputDir = session.options['outputDir'] as String?;
    });

    await _executeNormalizeSession(session);
  }

  /// 拖入或選取檔案／資料夾後：先立即渲染清單，再於背景分批掃描時長（`maxConcurrent = 4`）。
  Future<void> _ingestPaths(List<String> rawPaths, ToolType targetTool) async {
    final mp3Paths = await PathUtils.collectMp3Files(rawPaths);
    if (mp3Paths.isEmpty || !mounted) return;

    final targetList = targetTool == ToolType.normalize
        ? _normalizeItems
        : _mergeItems;
    final existingCanonical = targetList
        .map((item) => p.canonicalize(item.path))
        .toSet();

    final newlyAdded = <AudioFileItem>[];
    for (final filePath in mp3Paths) {
      final canonical = p.canonicalize(filePath);
      if (!existingCanonical.add(canonical)) continue;
      final file = File(filePath);
      final stat = await file.stat();
      newlyAdded.add(
        AudioFileItem(
          id: '${DateTime.now().microsecondsSinceEpoch}_${newlyAdded.length}_$canonical',
          path: filePath,
          fileName: p.basename(filePath),
          sizeBytes: stat.size,
          modifiedAt: stat.modified,
          probeStatus: AudioProbeStatus.pending,
        ),
      );
    }

    if (newlyAdded.isEmpty || !mounted) return;

    setState(() {
      targetList.addAll(newlyAdded);
      if (targetTool == ToolType.merge) {
        _applyMergeSort(_mergeSortMode);
      }
      _statusSummary = '已載入 ${newlyAdded.length} 個 MP3，背景掃描時長中...';
    });

    _logService.info(
      targetTool.logTag,
      '已載入 ${newlyAdded.length} 個 MP3 檔案，開始背景掃描音訊資訊',
    );
    unawaited(_scanDurationsInBackground(newlyAdded, targetTool));
  }

  /// 背景分批掃描音訊時長與格式（`maxConcurrent = 4`）。
  Future<void> _scanDurationsInBackground(
    List<AudioFileItem> batch,
    ToolType targetTool,
  ) async {
    final generation = _scanGeneration;
    await _ffprobeService.scanBatch(
      batch,
      maxConcurrent: 4,
      isCancelled: () => !mounted || generation != _scanGeneration,
      onItemUpdated: (updated) {
        if (!mounted || generation != _scanGeneration) return;
        final list = targetTool == ToolType.normalize
            ? _normalizeItems
            : _mergeItems;
        final idx = list.indexWhere((e) => e.id == updated.id);
        if (idx == -1) return;
        setState(() {
          list[idx] = updated;
        });
      },
    );

    if (!mounted || generation != _scanGeneration) return;
    if (!_isRunning) {
      setState(() {
        _statusSummary = '音訊資訊掃描完成';
      });
    }
  }

  Future<void> _pickFiles(ToolType targetTool) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>['mp3'],
      allowMultiple: true,
    );
    if (result == null) return;
    final paths = result.paths.whereType<String>().toList();
    await _ingestPaths(paths, targetTool);
  }

  Future<void> _pickFolder(ToolType targetTool) async {
    final dirPath = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '選擇包含 MP3 的資料夾',
    );
    if (dirPath == null || dirPath.isEmpty) return;
    await _ingestPaths(<String>[dirPath], targetTool);
  }

  Future<void> _pickNormalizeOutputDir() async {
    final dirPath = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '選擇音量平均化輸出目錄',
    );
    if (dirPath == null || dirPath.isEmpty || !mounted) return;
    setState(() => _normalizeOutputDir = dirPath);
  }

  void _applyMergeSort(MergeSortMode mode) {
    _mergeSortMode = mode;
    switch (mode) {
      case MergeSortMode.naturalName:
        _mergeItems.sort((a, b) => NaturalSort.compare(a.fileName, b.fileName));
      case MergeSortMode.modifiedTime:
        _mergeItems.sort((a, b) => a.modifiedAt.compareTo(b.modifiedAt));
      case MergeSortMode.duration:
        _mergeItems.sort(
          (a, b) => (a.durationMs ?? 0).compareTo(b.durationMs ?? 0),
        );
      case MergeSortMode.trackNumber:
        _mergeItems.sort((a, b) {
          final ta = a.trackNumber ?? 999999;
          final tb = b.trackNumber ?? 999999;
          final cmp = ta.compareTo(tb);
          return cmp != 0 ? cmp : NaturalSort.compare(a.fileName, b.fileName);
        });
    }
  }

  /// 啟動工具 1：批次音量平均化任務。
  Future<void> _startNormalize() async {
    if (_isRunning || _normalizeItems.isEmpty) return;
    if (!_overwriteOriginal &&
        (_normalizeOutputDir == null || _normalizeOutputDir!.isEmpty)) {
      return;
    }

    final now = DateTime.now();
    final taskItems = _normalizeItems.map((item) {
      final outPath = _overwriteOriginal
          ? item.path
          : PathUtils.buildOutputPathInDir(item.path, _normalizeOutputDir!);
      final tempPath = _overwriteOriginal
          ? PathUtils.buildTempMp3Path(outPath)
          : null;
      return TaskItem(
        id: item.id,
        sourcePath: item.path,
        outputPath: outPath,
        tempPath: tempPath,
        durationMs: item.durationMs,
        status: TaskStatus.pending,
      );
    }).toList();

    final session = TaskSession(
      id: 'norm_${now.millisecondsSinceEpoch}',
      toolType: ToolType.normalize,
      status: SessionStatus.running,
      createdAt: now,
      updatedAt: now,
      items: taskItems,
      options: <String, dynamic>{
        'targetLufs': _targetLufs,
        'overwriteOriginal': _overwriteOriginal,
        'outputDir': _normalizeOutputDir,
      },
    );

    await _executeNormalizeSession(session);
  }

  Future<void> _executeNormalizeSession(TaskSession session) async {
    final targetLufs =
        (session.options['targetLufs'] as num?)?.toDouble() ?? _targetLufs;

    setState(() {
      _isRunning = true;
      _activeSession = session;
      _statusSummary = '音量平均化執行中（目標 ${targetLufs.toStringAsFixed(1)} LUFS）...';
      for (final item in session.items) {
        _normalizeStatuses[item.id] = item.status;
      }
    });

    try {
      final finished = await _taskEngine.runSession(
        session: session,
        onSessionUpdated: (updated) {
          if (!mounted) return;
          setState(() {
            _activeSession = updated;
            for (final item in updated.items) {
              _normalizeStatuses[item.id] = item.status;
            }
            _statusSummary =
                '音量平均化：已完成 ${updated.completedCount}/${updated.totalCount}'
                '${updated.failedCount > 0 ? '（失敗 ${updated.failedCount}）' : ''}';
          });
        },
        executor: (item, isCancelled, registerProcess) async {
          await _ffmpegService.normalizeFile(
            inputPath: item.sourcePath,
            outputPath: item.outputPath,
            targetLufs: targetLufs,
            isCancelled: isCancelled,
            onProcessStarted: registerProcess,
          );
        },
      );

      if (finished.status == SessionStatus.completed) {
        await _sessionService.clear();
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRunning = false;
        });
      }
    }
  }

  /// 啟動工具 2：MP3 合併與時間紀錄檔（`.txt`）輸出。
  Future<void> _startMerge() async {
    if (_isRunning || _mergeItems.length < 2) return;

    final savePath = await FilePicker.platform.saveFile(
      dialogTitle: '選擇合併後的 MP3 儲存位置',
      fileName: 'merged_audio.mp3',
      type: FileType.custom,
      allowedExtensions: const <String>['mp3'],
    );
    if (savePath == null || savePath.isEmpty || !mounted) return;

    final outputMp3Path = savePath.toLowerCase().endsWith('.mp3')
        ? savePath
        : '$savePath.mp3';

    final now = DateTime.now();
    final session = TaskSession(
      id: 'merge_${now.millisecondsSinceEpoch}',
      toolType: ToolType.merge,
      status: SessionStatus.running,
      createdAt: now,
      updatedAt: now,
      items: <TaskItem>[
        TaskItem(
          id: 'merge_job',
          sourcePath: _mergeItems.first.path,
          outputPath: outputMp3Path,
          tempPath: PathUtils.buildTempMp3Path(outputMp3Path),
          status: TaskStatus.pending,
        ),
      ],
      options: <String, dynamic>{
        'normalizeBeforeMerge': _normalizeBeforeMerge,
        'outputMp3Path': outputMp3Path,
      },
    );

    setState(() {
      _isRunning = true;
      _activeSession = session;
      _statusSummary = '準備合併 ${_mergeItems.length} 個 MP3 檔案...';
    });

    try {
      final finished = await _taskEngine.runSession(
        session: session,
        onSessionUpdated: (updated) {
          if (!mounted) return;
          setState(() => _activeSession = updated);
        },
        executor: (item, isCancelled, _) async {
          final result = await _ffmpegService.mergeFiles(
            items: List<AudioFileItem>.from(_mergeItems),
            outputMp3Path: outputMp3Path,
            normalizeBeforeMerge: _normalizeBeforeMerge,
            targetLufs: _targetLufs,
            isCancelled: isCancelled,
            onProgress: (msg) {
              if (!mounted) return;
              setState(() => _statusSummary = msg);
            },
          );
          if (mounted) {
            setState(() {
              _statusSummary =
                  '合併完成：${p.basename(result.outputAudioPath)} + ${p.basename(result.chapterTxtPath)}';
            });
          }
        },
      );

      if (finished.status == SessionStatus.completed) {
        await _sessionService.clear();
      }
    } finally {
      if (mounted) {
        setState(() => _isRunning = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: StudioColors.workspaceBg,
      child: Column(
        children: [
          _buildTitleBar(),
          Expanded(
            child: Row(
              children: [
                _buildSidebar(),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        child: IndexedStack(
                          index: _activeTool == ToolType.normalize ? 0 : 1,
                          children: [
                            NormalizeView(
                              items: _normalizeItems,
                              itemStatuses: _normalizeStatuses,
                              targetLufs: _targetLufs,
                              overwriteOriginal: _overwriteOriginal,
                              outputDir: _normalizeOutputDir,
                              isRunning: _isRunning,
                              onFilesDropped: (paths) =>
                                  _ingestPaths(paths, ToolType.normalize),
                              onPickFiles: () => _pickFiles(ToolType.normalize),
                              onPickFolder: () =>
                                  _pickFolder(ToolType.normalize),
                              onClearAll: () {
                                setState(() {
                                  _normalizeItems.clear();
                                  _normalizeStatuses.clear();
                                });
                              },
                              onRemoveItem: (id) {
                                setState(() {
                                  _normalizeItems.removeWhere(
                                    (e) => e.id == id,
                                  );
                                  _normalizeStatuses.remove(id);
                                });
                              },
                              onTargetLufsChanged: (value) =>
                                  setState(() => _targetLufs = value),
                              onOverwriteChanged: (value) =>
                                  setState(() => _overwriteOriginal = value),
                              onPickOutputDir: _pickNormalizeOutputDir,
                              onStart: _startNormalize,
                            ),
                            MergeView(
                              items: _mergeItems,
                              sortMode: _mergeSortMode,
                              normalizeBeforeMerge: _normalizeBeforeMerge,
                              isRunning: _isRunning,
                              onFilesDropped: (paths) =>
                                  _ingestPaths(paths, ToolType.merge),
                              onPickFiles: () => _pickFiles(ToolType.merge),
                              onPickFolder: () => _pickFolder(ToolType.merge),
                              onClearAll: () {
                                setState(() => _mergeItems.clear());
                              },
                              onRemoveItem: (id) {
                                setState(() {
                                  _mergeItems.removeWhere((e) => e.id == id);
                                });
                              },
                              onReorder: (oldIndex, newIndex) {
                                setState(() {
                                  final moved = _mergeItems.removeAt(oldIndex);
                                  _mergeItems.insert(newIndex, moved);
                                });
                              },
                              onSortModeChanged: (mode) {
                                setState(() => _applyMergeSort(mode));
                              },
                              onNormalizeBeforeMergeChanged: (value) =>
                                  setState(() => _normalizeBeforeMerge = value),
                              onStart: _startMerge,
                            ),
                          ],
                        ),
                      ),
                      BottomTaskBar(
                        logService: _logService,
                        activeSession: _activeSession,
                        isRunning: _isRunning,
                        statusSummary: _statusSummary,
                        onCancelTask: () {
                          _taskEngine.cancel();
                          _logService.warn('SYSTEM', '使用者已請求中止目前任務');
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 無框頂部列（固定高度 38px，macOS 保留左側 68px 給系統紅黃綠按鈕）。
  Widget _buildTitleBar() {
    return DragToMoveArea(
      child: Container(
        height: 38,
        decoration: const BoxDecoration(
          color: StudioColors.chromeBg,
          border: Border(
            bottom: BorderSide(color: StudioColors.border, width: 1),
          ),
        ),
        child: Row(
          children: [
            if (Platform.isMacOS) const SizedBox(width: 68),
            const SizedBox(width: 12),
            const Icon(LucideIcons.disc3, size: 14, color: StudioColors.accent),
            const SizedBox(width: 8),
            Text(
              '音律工坊',
              style: TextStyle(
                fontFamily: StudioTypography.defaultFontFamily,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: StudioColors.textPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'SonicCraft',
              style: TextStyle(
                fontFamily: StudioTypography.defaultFontFamily,
                fontSize: 11,
                color: StudioColors.textMuted,
              ),
            ),
            const Spacer(),
            if (!Platform.isMacOS) ...[
              _WindowControlButton(
                icon: LucideIcons.minus,
                onTap: () => WindowManager.instance.getCurrent()?.minimize(),
              ),
              _WindowControlButton(
                icon: LucideIcons.square,
                onTap: () {
                  final window = WindowManager.instance.getCurrent();
                  if (window == null) return;
                  if (window.isMaximized) {
                    window.unmaximize();
                  } else {
                    window.maximize();
                  }
                },
              ),
              _WindowControlButton(
                icon: LucideIcons.x,
                isClose: true,
                onTap: () => WindowManager.instance.getCurrent()?.close(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 左側導覽欄（固定寬度 210px）。
  Widget _buildSidebar() {
    return Container(
      width: 210,
      decoration: const BoxDecoration(
        color: StudioColors.chromeBg,
        border: Border(right: BorderSide(color: StudioColors.border, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 14),
          _buildSidebarGroupTitle('核心工具'),
          const SizedBox(height: 4),
          _buildNavItem(
            icon: LucideIcons.audioLines,
            label: '音量平均化',
            selected: _activeTool == ToolType.normalize,
            onTap: () => setState(() => _activeTool = ToolType.normalize),
          ),
          _buildNavItem(
            icon: LucideIcons.listMusic,
            label: 'MP3 合併',
            selected: _activeTool == ToolType.merge,
            onTap: () => setState(() => _activeTool = ToolType.merge),
          ),
          const SizedBox(height: 20),
          _buildSidebarGroupTitle('擴充工具'),
          const SizedBox(height: 4),
          _buildNavItem(
            icon: LucideIcons.clapperboard,
            label: '影片抽音訊',
            selected: false,
            disabled: true,
            badgeText: '預留',
          ),
          _buildNavItem(
            icon: LucideIcons.sparkles,
            label: '簡易降噪',
            selected: false,
            disabled: true,
            badgeText: '預留',
          ),
          const Spacer(),
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: StudioColors.surfaceBg,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: StudioColors.border, width: 1),
            ),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.cpu,
                  size: 13,
                  color: StudioColors.textMuted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '併發上限：${_taskEngine.maxConcurrent} 核心',
                    style: StudioTypography.tabular(
                      fontSize: 11.5,
                      color: StudioColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebarGroupTitle(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Text(
        title,
        style: TextStyle(
          fontFamily: StudioTypography.defaultFontFamily,
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: StudioColors.textMuted,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required IconData icon,
    required String label,
    required bool selected,
    bool disabled = false,
    String? badgeText,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: disabled ? null : onTap,
      child: MouseRegion(
        cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
        child: Container(
          height: 36,
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
          decoration: BoxDecoration(
            color: selected ? StudioColors.hoverBg : const Color(0x00000000),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Row(
            children: [
              // 選中項目左側 3px #3B82F6 細條
              Container(
                width: 3,
                height: 20,
                decoration: BoxDecoration(
                  color: selected
                      ? StudioColors.accent
                      : const Color(0x00000000),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Icon(
                icon,
                size: 15,
                color: disabled
                    ? StudioColors.textMuted
                    : (selected
                          ? StudioColors.accent
                          : StudioColors.textSecondary),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: StudioTypography.defaultFontFamily,
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                    color: disabled
                        ? StudioColors.textMuted
                        : (selected
                              ? StudioColors.textPrimary
                              : StudioColors.textSecondary),
                  ),
                ),
              ),
              if (badgeText != null)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: StudioColors.surfaceBg,
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(color: StudioColors.border, width: 1),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      fontFamily: StudioTypography.defaultFontFamily,
                      fontSize: 10,
                      color: StudioColors.textMuted,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WindowControlButton extends StatefulWidget {
  const _WindowControlButton({
    required this.icon,
    required this.onTap,
    this.isClose = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool isClose;

  @override
  State<_WindowControlButton> createState() => _WindowControlButtonState();
}

class _WindowControlButtonState extends State<_WindowControlButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = _hovered
        ? (widget.isClose ? StudioColors.danger : StudioColors.hoverBg)
        : const Color(0x00000000);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          width: 42,
          height: 38,
          color: bg,
          alignment: Alignment.center,
          child: Icon(
            widget.icon,
            size: 13,
            color: _hovered && widget.isClose
                ? StudioColors.textPrimary
                : StudioColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
