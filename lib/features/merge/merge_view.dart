import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show ReorderableListView;
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/theme.dart';
import '../../core/models/audio_file_item.dart';
import '../../core/services/ffmpeg_service.dart';
import '../../core/utils/time_formatter.dart';

/// MP3 合併清單的排序方式。
enum MergeSortMode {
  naturalName('檔名（自然排序）'),
  modifiedTime('修改時間'),
  duration('音訊長度'),
  trackNumber('ID3 曲目編號');

  const MergeSortMode(this.label);
  final String label;
}

/// 工具 2：MP3 合併與時間軸（Audio Merger & Chapter Generator）工作區。
class MergeView extends StatefulWidget {
  const MergeView({
    super.key,
    required this.items,
    required this.sortMode,
    required this.normalizeBeforeMerge,
    required this.isRunning,
    required this.onFilesDropped,
    required this.onPickFiles,
    required this.onPickFolder,
    required this.onClearAll,
    required this.onRemoveItem,
    required this.onReorder,
    required this.onSortModeChanged,
    required this.onNormalizeBeforeMergeChanged,
    required this.onStart,
  });

  final List<AudioFileItem> items;
  final MergeSortMode sortMode;
  final bool normalizeBeforeMerge;
  final bool isRunning;

  final ValueChanged<List<String>> onFilesDropped;
  final VoidCallback onPickFiles;
  final VoidCallback onPickFolder;
  final VoidCallback onClearAll;
  final ValueChanged<String> onRemoveItem;
  final void Function(int oldIndex, int newIndex) onReorder;
  final ValueChanged<MergeSortMode> onSortModeChanged;
  final ValueChanged<bool> onNormalizeBeforeMergeChanged;
  final VoidCallback onStart;

  @override
  State<MergeView> createState() => _MergeViewState();
}

class _MergeViewState extends State<MergeView> {
  bool _isDragging = false;

