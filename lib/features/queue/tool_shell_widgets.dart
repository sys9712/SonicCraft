import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/theme.dart';
import '../../core/models/audio_file_item.dart';
import '../../core/models/task_session.dart';
import '../../core/utils/time_formatter.dart';
import 'list_filter_toolbar.dart';

/// Wave 2 / Wave 3 工具共用工作區骨架（統一 48px 頂列、拖曳區、搜尋排序列、試聽按鈕與底部參數列）。
class AudioToolScaffold extends StatefulWidget {
  const AudioToolScaffold({
    super.key,
    required this.icon,
    required this.title,
    required this.emptyTitle,
    required this.emptySubtitle,
    required this.items,
    required this.itemStatuses,
    required this.isRunning,
    required this.playingPath,
    required this.onTogglePlay,
    required this.onFilesDropped,
    required this.onPickFiles,
    required this.onPickFolder,
    required this.onClearAll,
    required this.onRemoveItem,
    required this.onItemTap,
    required this.bottomControls,
    this.selectedItemId,
    this.onSelectItem,
    this.badgeText,
    this.extraRowDetail,
    this.extraHeaderLabel,
    this.extraHeaderWidth = 150,
    this.toolbarActions,
  });

  final IconData icon;
  final String title;
  final String emptyTitle;
  final String emptySubtitle;
  final String? badgeText;
  final List<AudioFileItem> items;
  final Map<String, TaskStatus> itemStatuses;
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
  final Widget bottomControls;
  final String Function(AudioFileItem item)? extraRowDetail;
  final String? extraHeaderLabel;
  final double extraHeaderWidth;
  final List<Widget>? toolbarActions;

  @override
  State<AudioToolScaffold> createState() => _AudioToolScaffoldState();
}

class _AudioToolScaffoldState extends State<AudioToolScaffold> {
  bool _isDragging = false;
  String _searchQuery = '';
  ListSortField _sortField = ListSortField.original;
  bool _ascending = true;

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    final visibleItems = filterAndSortItems(
      items: widget.items,
      query: _searchQuery,
      sortField: _sortField,
      ascending: _ascending,
      statuses: widget.itemStatuses,
    );

