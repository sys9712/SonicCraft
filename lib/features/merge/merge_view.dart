import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show ReorderableListView;
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/theme.dart';
import '../../core/models/audio_file_item.dart';
import '../../core/services/ffmpeg_service.dart';
import '../../core/utils/time_formatter.dart';
import '../queue/list_filter_toolbar.dart';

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
    required this.gapSeconds,
    required this.encodingStatusLabel,
    required this.isRunning,
    this.playingPath,
    this.onTogglePlay,
    required this.onFilesDropped,
    required this.onPickFiles,
    required this.onPickFolder,
    required this.onClearAll,
    required this.onRemoveItem,
    required this.onItemTap,
    this.selectedItemId,
    this.onSelectItem,
    required this.onReorder,
    required this.onSortModeChanged,
    required this.onNormalizeBeforeMergeChanged,
    required this.onGapSecondsChanged,
    required this.onOpenSettings,
    required this.onStart,
  });

  final List<AudioFileItem> items;
  final MergeSortMode sortMode;
  final bool normalizeBeforeMerge;
  final double gapSeconds;
  final String encodingStatusLabel;
  final bool isRunning;
  final String? playingPath;
  final ValueChanged<String>? onTogglePlay;

  final ValueChanged<List<String>> onFilesDropped;
  final VoidCallback onPickFiles;
  final VoidCallback onPickFolder;
  final VoidCallback onClearAll;
  final ValueChanged<String> onRemoveItem;
  final ValueChanged<AudioFileItem> onItemTap;
  final String? selectedItemId;
  final ValueChanged<String>? onSelectItem;
  final void Function(int oldIndex, int newIndex) onReorder;
  final ValueChanged<MergeSortMode> onSortModeChanged;
  final ValueChanged<bool> onNormalizeBeforeMergeChanged;
  final ValueChanged<double> onGapSecondsChanged;
  final VoidCallback onOpenSettings;
  final VoidCallback onStart;

  @override
  State<MergeView> createState() => _MergeViewState();
}

class _MergeViewState extends State<MergeView> {
  bool _isDragging = false;
  String _searchQuery = '';

  static const List<double> _gapPresets = <double>[0, 0.5, 1, 2, 3, 5];

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    final gapMs = (widget.gapSeconds * 1000).round();
    final totalDurationMs =
        widget.items.fold<int>(0, (sum, item) => sum + (item.durationMs ?? 0)) +
        (widget.items.length > 1 ? gapMs * (widget.items.length - 1) : 0);
    final offsets = <int>[];
    var runningOffsetMs = 0;
    for (var i = 0; i < widget.items.length; i++) {
      final item = widget.items[i];
      offsets.add(runningOffsetMs);
      runningOffsetMs += item.durationMs ?? 0;
      if (gapMs > 0 && i < widget.items.length - 1) {
        runningOffsetMs += gapMs;
      }
    }

    final isLossless =
        !widget.normalizeBeforeMerge &&
        gapMs == 0 &&
        FfmpegService.canUseLosslessConcat(widget.items);
    final canRun = !widget.isRunning && widget.items.length >= 2;

