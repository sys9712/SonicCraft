import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/theme.dart';
import '../../core/models/audio_file_item.dart';
import '../../core/models/task_session.dart';
import '../../core/utils/time_formatter.dart';
import '../queue/list_filter_toolbar.dart';
import '../queue/mp3_info_dialog.dart';

/// 工具 1：音量平均化（Batch Loudness Normalizer）工作區。
class NormalizeView extends StatefulWidget {
  const NormalizeView({
    super.key,
    required this.items,
    required this.itemStatuses,
    required this.targetLufs,
    required this.overwriteOriginal,
    required this.outputDir,
    required this.preserveFolderStructure,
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
    required this.onTargetLufsChanged,
    required this.onOverwriteChanged,
    required this.onPreserveFolderStructureChanged,
    required this.onOpenSettings,
    required this.onPickOutputDir,
    required this.onStart,
  });

  final List<AudioFileItem> items;
  final Map<String, TaskStatus> itemStatuses;
  final double targetLufs;
  final bool overwriteOriginal;
  final String? outputDir;
  final bool preserveFolderStructure;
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
  final ValueChanged<double> onTargetLufsChanged;
  final ValueChanged<bool> onOverwriteChanged;
  final ValueChanged<bool> onPreserveFolderStructureChanged;
  final VoidCallback onOpenSettings;
  final VoidCallback onPickOutputDir;
  final VoidCallback onStart;

  @override
  State<NormalizeView> createState() => _NormalizeViewState();
}

class _NormalizeViewState extends State<NormalizeView> {
  bool _isDragging = false;
  String _searchQuery = '';
  ListSortField _sortField = ListSortField.original;
  bool _ascending = true;

  static const List<double> _lufsPresets = <double>[-14.0, -16.0, -18.0, -23.0];

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    final canRun =
        !widget.isRunning &&
        widget.items.isNotEmpty &&
        (widget.overwriteOriginal ||
            (widget.outputDir != null && widget.outputDir!.isNotEmpty));