  @override
  Widget build(BuildContext context) {
    final totalDurationMs = widget.items.fold<int>(
      0,
      (sum, item) => sum + (item.durationMs ?? 0),
    );
    final offsets = <int>[];
    var runningOffsetMs = 0;
    for (final item in widget.items) {
      offsets.add(runningOffsetMs);
      runningOffsetMs += item.durationMs ?? 0;
    }

    final isLossless =
        !widget.normalizeBeforeMerge &&
        FfmpegService.canUseLosslessConcat(widget.items);
    final canRun = !widget.isRunning && widget.items.length >= 2;

    return Column(
      children: [
        // 頂部工具列（48px）
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: const BoxDecoration(
            color: StudioColors.workspaceBg,
            border: Border(
              bottom: BorderSide(color: StudioColors.border, width: 1),
            ),
          ),
          child: Row(
            children: [
              const Icon(
                LucideIcons.listMusic,
                size: 16,
                color: StudioColors.accent,
              ),
              const SizedBox(width: 8),
              Text(
                'MP3 合併與時間軸',
                style: TextStyle(
                  fontFamily: StudioTypography.defaultFontFamily,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: StudioColors.textPrimary,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: StudioColors.surfaceBg,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: StudioColors.border, width: 1),
                ),
                child: Text(
                  '${widget.items.length} 首 · ${TimeFormatter.formatDurationMs(totalDurationMs)}',
                  style: StudioTypography.tabular(
                    fontSize: 11,
                    color: StudioColors.textSecondary,
                  ),
                ),
              ),
              const Spacer(),
              SizedBox(
                width: 152,
                child: ShadSelect<MergeSortMode>(
                  enabled: !widget.isRunning && widget.items.length > 1,
                  initialValue: widget.sortMode,
                  onChanged: (mode) {
                    if (mode != null) widget.onSortModeChanged(mode);
                  },
                  selectedOptionBuilder: (context, value) => Text(
                    value.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: StudioTypography.defaultFontFamily,
                      fontSize: 11.5,
                      color: StudioColors.textPrimary,
                    ),
                  ),
                  options: MergeSortMode.values
                      .map(
                        (mode) => ShadOption<MergeSortMode>(
                          value: mode,
                          child: Text(mode.label),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(width: 8),
              ShadButton.outline(
                size: ShadButtonSize.sm,
                enabled: !widget.isRunning,
                onPressed: widget.onPickFiles,
                leading: const Icon(LucideIcons.filePlus, size: 13),
                child: const Text('加入檔案'),
              ),
              const SizedBox(width: 8),
              ShadButton.outline(
                size: ShadButtonSize.sm,
                enabled: !widget.isRunning,
                onPressed: widget.onPickFolder,
                leading: const Icon(LucideIcons.folderPlus, size: 13),
                child: const Text('加入資料夾'),
              ),
              const SizedBox(width: 8),
              ShadButton.ghost(
                size: ShadButtonSize.sm,
                enabled: !widget.isRunning && widget.items.isNotEmpty,
                onPressed: widget.onClearAll,
                leading: const Icon(LucideIcons.trash2, size: 13),
                child: const Text('清空'),
              ),
            ],
          ),
        ),

        // 中央拖曳區與可手動拖曳排序的檔案表格
        Expanded(
          child: DropTarget(
            onEnter: (_) => setState(() => _isDragging = true),
            onLeave: () => setState(() => _isDragging = false),
            onDrop: (details) {
              setState(() => _isDragging = false);
              if (widget.isRunning) return;
              final paths = <String>[];
              for (final item in details.items) {
                switch (item) {
                  case DropFileItem(:final localPath):
                    if (localPath != null && localPath.isNotEmpty) {
                      paths.add(localPath);
                    }
                  case DropDirectoryItem(:final localPath):
                    if (localPath != null && localPath.isNotEmpty) {
                      paths.add(localPath);
                    }
                  default:
                    break;
                }
              }
              if (paths.isNotEmpty) {
                widget.onFilesDropped(paths);
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Container(
                decoration: BoxDecoration(
                  color: widget.items.isEmpty
                      ? StudioColors.surfaceBg
                      : StudioColors.workspaceBg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: _isDragging
                        ? StudioColors.accent
                        : StudioColors.border,
                    width: 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: widget.items.isEmpty
                    ? _buildEmptyDropZone()
                    : _buildReorderableTable(offsets),
              ),
            ),
          ),
        ),

        // 底部參數控制條（56px）
        Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: const BoxDecoration(
            color: StudioColors.chromeBg,
            border: Border(
              top: BorderSide(color: StudioColors.border, width: 1),
            ),
          ),
          child: Row(
            children: [
              ShadCheckbox(
                value: widget.normalizeBeforeMerge,
                enabled: !widget.isRunning,
                onChanged: widget.onNormalizeBeforeMergeChanged,
                label: Text(
                  '合併時順便平均各檔音量（-16.0 LUFS）',
                  style: StudioTypography.tabular(
                    fontSize: 12,
                    color: StudioColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              if (widget.items.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: StudioColors.surfaceBg,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: StudioColors.border, width: 1),
                  ),
                  child: Text(
                    isLossless ? '模式：無損極速合併 (-c copy)' : '模式：統一規格轉碼合併',
                    style: TextStyle(
                      fontFamily: StudioTypography.defaultFontFamily,
                      fontSize: 11.5,
                      color: isLossless
                          ? StudioColors.success
                          : StudioColors.textSecondary,
                    ),
                  ),
                ),
              const Spacer(),
              ShadButton(
                size: ShadButtonSize.sm,
                enabled: canRun,
                onPressed: widget.onStart,
                leading: const Icon(LucideIcons.play, size: 13),
                child: Text(widget.isRunning ? '執行中...' : '開始執行'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyDropZone() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _isDragging
                  ? StudioColors.accentSoft
                  : StudioColors.hoverBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: _isDragging ? StudioColors.accent : StudioColors.border,
              ),
            ),
            child: Icon(
              LucideIcons.listPlus,
              size: 20,
              color: _isDragging
                  ? StudioColors.accent
                  : StudioColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _isDragging ? '放開滑鼠以加入合併清單' : '拖曳多個 MP3 檔案或資料夾至此處合併',
            style: TextStyle(
              fontFamily: StudioTypography.defaultFontFamily,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: StudioColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '支援自然排序、手動拖曳調整順序，合併同時自動輸出精準毫秒計算的 HH:MM:SS 時間紀錄檔 (.txt)',
            style: TextStyle(
              fontFamily: StudioTypography.defaultFontFamily,
              fontSize: 12,
              color: StudioColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReorderableTable(List<int> offsets) {
    return Column(
      children: [
        // 表頭（固定 34px）
        Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: const BoxDecoration(
            color: StudioColors.surfaceBg,
            border: Border(
              bottom: BorderSide(color: StudioColors.border, width: 1),
            ),
          ),
          child: Row(
            children: [
              const SizedBox(width: 24),
              SizedBox(width: 36, child: _headerText('#')),
              SizedBox(width: 84, child: _headerText('起始時間')),
              Expanded(flex: 5, child: _headerText('檔案名稱')),
              SizedBox(width: 88, child: _headerText('時長', alignRight: true)),
              SizedBox(width: 112, child: _headerText('規格', alignRight: true)),
              const SizedBox(width: 34),
            ],
          ),
        ),

        // 可拖曳排序的列（列高 38px）
        Expanded(
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            itemCount: widget.items.length,
            onReorderItem: widget.isRunning ? (_, _) {} : widget.onReorder,
            proxyDecorator: (child, index, animation) {
              return Container(
                decoration: BoxDecoration(
                  color: StudioColors.hoverBg,
                  border: Border.all(color: StudioColors.accent, width: 1),
                ),
                child: child,
              );
            },
            itemBuilder: (context, index) {
              final item = widget.items[index];
              final startOffset = offsets[index];
              return Container(
                key: ValueKey<String>(item.id),
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: index.isEven
                      ? StudioColors.workspaceBg
                      : StudioColors.chromeBg,
                  border: const Border(
                    bottom: BorderSide(color: StudioColors.border, width: 1),
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      child: ReorderableDragStartListener(
                        index: index,
                        enabled: !widget.isRunning,
                        child: MouseRegion(
                          cursor: widget.isRunning
                              ? SystemMouseCursors.basic
                              : SystemMouseCursors.grab,
                          child: const Icon(
                            LucideIcons.gripVertical,
                            size: 13,
                            color: StudioColors.textMuted,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 36,
                      child: Text(
                        '${index + 1}',
                        style: StudioTypography.tabular(
                          fontSize: 12,
                          color: StudioColors.textMuted,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 84,
                      child: Text(
                        TimeFormatter.formatDurationMs(startOffset),
                        style: StudioTypography.tabular(
                          fontSize: 12,
                          color: StudioColors.accent,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 5,
                      child: Text(
                        item.fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: StudioTypography.defaultFontFamily,
                          fontSize: 12.5,
                          color: StudioColors.textPrimary,
                        ),
                      ),
                    ),
                    SizedBox(width: 88, child: _buildDurationCell(item)),
                    SizedBox(
                      width: 112,
                      child: Text(
                        item.formatSummary,
                        textAlign: TextAlign.right,
                        style: StudioTypography.tabular(
                          fontSize: 11.5,
                          color: StudioColors.textSecondary,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 34,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: GestureDetector(
                          onTap: widget.isRunning
                              ? null
                              : () => widget.onRemoveItem(item.id),
                          child: MouseRegion(
                            cursor: widget.isRunning
                                ? SystemMouseCursors.basic
                                : SystemMouseCursors.click,
                            child: Icon(
                              LucideIcons.x,
                              size: 13,
                              color: widget.isRunning
                                  ? StudioColors.textMuted
                                  : StudioColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _headerText(String label, {bool alignRight = false}) {
    return Text(
      label,
      textAlign: alignRight ? TextAlign.right : TextAlign.left,
      style: TextStyle(
        fontFamily: StudioTypography.defaultFontFamily,
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
        color: StudioColors.textSecondary,
      ),
    );
  }

  Widget _buildDurationCell(AudioFileItem item) {
    if (item.probeStatus == AudioProbeStatus.error) {
      return Text(
        '錯誤／無法讀取',
        textAlign: TextAlign.right,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: StudioTypography.tabular(
          fontSize: 11,
          color: StudioColors.danger,
        ),
      );
    }
    if (item.probeStatus == AudioProbeStatus.scanning ||
        item.probeStatus == AudioProbeStatus.pending) {
      return Text(
        '掃描中...',
        textAlign: TextAlign.right,
        style: StudioTypography.tabular(
          fontSize: 11.5,
          color: StudioColors.textMuted,
        ),
      );
    }
    return Text(
      TimeFormatter.formatDurationMs(item.durationMs),
      textAlign: TextAlign.right,
      style: StudioTypography.tabular(
        fontSize: 12,
        color: StudioColors.textPrimary,
      ),
    );
  }
}