    return Column(
      children: [
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: palette.workspaceBg,
            border: Border(bottom: BorderSide(color: palette.border, width: 1)),
          ),
          child: Row(
            children: [
              Icon(LucideIcons.listMusic, size: 16, color: palette.accent),
              const SizedBox(width: 8),
              Text(
                'MP3 合併與時間軸',
                style: TextStyle(
                  fontFamily: StudioTypography.defaultFontFamily,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: palette.surfaceBg,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: palette.border, width: 1),
                ),
                child: Text(
                  '${widget.items.length} 首 · ${TimeFormatter.formatDurationMs(totalDurationMs)}',
                  style: StudioTypography.tabular(
                    fontSize: 11,
                    color: palette.textSecondary,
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
                      color: palette.textPrimary,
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
                child: const Text('清空清單'),
              ),
            ],
          ),
        ),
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
              if (paths.isNotEmpty) widget.onFilesDropped(paths);
            },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Container(
                decoration: BoxDecoration(
                  color: widget.items.isEmpty
                      ? palette.surfaceBg
                      : palette.workspaceBg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: _isDragging ? palette.accent : palette.border,
                    width: 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    widget.items.isEmpty
                        ? _buildEmptyDropZone(palette)
                        : _buildReorderableTable(palette, offsets),
                    if (_isDragging && widget.items.isNotEmpty)
                      Positioned.fill(
                        child: DragHintOverlay(visible: _isDragging),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: palette.chromeBg,
            border: Border(top: BorderSide(color: palette.border, width: 1)),
          ),
          child: Row(
            children: [
              ShadCheckbox(
                value: widget.normalizeBeforeMerge,
                enabled: !widget.isRunning,
                onChanged: widget.onNormalizeBeforeMergeChanged,
                label: Text(
                  '合併前平均音量',
                  maxLines: 1,
                  softWrap: false,
                  style: StudioTypography.tabular(
                    fontSize: 12,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '間隔空白',
                style: TextStyle(
                  fontFamily: StudioTypography.defaultFontFamily,
                  fontSize: 12,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 92,
                child: ShadSelect<double>(
                  enabled: !widget.isRunning,
                  initialValue: widget.gapSeconds,
                  onChanged: (value) {
                    if (value != null) widget.onGapSecondsChanged(value);
                  },
                  selectedOptionBuilder: (context, value) => Text(
                    value == 0
                        ? '無'
                        : '${value == value.roundToDouble() ? value.round() : value} 秒',
                    maxLines: 1,
                    softWrap: false,
                    style: StudioTypography.tabular(
                      fontSize: 12,
                      color: palette.textPrimary,
                    ),
                  ),
                  options: _gapPresets
                      .map(
                        (v) => ShadOption<double>(
                          value: v,
                          child: Text(
                            v == 0
                                ? '無間隔'
                                : '${v == v.roundToDouble() ? v.round() : v} 秒',
                            style: StudioTypography.tabular(fontSize: 12),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: GestureDetector(
                    onTap: widget.onOpenSettings,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: palette.surfaceBg,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: palette.border, width: 1),
                        ),
                        child: Text(
                          widget.encodingStatusLabel,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: StudioTypography.defaultFontFamily,
                            fontSize: 11.5,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              if (widget.items.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: palette.surfaceBg,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: palette.border, width: 1),
                  ),
                  child: Text(
                    isLossless ? '無損 (-c copy)' : '統一轉碼合併',
                    style: TextStyle(
                      fontFamily: StudioTypography.defaultFontFamily,
                      fontSize: 11.5,
                      color: isLossless
                          ? palette.success
                          : palette.textSecondary,
                    ),
                  ),
                ),
              const SizedBox(width: 10),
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

  Widget _buildEmptyDropZone(StudioPalette palette) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _isDragging ? palette.accentSoft : palette.hoverBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: _isDragging ? palette.accent : palette.border,
              ),
            ),
            child: Icon(
              LucideIcons.listPlus,
              size: 20,
              color: _isDragging ? palette.accent : palette.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _isDragging ? '放開滑鼠以加入合併清單' : '拖曳多個 MP3 檔案或資料夾至此處合併',
            style: TextStyle(
              fontFamily: StudioTypography.defaultFontFamily,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '支援自然排序與手動拖曳順序；點擊任一列可查看完整 MP3 資訊，合併同步輸出 HH:MM:SS 時間紀錄檔 (.txt)',
            style: TextStyle(
              fontFamily: StudioTypography.defaultFontFamily,
              fontSize: 12,
              color: palette.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReorderableTable(StudioPalette palette, List<int> offsets) {
    final isFiltering = _searchQuery.trim().isNotEmpty;
    final visibleEntries = <({int originalIndex, AudioFileItem item})>[];
    final q = _searchQuery.trim().toLowerCase();
    for (var i = 0; i < widget.items.length; i++) {
      final item = widget.items[i];
      if (!isFiltering ||
          item.fileName.toLowerCase().contains(q) ||
          item.tags.values.any((v) => v.toLowerCase().contains(q))) {
        visibleEntries.add((originalIndex: i, item: item));
      }
    }
    return Column(
      children: [
        ListFilterToolbar(
          query: _searchQuery,
          sortField: ListSortField.original,
          ascending: true,
          totalCount: widget.items.length,
          shownCount: visibleEntries.length,
          showSortControls: false,
          onQueryChanged: (value) => setState(() => _searchQuery = value),
          onSortFieldChanged: (_) {},
          onToggleAscending: () {},
        ),
        Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: palette.surfaceBg,
            border: Border(bottom: BorderSide(color: palette.border, width: 1)),
          ),
          child: Row(
            children: [
              const SizedBox(width: 24),
              SizedBox(width: 36, child: _headerText('#', palette)),
              SizedBox(width: 84, child: _headerText('起始時間', palette)),
              Expanded(
                flex: 5,
                child: _headerText('檔案名稱（雙擊或點 ⓘ 查看資訊）', palette),
              ),
              SizedBox(
                width: 88,
                child: _headerText('時長', palette, alignRight: true),
              ),
              SizedBox(
                width: 112,
                child: _headerText('規格', palette, alignRight: true),
              ),
              const SizedBox(width: 86),
            ],
          ),
        ),
        Expanded(
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            itemCount: visibleEntries.length,
            onReorderItem: (widget.isRunning || isFiltering)
                ? (_, _) {}
                : widget.onReorder,
            proxyDecorator: (child, index, animation) {
              return Container(
                decoration: BoxDecoration(
                  color: palette.hoverBg,
                  border: Border.all(color: palette.accent, width: 1),
                ),
                child: child,
              );
            },
            itemBuilder: (context, index) {
              final entry = visibleEntries[index];
              final item = entry.item;
              final startOffset = offsets[entry.originalIndex];
              final selected = widget.selectedItemId == item.id;
              return GestureDetector(
                key: ValueKey<String>(item.id),
                onTap: () {
                  if (widget.onSelectItem != null) {
                    widget.onSelectItem!(item.id);
                  } else {
                    widget.onItemTap(item);
                  }
                },
                onDoubleTap: () => widget.onItemTap(item),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: selected
                          ? palette.accentSoft
                          : (index.isEven
                                ? palette.workspaceBg
                                : palette.chromeBg),
                      border: Border(
                        left: BorderSide(
                          color: selected
                              ? palette.accent
                              : const Color(0x00000000),
                          width: 2.5,
                        ),
                        bottom: BorderSide(color: palette.border, width: 1),
                      ),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 24,
                          child: ReorderableDragStartListener(
                            index: index,
                            enabled: !widget.isRunning && !isFiltering,
                            child: MouseRegion(
                              cursor: (widget.isRunning || isFiltering)
                                  ? SystemMouseCursors.basic
                                  : SystemMouseCursors.grab,
                              child: Icon(
                                LucideIcons.gripVertical,
                                size: 13,
                                color: isFiltering
                                    ? palette.borderStrong
                                    : palette.textMuted,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 36,
                          child: Text(
                            '${entry.originalIndex + 1}',
                            style: StudioTypography.tabular(
                              fontSize: 12,
                              color: palette.textMuted,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 84,
                          child: Text(
                            TimeFormatter.formatDurationMs(startOffset),
                            style: StudioTypography.tabular(
                              fontSize: 12,
                              color: palette.accent,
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
                              color: palette.textPrimary,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 88,
                          child: _buildDurationCell(palette, item),
                        ),
                        SizedBox(
                          width: 112,
                          child: Text(
                            item.formatSummary,
                            textAlign: TextAlign.right,
                            style: StudioTypography.tabular(
                              fontSize: 11.5,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        RowInfoButton(onTap: () => widget.onItemTap(item)),
                        if (widget.onTogglePlay != null)
                          PlayPreviewButton(
                            isPlaying: widget.playingPath == item.path,
                            onTap: () => widget.onTogglePlay!(item.path),
                          ),
                        SizedBox(
                          width: 30,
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
                                      ? palette.textMuted
                                      : palette.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _headerText(
    String label,
    StudioPalette palette, {
    bool alignRight = false,
  }) {
    return Text(
      label,
      textAlign: alignRight ? TextAlign.right : TextAlign.left,
      style: TextStyle(
        fontFamily: StudioTypography.defaultFontFamily,
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
        color: palette.textSecondary,
      ),
    );
  }

  Widget _buildDurationCell(StudioPalette palette, AudioFileItem item) {
    if (item.probeStatus == AudioProbeStatus.error) {
      return Text(
        '錯誤／無法讀取',
        textAlign: TextAlign.right,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: StudioTypography.tabular(fontSize: 11, color: palette.danger),
      );
    }
    if (item.probeStatus == AudioProbeStatus.scanning ||
        item.probeStatus == AudioProbeStatus.pending) {
      return Text(
        '掃描中...',
        textAlign: TextAlign.right,
        style: StudioTypography.tabular(
          fontSize: 11.5,
          color: palette.textMuted,
        ),
      );
    }
    return Text(
      TimeFormatter.formatDurationMs(item.durationMs),
      textAlign: TextAlign.right,
      style: StudioTypography.tabular(fontSize: 12, color: palette.textPrimary),
    );
  }
}
