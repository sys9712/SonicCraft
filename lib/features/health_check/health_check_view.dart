import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/theme.dart';
import '../../core/models/audio_file_item.dart';
import '../../core/models/task_session.dart';
import '../../core/services/audio_tools_service.dart';
import '../queue/tool_shell_widgets.dart';

/// Wave 2 工具：檔案健檢與壞檔掃描（專注無法解碼、0 位元組、時長異常、截斷，支援匯出 TXT/CSV）。
class HealthCheckView extends StatelessWidget {
  const HealthCheckView({
    super.key,
    required this.items,
    required this.itemStatuses,
    required this.resultsByPath,
    required this.isRunning,
    required this.playingPath,
    required this.onTogglePlay,
    required this.onFilesDropped,
    required this.onPickFiles,
    required this.onPickFolder,
    required this.onClearAll,
    required this.onRemoveItem,
    required this.onItemTap,
    this.selectedItemId,
    this.onSelectItem,
    required this.onExportTxt,
    required this.onExportCsv,
    required this.onStart,
  });

  final List<AudioFileItem> items;
  final Map<String, TaskStatus> itemStatuses;
  final Map<String, HealthCheckResult> resultsByPath;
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
  final VoidCallback onExportTxt;
  final VoidCallback onExportCsv;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    final issueCount = resultsByPath.values.where((r) => !r.isHealthy).length;
    final hasResults = resultsByPath.isNotEmpty;

    return AudioToolScaffold(
      icon: LucideIcons.heartPulse,
      title: '檔案健檢與壞檔掃描',
      badgeText: hasResults
          ? '${items.length} 個檔案 · 異常 $issueCount'
          : '${items.length} 個檔案',
      emptyTitle: '拖曳 MP3 檔案或資料夾至此處進行健檢',
      emptySubtitle: '快速檢測 0 位元組、無法讀取、時長異常、解碼錯誤與截斷檔案，並可匯出 TXT / CSV 報告',
      items: items,
      itemStatuses: itemStatuses,
      isRunning: isRunning,
      playingPath: playingPath,
      onTogglePlay: onTogglePlay,
      onFilesDropped: onFilesDropped,
      onPickFiles: onPickFiles,
      onPickFolder: onPickFolder,
      onClearAll: onClearAll,
      onRemoveItem: onRemoveItem,
      onItemTap: onItemTap,
      selectedItemId: selectedItemId,
      onSelectItem: onSelectItem,
      extraHeaderLabel: '檢測結果',
      extraHeaderWidth: 210,
      extraRowDetail: (item) => resultsByPath[item.path]?.summary ?? '尚未掃描',
      bottomControls: Row(
        children: [
          ShadButton.outline(
            size: ShadButtonSize.sm,
            enabled: !isRunning && hasResults,
            onPressed: onExportTxt,
            leading: const Icon(LucideIcons.fileText, size: 13),
            child: const Text('匯出 TXT'),
          ),
          const SizedBox(width: 8),
          ShadButton.outline(
            size: ShadButtonSize.sm,
            enabled: !isRunning && hasResults,
            onPressed: onExportCsv,
            leading: const Icon(LucideIcons.fileSpreadsheet, size: 13),
            child: const Text('匯出 CSV'),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              hasResults
                  ? (issueCount == 0
                        ? '全部正常（已掃描 ${resultsByPath.length} 檔）'
                        : '發現 $issueCount 個異常檔案，建議匯出報告檢視')
                  : '只檢查檔案健全度與解碼完整性（不做重複雜湊，保持極速）',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: StudioTypography.tabular(
                fontSize: 11.5,
                color: issueCount > 0 ? palette.warning : palette.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          ShadButton(
            size: ShadButtonSize.sm,
            enabled: !isRunning && items.isNotEmpty,
            onPressed: onStart,
            leading: const Icon(LucideIcons.scanSearch, size: 13),
            child: Text(isRunning ? '掃描中...' : '開始健檢'),
          ),
        ],
      ),
    );
  }
}
