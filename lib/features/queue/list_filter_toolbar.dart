import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/theme.dart';
import '../../core/models/audio_file_item.dart';
import '../../core/models/task_session.dart';
import '../../core/utils/natural_sort.dart';

/// 清單顯示篩選／排序欄位。
enum ListSortField {
  original('原始順序'),
  name('檔名'),
  size('大小'),
  duration('時長'),
  status('狀態');

  const ListSortField(this.label);
  final String label;
}

/// 依搜尋關鍵字與排序條件過濾與排列清單（不改動原始清單）。
List<AudioFileItem> filterAndSortItems({
  required List<AudioFileItem> items,
  required String query,
  required ListSortField sortField,
  required bool ascending,
  Map<String, TaskStatus>? statuses,
}) {
  final q = query.trim().toLowerCase();
  final filtered = q.isEmpty
      ? List<AudioFileItem>.from(items)
      : items.where((item) {
          if (item.fileName.toLowerCase().contains(q)) return true;
          if (item.path.toLowerCase().contains(q)) return true;
          return item.tags.values.any((v) => v.toLowerCase().contains(q));
        }).toList();

  if (sortField == ListSortField.original) {
    return ascending ? filtered : filtered.reversed.toList();
  }

  int statusRank(TaskStatus? s) => switch (s) {
    TaskStatus.processing => 0,
    TaskStatus.failed => 1,
    TaskStatus.cancelled => 2,
    TaskStatus.pending => 3,
    TaskStatus.completed => 4,
    null => 5,
  };

  filtered.sort((a, b) {
    final cmp = switch (sortField) {
      ListSortField.original => 0,
      ListSortField.name => NaturalSort.compare(a.fileName, b.fileName),
      ListSortField.size => a.sizeBytes.compareTo(b.sizeBytes),
      ListSortField.duration => (a.durationMs ?? -1).compareTo(
        b.durationMs ?? -1,
      ),
      ListSortField.status => statusRank(
        statuses?[a.id],
      ).compareTo(statusRank(statuses?[b.id])),
    };
    return ascending ? cmp : -cmp;
  });

  return filtered;
}

/// 列表上方精簡的搜尋／篩選與排序列。
class ListFilterToolbar extends StatelessWidget {
  const ListFilterToolbar({
    super.key,
    required this.query,
    required this.sortField,
    required this.ascending,
    required this.totalCount,
    required this.shownCount,
    required this.onQueryChanged,
    required this.onSortFieldChanged,
    required this.onToggleAscending,
    this.showSortControls = true,
  });

  final String query;
  final ListSortField sortField;
  final bool ascending;
  final int totalCount;
  final int shownCount;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<ListSortField> onSortFieldChanged;
  final VoidCallback onToggleAscending;
  final bool showSortControls;

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    final surfaceStyle = StudioThemeScope.styleOf(context);
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: switch (surfaceStyle) {
          StudioSurfaceStyle.standard => palette.chromeBg,
          StudioSurfaceStyle.glass =>
            palette.isLight ? const Color(0x18FFFFFF) : const Color(0x14FFFFFF),
          StudioSurfaceStyle.neumorphism => const Color(0x00000000),
          StudioSurfaceStyle.clay =>
            palette.isLight ? const Color(0x28FFFFFF) : const Color(0x0CFFFFFF),
        },
        border: Border(bottom: BorderSide(color: palette.border, width: 1)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 240,
            height: 28,
            child: ShadInput(
              placeholder: const Text('搜尋檔名或標籤...'),
              leading: Icon(
                LucideIcons.search,
                size: 13,
                color: palette.textMuted,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              onChanged: onQueryChanged,
            ),
          ),
          if (query.trim().isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(
              '顯示 $shownCount / $totalCount',
              style: StudioTypography.tabular(
                fontSize: 11,
                color: palette.textSecondary,
              ),
            ),
          ],
          const Spacer(),
          if (showSortControls) ...[
            Text(
              '排序',
              style: TextStyle(
                fontFamily: StudioTypography.defaultFontFamily,
                fontSize: 11.5,
                color: palette.textMuted,
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: 112,
              child: ShadSelect<ListSortField>(
                initialValue: sortField,
                onChanged: (v) {
                  if (v != null) onSortFieldChanged(v);
                },
                selectedOptionBuilder: (context, value) => Text(
                  value.label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontFamily: StudioTypography.defaultFontFamily,
                    fontSize: 11.5,
                    color: palette.textPrimary,
                  ),
                ),
                options: ListSortField.values
                    .map(
                      (field) => ShadOption<ListSortField>(
                        value: field,
                        child: Text(field.label),
                      ),
                    )
                    .toList(),
              ),
            ),
            const SizedBox(width: 4),
            ShadButton.ghost(
              size: ShadButtonSize.sm,
              onPressed: onToggleAscending,
              child: Icon(
                ascending
                    ? LucideIcons.arrowUpNarrowWide
                    : LucideIcons.arrowDownWideNarrow,
                size: 13,
                color: palette.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 清單列內的 Play / Stop 試聽圖示按鈕（阻斷冒泡，避免觸發列資訊視窗）。
class PlayPreviewButton extends StatelessWidget {
  const PlayPreviewButton({
    super.key,
    required this.isPlaying,
    required this.onTap,
  });

  final bool isPlaying;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    return Semantics(
      label: isPlaying ? '停止試聽' : '播放試聽',
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isPlaying ? palette.accentSoft : const Color(0x00000000),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Icon(
              isPlaying ? LucideIcons.square : LucideIcons.play,
              size: isPlaying ? 10.5 : 12,
              color: isPlaying ? palette.accent : palette.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// 清單列內的媒體資訊按鈕（單擊選取列、雙擊或點此按鈕開啟完整資訊對話框）。
class RowInfoButton extends StatelessWidget {
  const RowInfoButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    return Semantics(
      label: '檢視完整資訊',
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: SizedBox(
            width: 24,
            height: 24,
            child: Icon(LucideIcons.info, size: 12.5, color: palette.textMuted),
          ),
        ),
      ),
    );
  }
}

/// 有檔案時拖曳進入工作區的浮動提示覆蓋條（`IgnorePointer` 不攔截 Drop 事件）。
class DragHintOverlay extends StatelessWidget {
  const DragHintOverlay({
    super.key,
    required this.visible,
    this.label = '放開滑鼠以加入檔案或資料夾',
  });

  final bool visible;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: visible ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
        child: Container(
          color: palette.accent.withValues(alpha: 0.08),
          alignment: Alignment.center,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
              color: palette.chromeBg.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: palette.accent, width: 1.5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.upload, size: 16, color: palette.accent),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: StudioTypography.defaultFontFamily,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
