import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/theme.dart';
import '../../core/models/audio_file_item.dart';
import '../../core/models/task_session.dart';
import '../../core/utils/text_encoding_fixer.dart';
import '../queue/list_filter_toolbar.dart';

/// 單一檔案的編碼與繁簡偵測分析摘要（含所屬資料夾名稱）。
class ItemTextFixPreview {
  const ItemTextFixPreview({
    required this.item,
    required this.fileNameResult,
    required this.changedTags,
    required this.folderChanges,
    required this.detectedIssues,
  });

  final AudioFileItem item;
  final TextFixResult fileNameResult;
  final Map<String, TextFixResult> changedTags;
  final Map<String, TextFixResult> folderChanges;
  final List<String> detectedIssues;

  bool get needsFix =>
      fileNameResult.changed ||
      changedTags.isNotEmpty ||
      folderChanges.isNotEmpty;

  static ItemTextFixPreview analyze(
    AudioFileItem item, {
    required bool convertS2T,
    bool fixFolderNames = false,
  }) {
    final fileNameResult = TextEncodingFixer.analyzeText(
      item.fileName,
      convertS2T: convertS2T,
    );
    final issues = <String>{};
    if (fileNameResult.encodingRepaired) {
      issues.add('檔名:${fileNameResult.detectedEncoding}');
    }
    if (fileNameResult.hasSimplified) {
      issues.add('檔名:簡體');
    }

    final changedTags = <String, TextFixResult>{};
    for (final entry in item.tags.entries) {
      final res = TextEncodingFixer.analyzeText(
        entry.value,
        convertS2T: convertS2T,
      );
      if (res.encodingRepaired) issues.add('標籤:${res.detectedEncoding}');
      if (res.hasSimplified) issues.add('標籤:簡體');
      if (res.changed) {
        changedTags[entry.key] = res;
      }
    }

    final folderChanges = <String, TextFixResult>{};
    final rootDir = item.sourceRootDir;
    if (fixFolderNames && rootDir != null && rootDir.trim().isNotEmpty) {
      final normalizedRoot = p.normalize(rootDir);
      var currentDir = p.normalize(p.dirname(item.path));
      while (currentDir == normalizedRoot ||
          p.isWithin(normalizedRoot, currentDir)) {
        final name = p.basename(currentDir);
        final res = TextEncodingFixer.analyzeText(name, convertS2T: convertS2T);
        if (res.encodingRepaired) issues.add('資料夾:${res.detectedEncoding}');
        if (res.hasSimplified) issues.add('資料夾:簡體');
        if (res.changed) {
          folderChanges[currentDir] = res;
        }
        if (currentDir == normalizedRoot) break;
        final parent = p.dirname(currentDir);
        if (parent == currentDir) break;
        currentDir = parent;
      }
    }

    return ItemTextFixPreview(
      item: item,
      fileNameResult: fileNameResult,
      changedTags: changedTags,
      folderChanges: folderChanges,
      detectedIssues: issues.toList(),
    );
  }
}

/// 獨立工具 3：編碼與繁簡修正（自動掃描目錄，非 UTF-8 轉 UTF-8，可選簡體轉繁體與資料夾名稱修正）。
class TextFixView extends StatefulWidget {
  const TextFixView({
    super.key,
    required this.items,
    required this.itemStatuses,
    required this.convertS2T,
    required this.fixFolderNames,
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
    required this.onConvertS2TChanged,
    required this.onFixFolderNamesChanged,
    required this.onStart,
  });

  final List<AudioFileItem> items;
  final Map<String, TaskStatus> itemStatuses;
  final bool convertS2T;
  final bool fixFolderNames;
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
  final ValueChanged<bool> onConvertS2TChanged;
  final ValueChanged<bool> onFixFolderNamesChanged;
  final VoidCallback onStart;

  @override
  State<TextFixView> createState() => _TextFixViewState();
}