    return Column(
      children: [
        // 頂部工具列（48px）
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: palette.workspaceBg,
            border: Border(bottom: BorderSide(color: palette.border, width: 1)),
          ),
          child: Row(
            children: [
              Icon(LucideIcons.audioLines, size: 16, color: palette.accent),
              const SizedBox(width: 8),
              Text(
                '音量平均化',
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
                  '${widget.items.length} 個檔案',
                  style: StudioTypography.tabular(
                    fontSize: 11,
                    color: palette.textSecondary,
                  ),
                ),
              ),
              const Spacer(),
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

        // 中央拖曳區與高密度檔案表格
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
                        : _buildFileTable(palette),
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

        // 底部參數控制條（56px）
        Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: palette.chromeBg,
            border: Border(top: BorderSide(color: palette.border, width: 1)),
          ),
          child: Row(
            children: [
              Text(
                '目標響度',
                style: TextStyle(
                  fontFamily: StudioTypography.defaultFontFamily,
                  fontSize: 12,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(width: 4),
              // 目標響度說明圖示按鈕
              Semantics(
                label: '目標響度說明',
                button: true,
                child: GestureDetector(
                  onTap: () => showLoudnessInfoDialog(context),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        LucideIcons.circleHelp,
                        size: 14,
                        color: palette.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              SizedBox(
                width: 118,
                child: ShadSelect<double>(
                  enabled: !widget.isRunning,
                  initialValue: widget.targetLufs,
                  onChanged: (value) {
                    if (value != null) widget.onTargetLufsChanged(value);
                  },
                  selectedOptionBuilder: (context, value) => Text(
                    '${value.toStringAsFixed(1)} LUFS',
                    style: StudioTypography.tabular(
                      fontSize: 12,
                      color: palette.textPrimary,
                    ),
                  ),
                  options: _lufsPresets
                      .map(
                        (v) => ShadOption<double>(
                          value: v,
                          child: Text(
                            '${v.toStringAsFixed(1)} LUFS',
                            style: StudioTypography.tabular(fontSize: 12),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '輸出',
                style: TextStyle(
                  fontFamily: StudioTypography.defaultFontFamily,
                  fontSize: 12,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 212,
                child: ShadSelect<bool>(
                  enabled: !widget.isRunning,
                  initialValue: widget.overwriteOriginal,
                  onChanged: (value) {
                    if (value != null) widget.onOverwriteChanged(value);
                  },
                  selectedOptionBuilder: (context, value) => Text(
                    value ? '覆蓋原檔（安全暫存）' : '另存至指定目錄',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: StudioTypography.defaultFontFamily,
                      fontSize: 12,
                      color: palette.textPrimary,
                    ),
                  ),
                  options: const [
                    ShadOption<bool>(
                      value: true,
                      child: Text('覆蓋原檔（安全暫存）', maxLines: 1, softWrap: false),
                    ),
                    ShadOption<bool>(
                      value: false,
                      child: Text('另存至指定目錄', maxLines: 1, softWrap: false),
                    ),
                  ],
                ),
              ),
              if (!widget.overwriteOriginal) ...[
                const SizedBox(width: 6),
                ShadButton.outline(
                  size: ShadButtonSize.sm,
                  enabled: !widget.isRunning,
                  onPressed: widget.onPickOutputDir,
                  leading: const Icon(LucideIcons.folderOutput, size: 13),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 112),
                    child: Text(
                      widget.outputDir != null && widget.outputDir!.isNotEmpty
                          ? p.basename(widget.outputDir!)
                          : '選擇目錄',
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ShadCheckbox(
                  value: widget.preserveFolderStructure,
                  enabled: !widget.isRunning,
                  onChanged: widget.onPreserveFolderStructureChanged,
                  label: Text(
                    '保留資料夾結構',
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontFamily: StudioTypography.defaultFontFamily,
                      fontSize: 11.5,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 10),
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
              LucideIcons.upload,
              size: 20,
              color: _isDragging ? palette.accent : palette.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _isDragging ? '放開滑鼠以載入 MP3 檔案' : '拖曳 MP3 檔案或整個資料夾至此處',
            style: TextStyle(
              fontFamily: StudioTypography.defaultFontFamily,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '採用 EBU R128 響度標準化，自動保留 ID3 標籤與內嵌封面；點擊任一列可查看完整 MP3 資訊',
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

  Widget _buildFileTable(StudioPalette palette) {
    final visibleItems = filterAndSortItems(
      items: widget.items,
      query: _searchQuery,
      sortField: _sortField,
      ascending: _ascending,
      statuses: widget.itemStatuses,
    );
    return Column(
      children: [
        ListFilterToolbar(
          query: _searchQuery,
          sortField: _sortField,
          ascending: _ascending,
          totalCount: widget.items.length,
          shownCount: visibleItems.length,
          onQueryChanged: (q) => setState(() => _searchQuery = q),
          onSortFieldChanged: (f) => setState(() => _sortField = f),
          onToggleAscending: () => setState(() => _ascending = !_ascending),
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
              SizedBox(width: 40, child: _headerText('#', palette)),
              Expanded(
                flex: 5,
                child: _headerText('檔案名稱（雙擊或點 ⓘ 查看資訊）', palette),
              ),
              SizedBox(
                width: 84,
                child: _headerText('大小', palette, alignRight: true),
              ),
              SizedBox(
                width: 92,
                child: _headerText('時長', palette, alignRight: true),
              ),
              SizedBox(
                width: 112,
                child: _headerText('規格', palette, alignRight: true),
              ),
              SizedBox(
                width: 86,
                child: _headerText('狀態', palette, alignRight: true),
              ),
              const SizedBox(width: 86),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: visibleItems.length,
            itemExtent: 38,
            itemBuilder: (context, index) {
              final item = visibleItems[index];
              final taskStatus = widget.itemStatuses[item.id];
              final selected = widget.selectedItemId == item.id;
              return GestureDetector(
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
                          width: 40,
                          child: Text(
                            '${index + 1}',
                            style: StudioTypography.tabular(
                              fontSize: 12,
                              color: palette.textMuted,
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
                          width: 84,
                          child: Text(
                            TimeFormatter.formatFileSize(item.sizeBytes),
                            textAlign: TextAlign.right,
                            style: StudioTypography.tabular(
                              fontSize: 12,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 92,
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
                        SizedBox(
                          width: 86,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: _buildStatusLabel(palette, item, taskStatus),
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

  Widget _buildStatusLabel(
    StudioPalette palette,
    AudioFileItem item,
    TaskStatus? status,
  ) {
    if (item.probeStatus == AudioProbeStatus.error) {
      return Text(
        '無法讀取',
        style: StudioTypography.tabular(fontSize: 11.5, color: palette.danger),
      );
    }
    return switch (status) {
      TaskStatus.processing => Text(
        '處理中',
        style: StudioTypography.tabular(fontSize: 11.5, color: palette.accent),
      ),
      TaskStatus.completed => Text(
        '已完成',
        style: StudioTypography.tabular(fontSize: 11.5, color: palette.success),
      ),
      TaskStatus.failed => Text(
        '失敗',
        style: StudioTypography.tabular(fontSize: 11.5, color: palette.danger),
      ),
      TaskStatus.cancelled => Text(
        '已取消',
        style: StudioTypography.tabular(fontSize: 11.5, color: palette.warning),
      ),
      _ => Text(
        '待命',
        style: StudioTypography.tabular(
          fontSize: 11.5,
          color: palette.textMuted,
        ),
      ),
    };
  }
}