    return Column(
      children: [
        // 48px 工具列
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: palette.workspaceBg,
            border: Border(bottom: BorderSide(color: palette.border, width: 1)),
          ),
          child: Row(
            children: [
              Icon(widget.icon, size: 16, color: palette.accent),
              const SizedBox(width: 8),
              Text(
                widget.title,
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
                  widget.badgeText ?? '${widget.items.length} 個檔案',
                  style: StudioTypography.tabular(
                    fontSize: 11,
                    color: palette.textSecondary,
                  ),
                ),
              ),
              const Spacer(),
              if (widget.toolbarActions != null) ...widget.toolbarActions!,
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
        // 拖曳區與表格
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
                        ? _buildEmpty(palette)
                        : _buildTable(palette, visibleItems),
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
        // 底部控制條（依內容自適應單排或多排，固定細邊框）
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: palette.chromeBg,
            border: Border(top: BorderSide(color: palette.border, width: 1)),
          ),
          child: widget.bottomControls,
        ),
      ],
    );
  }

  Widget _buildEmpty(StudioPalette palette) {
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
              widget.icon,
              size: 20,
              color: _isDragging ? palette.accent : palette.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _isDragging ? '放開滑鼠以載入檔案' : widget.emptyTitle,
            style: TextStyle(
              fontFamily: StudioTypography.defaultFontFamily,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            widget.emptySubtitle,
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

  Widget _buildTable(StudioPalette palette, List<AudioFileItem> visibleItems) {
    final hasExtra = widget.extraRowDetail != null;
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
              SizedBox(width: 40, child: _header('#', palette)),
              Expanded(flex: 5, child: _header('檔案名稱（雙擊或點 ⓘ 查看資訊）', palette)),
              if (hasExtra)
                SizedBox(
                  width: widget.extraHeaderWidth,
                  child: _header(widget.extraHeaderLabel ?? '摘要', palette),
                ),
              SizedBox(width: 84, child: _header('時長', palette, right: true)),
              SizedBox(width: 84, child: _header('大小', palette, right: true)),
              SizedBox(width: 76, child: _header('狀態', palette, right: true)),
              const SizedBox(width: 84),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: visibleItems.length,
            itemExtent: 38,
            itemBuilder: (context, index) {
              final item = visibleItems[index];
              final status = widget.itemStatuses[item.id];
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
                        if (hasExtra)
                          SizedBox(
                            width: widget.extraHeaderWidth,
                            child: Text(
                              widget.extraRowDetail!(item),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: StudioTypography.defaultFontFamily,
                                fontSize: 11.5,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                        SizedBox(
                          width: 84,
                          child: Text(
                            item.durationMs != null
                                ? TimeFormatter.formatDurationMs(
                                    item.durationMs!,
                                  )
                                : '--:--:--',
                            textAlign: TextAlign.right,
                            style: StudioTypography.tabular(
                              fontSize: 12,
                              color: palette.textSecondary,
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
                          width: 76,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: _statusLabel(palette, status),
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

  Widget _header(String text, StudioPalette palette, {bool right = false}) =>
      Text(
        text,
        textAlign: right ? TextAlign.right : TextAlign.left,
        style: TextStyle(
          fontFamily: StudioTypography.defaultFontFamily,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          color: palette.textSecondary,
        ),
      );

  Widget _statusLabel(
    StudioPalette palette,
    TaskStatus? status,
  ) => switch (status) {
    TaskStatus.processing => Text(
      '處理中',
      style: StudioTypography.tabular(fontSize: 11.5, color: palette.accent),
    ),
    TaskStatus.completed => Text(
      '已完成',
      style: StudioTypography.tabular(fontSize: 11.5, color: palette.success),
    ),
    TaskStatus.failed => Text(
      '異常',
      style: StudioTypography.tabular(fontSize: 11.5, color: palette.danger),
    ),
    TaskStatus.cancelled => Text(
      '已取消',
      style: StudioTypography.tabular(fontSize: 11.5, color: palette.warning),
    ),
    _ => Text(
      '就緒',
      style: StudioTypography.tabular(fontSize: 11.5, color: palette.textMuted),
    ),
  };
}

/// 共用的輸出方式控制列（新工具一律預設 `另存至指定目錄`）。
class OutputDestinationControls extends StatelessWidget {
  const OutputDestinationControls({
    super.key,
    required this.overwriteOriginal,
    required this.outputDir,
    required this.preserveFolderStructure,
    required this.isRunning,
    required this.onOverwriteChanged,
    required this.onPickOutputDir,
    required this.onPreserveChanged,
  });

  final bool overwriteOriginal;
  final String? outputDir;
  final bool preserveFolderStructure;
  final bool isRunning;
  final ValueChanged<bool> onOverwriteChanged;
  final VoidCallback onPickOutputDir;
  final ValueChanged<bool> onPreserveChanged;

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '輸出',
          style: TextStyle(
            fontFamily: StudioTypography.defaultFontFamily,
            fontSize: 12,
            color: palette.textSecondary,
          ),
        ),
        SizedBox(
          width: 204,
          child: ShadSelect<bool>(
            enabled: !isRunning,
            initialValue: overwriteOriginal,
            onChanged: (v) {
              if (v != null) onOverwriteChanged(v);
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
                value: false,
                child: Text('另存至指定目錄', maxLines: 1, softWrap: false),
              ),
              ShadOption<bool>(
                value: true,
                child: Text('覆蓋原檔（安全暫存）', maxLines: 1, softWrap: false),
              ),
            ],
          ),
        ),
        if (!overwriteOriginal) ...[
          ShadButton.outline(
            size: ShadButtonSize.sm,
            enabled: !isRunning,
            onPressed: onPickOutputDir,
            leading: const Icon(LucideIcons.folderOutput, size: 13),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 112),
              child: Text(
                outputDir != null && outputDir!.isNotEmpty
                    ? p.basename(outputDir!)
                    : '選擇目錄',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          ShadCheckbox(
            value: preserveFolderStructure,
            enabled: !isRunning,
            onChanged: onPreserveChanged,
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
      ],
    );
  }
}
