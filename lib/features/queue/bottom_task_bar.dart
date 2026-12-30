import 'dart:async';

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
  });

  final LogService logService;
  final TaskSession? activeSession;
  final bool isRunning;
  final String statusSummary;
  final VoidCallback onCancelTask;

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
    final session = widget.activeSession;
    final progressPct = session != null && session.totalCount > 0
        ? (session.progress * 100).round()
        : null;

    final statusColor = widget.isRunning
        ? StudioColors.accent
        : (session?.failedCount ?? 0) > 0
        ? StudioColors.warning
        : StudioColors.success;

    final latestLog = _logs.isNotEmpty ? _logs.last.formatLine() : null;
    final displayStatus = widget.statusSummary.isNotEmpty
        ? widget.statusSummary
        : (latestLog ?? '就緒 — 拖入 MP3 檔案或資料夾開始處理');

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      height: _expanded ? _expandedHeight : _collapsedHeight,
      decoration: const BoxDecoration(
        color: StudioColors.chromeBg,
        border: Border(top: BorderSide(color: StudioColors.border, width: 1)),
      ),
      child: Column(
        children: [
          // 頂部狀態列（固定 36px，扣除 1px border 後 35px）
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
                        color: StudioColors.textSecondary,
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
                        backgroundColor: StudioColors.surfaceBg,
                        color: StudioColors.accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${session.completedCount}/${session.totalCount} ($progressPct%)',
                      style: StudioTypography.tabular(
                        fontSize: 11.5,
                        color: StudioColors.textPrimary,
                      ),
                    ),
                  ],
                  if (widget.isRunning) ...[
                    const SizedBox(width: 8),
                    ShadButton.ghost(
                      size: ShadButtonSize.sm,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      onPressed: widget.onCancelTask,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            LucideIcons.square,
                            size: 12,
                            color: StudioColors.danger,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '中止',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: StudioColors.danger,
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
                          color: StudioColors.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _expanded ? '收合 Log' : '展開 Log',
                          style: StudioTypography.tabular(
                            fontSize: 11.5,
                            color: StudioColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 展開後的即時 Log 檢視區
          if (_expanded)
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: StudioColors.workspaceBg,
                  border: Border(
                    top: BorderSide(color: StudioColors.border, width: 1),
                  ),
                ),
                child: Column(
                  children: [
                    // Log 工具小列
                    Container(
                      height: 26,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: const BoxDecoration(
                        color: StudioColors.surfaceBg,
                        border: Border(
                          bottom: BorderSide(
                            color: StudioColors.border,
                            width: 1,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            LucideIcons.terminal,
                            size: 12,
                            color: StudioColors.textMuted,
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
                                color: StudioColors.textMuted,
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
                                  color: StudioColors.textSecondary,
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
                                  color: StudioColors.textMuted,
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
                                  LogLevel.info => StudioColors.textSecondary,
                                  LogLevel.warning => StudioColors.warning,
                                  LogLevel.error => StudioColors.danger,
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
  }
}
