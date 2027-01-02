import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/theme.dart';
import '../../core/models/task_session.dart';
import '../../core/services/log_service.dart';

/// 底部可展開任務列與即時 Log 檢視器。
///
/// - 收合高度：`36px`，顯示最新狀態、進度百分比與「展開 Log」按鈕。
/// - 展開高度：`220px`，以等寬字體顯示即時 Log 並支援自動捲動。
class BottomTaskBar extends StatefulWidget {
  const BottomTaskBar({
    super.key,
    required this.logService,
    required this.activeSession,
    required this.isRunning,
    required this.statusSummary,
    required this.onCancelTask,
    this.playingFilePath,
    this.onStopPreview,
    this.lastOutputDir,
    this.onOpenOutputDir,
  });

  final LogService logService;
  final TaskSession? activeSession;
  final bool isRunning;
  final String statusSummary;
  final VoidCallback onCancelTask;
  final String? playingFilePath;
  final VoidCallback? onStopPreview;
  final String? lastOutputDir;
  final VoidCallback? onOpenOutputDir;

  @override
  State<BottomTaskBar> createState() => _BottomTaskBarState();
}

class _BottomTaskBarState extends State<BottomTaskBar> {
  static const double _collapsedHeight = 36;
  static const double _expandedHeight = 220;

  bool _expanded = false;
  late List<LogEntry> _logs;
  StreamSubscription<LogEntry>? _logSub;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _logs = List<LogEntry>.from(widget.logService.entries);
    _logSub = widget.logService.stream.listen((entry) {
      if (!mounted) return;
      setState(() {
        _logs.add(entry);
        if (_logs.length > 2000) {
          _logs.removeRange(0, _logs.length - 2000);
        }
      });
      if (_expanded) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scrollController.hasClients) {
            _scrollController.jumpTo(
              _scrollController.position.maxScrollExtent,
            );
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _logSub?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    final surfaceStyle = StudioThemeScope.styleOf(context);
    final session = widget.activeSession;
    final progressPct = session != null && session.totalCount > 0
        ? (session.progress * 100).round()
        : null;

    final statusColor = widget.isRunning
        ? palette.accent
        : (session?.status == SessionStatus.cancelled ||
              (session?.failedCount ?? 0) > 0)
        ? palette.warning
        : palette.success;

    final latestLog = _logs.isNotEmpty ? _logs.last.formatLine() : null;
    final displayStatus = widget.statusSummary.isNotEmpty
        ? widget.statusSummary
        : (latestLog ?? '就緒 — 拖入 MP3 檔案或資料夾開始處理');

    final bar = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      height: _expanded ? _expandedHeight : _collapsedHeight,
      decoration: surfaceStyle.chromeDecoration(palette, top: true),
      child: Column(
        children: [
          SizedBox(
            height: _collapsedHeight - 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      displayStatus,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: StudioTypography.tabular(
                        fontSize: 12,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                  if (session != null && session.totalCount > 0) ...[
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 110,
                      child: ShadProgress(
                        value: session.progress.clamp(0.0, 1.0),
                        minHeight: 5,
                        backgroundColor: palette.surfaceBg,
                        color: session.status == SessionStatus.cancelled
                            ? palette.warning
                            : palette.accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${session.completedCount}/${session.totalCount} ($progressPct%)',
                      style: StudioTypography.tabular(
                        fontSize: 11.5,
                        color: palette.textPrimary,
                      ),
                    ),
                  ],
                  if (widget.playingFilePath != null) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: palette.accentSoft,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: palette.accent.withValues(alpha: 0.35),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.volume2,
                            size: 11,
                            color: palette.accent,
                          ),
                          const SizedBox(width: 4),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 140),
                            child: Text(
                              p.basename(widget.playingFilePath!),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: StudioTypography.defaultFontFamily,
                                fontSize: 11,
                                color: palette.accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          GestureDetector(
                            onTap: widget.onStopPreview,
                            child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: Icon(
                                LucideIcons.square,
                                size: 9.5,
                                color: palette.accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (!widget.isRunning &&
                      widget.lastOutputDir != null &&
                      widget.lastOutputDir!.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    ShadButton.outline(
                      size: ShadButtonSize.sm,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      onPressed: widget.onOpenOutputDir,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.folderOpen,
                            size: 11.5,
                            color: palette.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          const Text('開啟輸出資料夾', style: TextStyle(fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                  if (widget.isRunning) ...[
                    const SizedBox(width: 8),
                    ShadButton.outline(
                      size: ShadButtonSize.sm,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      onPressed: widget.onCancelTask,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.square,
                            size: 11,
                            color: palette.danger,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '停止任務',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: palette.danger,
                              fontFamily: StudioTypography.defaultFontFamily,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
                  ShadButton.ghost(
                    size: ShadButtonSize.sm,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    onPressed: () {
                      setState(() => _expanded = !_expanded);
                      if (_expanded) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (_scrollController.hasClients) {
                            _scrollController.jumpTo(
                              _scrollController.position.maxScrollExtent,
                            );
                          }
                        });
                      }
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _expanded
                              ? LucideIcons.chevronDown
                              : LucideIcons.chevronUp,
                          size: 13,
                          color: palette.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _expanded ? '收合 Log' : '展開 Log',
                          style: StudioTypography.tabular(
                            fontSize: 11.5,
                            color: palette.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: palette.workspaceBg,
                  border: Border(
                    top: BorderSide(color: palette.border, width: 1),
                  ),
                ),
                child: Column(
                  children: [
                    Container(
                      height: 26,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: palette.surfaceBg,
                        border: Border(
                          bottom: BorderSide(color: palette.border, width: 1),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.terminal,
                            size: 12,
                            color: palette.textMuted,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              widget.logService.currentLogFilePath != null
                                  ? 'Log 檔：${p.basename(widget.logService.currentLogFilePath!)}'
                                  : '即時執行日誌',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: StudioTypography.mono(
                                fontSize: 11,
                                color: palette.textMuted,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () {
                              widget.logService.clearInMemory();
                              setState(() => _logs.clear());
                            },
                            child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: Text(
                                '清除畫面',
                                style: StudioTypography.tabular(
                                  fontSize: 11,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: _logs.isEmpty
                          ? Center(
                              child: Text(
                                '尚無執行日誌',
                                style: StudioTypography.mono(
                                  fontSize: 11.5,
                                  color: palette.textMuted,
                                ),
                              ),
                            )
                          : ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              itemCount: _logs.length,
                              itemBuilder: (context, index) {
                                final entry = _logs[index];
                                final color = switch (entry.level) {
                                  LogLevel.info => palette.textSecondary,
                                  LogLevel.warning => palette.warning,
                                  LogLevel.error => palette.danger,
                                };
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 1,
                                  ),
                                  child: Text(
                                    entry.formatLine(),
                                    style: StudioTypography.mono(color: color),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (surfaceStyle.blurSigma > 0) {
      return ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: surfaceStyle.blurSigma,
            sigmaY: surfaceStyle.blurSigma,
          ),
          child: bar,
        ),
      );
    }
    return bar;
  }
}