class _TextFixViewState extends State<TextFixView> {
  bool _isDragging = false;
  String _searchQuery = '';
  ListSortField _sortField = ListSortField.original;
  bool _ascending = true;

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    final previews = widget.items
        .map(
          (item) => ItemTextFixPreview.analyze(
            item,
            convertS2T: widget.convertS2T,
            fixFolderNames: widget.fixFolderNames,
          ),
        )
        .toList();
    final needFixCount = previews.where((p) => p.needsFix).length;
    final canRun = !widget.isRunning && needFixCount > 0;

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
              Icon(LucideIcons.languages, size: 16, color: palette.accent),
              const SizedBox(width: 8),
              Text(
                '編碼與繁簡修正',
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
                  '${widget.items.length} 個檔案 · 需修正 $needFixCount',
                  style: StudioTypography.tabular(
                    fontSize: 11,
                    color: needFixCount > 0
                        ? palette.warning
                        : palette.textSecondary,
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
                leading: const Icon(LucideIcons.folderSearch, size: 13),
                child: const Text('掃描資料夾'),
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

        // 中央拖曳區與預覽表格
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
                        ? _buildEmptyState(palette)
                        : _buildTable(palette, previews),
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

        // 底部控制條（56px）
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
                value: widget.convertS2T,
                enabled: !widget.isRunning,
                onChanged: widget.onConvertS2TChanged,
                label: Text(
                  '簡體自動轉繁體',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontFamily: StudioTypography.defaultFontFamily,
                    fontSize: 12,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              ShadCheckbox(
                value: widget.fixFolderNames,
                enabled: !widget.isRunning,
                onChanged: widget.onFixFolderNamesChanged,
                label: Text(
                  '同時修正資料夾名稱（中／日亂碼與簡轉繁）',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontFamily: StudioTypography.defaultFontFamily,
                    fontSize: 12,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              const Spacer(),
              ShadButton(
                size: ShadButtonSize.sm,
                enabled: canRun,
                onPressed: widget.onStart,
                leading: const Icon(LucideIcons.wandSparkles, size: 13),
                child: Text(
                  widget.isRunning ? '修正中...' : '開始修正 ($needFixCount)',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(StudioPalette palette) {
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
              LucideIcons.languages,
              size: 20,
              color: _isDragging ? palette.accent : palette.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _isDragging ? '放開滑鼠以掃描 MP3 檔案' : '拖曳 MP3 或整個資料夾，自動偵測亂碼與簡體中文',
            style: TextStyle(
              fontFamily: StudioTypography.defaultFontFamily,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '支援中文 Big5 / GBK / GB18030 與日文 Shift_JIS / EUC-JP（含雙重亂碼）自動轉 UTF-8，並可選簡體轉繁體（自動略過日文）；標籤重寫全程經 .tmp.mp3 安全替換',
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

  Widget _buildTable(StudioPalette palette, List<ItemTextFixPreview> previews) {
    final visibleItems = filterAndSortItems(
      items: previews.map((e) => e.item).toList(),
      query: _searchQuery,
      sortField: _sortField,
      ascending: _ascending,
      statuses: widget.itemStatuses,
    );
    final previewMap = <String, ItemTextFixPreview>{
      for (final p in previews) p.item.id: p,
    };
    final visiblePreviews = visibleItems
        .map((item) => previewMap[item.id]!)
        .toList();

    return Column(
      children: [
        ListFilterToolbar(
          query: _searchQuery,
          sortField: _sortField,
          ascending: _ascending,
          totalCount: previews.length,
          shownCount: visiblePreviews.length,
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
              SizedBox(width: 38, child: _headerText('#', palette)),
              Expanded(flex: 4, child: _headerText('檔名（雙擊或點 ⓘ 查看資訊）', palette)),
              SizedBox(width: 150, child: _headerText('偵測項目', palette)),
              Expanded(flex: 4, child: _headerText('修正預覽', palette)),
              SizedBox(
                width: 78,
                child: _headerText('狀態', palette, alignRight: true),
              ),
              const SizedBox(width: 84),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: visiblePreviews.length,
            itemExtent: 40,
            itemBuilder: (context, index) {
              final preview = visiblePreviews[index];
              final item = preview.item;
              final taskStatus = widget.itemStatuses[item.id];
              final selected = widget.selectedItemId == item.id;
              final previewSummary = !preview.needsFix
                  ? (preview.detectedIssues.isEmpty
                        ? '正常（UTF-8）'
                        : '偵測到簡體（未啟用自動轉換）')
                  : <String>[
                      if (preview.fileNameResult.changed)
                        '檔名 → ${preview.fileNameResult.fixed}',
                      if (preview.changedTags.isNotEmpty)
                        '${preview.changedTags.length} 個標籤將更新',
                      if (preview.folderChanges.isNotEmpty)
                        '${preview.folderChanges.length} 層資料夾將修正',
                    ].join(' · ');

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
                          width: 38,
                          child: Text(
                            '${index + 1}',
                            style: StudioTypography.tabular(
                              fontSize: 12,
                              color: palette.textMuted,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 4,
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
                          width: 150,
                          child: Text(
                            preview.detectedIssues.isEmpty
                                ? '--'
                                : preview.detectedIssues.join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: StudioTypography.defaultFontFamily,
                              fontSize: 11.5,
                              color: preview.detectedIssues.isEmpty
                                  ? palette.textMuted
                                  : palette.warning,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 4,
                          child: Text(
                            previewSummary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: StudioTypography.defaultFontFamily,
                              fontSize: 11.5,
                              color: preview.needsFix
                                  ? palette.accent
                                  : palette.textSecondary,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 78,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: _buildStatus(palette, taskStatus, preview),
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

  Widget _buildStatus(
    StudioPalette palette,
    TaskStatus? status,
    ItemTextFixPreview preview,
  ) {
    if (preview.item.probeStatus == AudioProbeStatus.scanning ||
        preview.item.probeStatus == AudioProbeStatus.pending) {
      return Text(
        '掃描中',
        style: StudioTypography.tabular(
          fontSize: 11.5,
          color: palette.textMuted,
        ),
      );
    }
    return switch (status) {
      TaskStatus.processing => Text(
        '修正中',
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
      _ => Text(
        preview.needsFix ? '待修正' : '略過',
        style: StudioTypography.tabular(
          fontSize: 11.5,
          color: preview.needsFix ? palette.warning : palette.textMuted,
        ),
      ),
    };
  }
}
