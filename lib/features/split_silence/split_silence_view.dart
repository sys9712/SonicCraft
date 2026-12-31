import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/theme.dart';
import '../../core/models/audio_file_item.dart';
import '../../core/models/task_session.dart';
import '../queue/tool_shell_widgets.dart';

/// Wave 3 工具：自動偵測靜音分割（預設 -40 dB / 1.5 秒，固定另存至指定目錄）。
class SplitSilenceView extends StatelessWidget {
  const SplitSilenceView({
    super.key,
    required this.items,
    required this.itemStatuses,
    required this.splitCounts,
    required this.thresholdDb,
    required this.minSilenceSec,
    required this.outputDir,
    required this.preserveFolderStructure,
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
    required this.onThresholdChanged,
    required this.onMinSilenceChanged,
    required this.onPickOutputDir,
    required this.onPreserveChanged,
    required this.onStart,
  });

  final List<AudioFileItem> items;
  final Map<String, TaskStatus> itemStatuses;
  final Map<String, int> splitCounts;
  final double thresholdDb;
  final double minSilenceSec;
  final String? outputDir;
  final bool preserveFolderStructure;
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
  final ValueChanged<double> onThresholdChanged;
  final ValueChanged<double> onMinSilenceChanged;
  final VoidCallback onPickOutputDir;
  final ValueChanged<bool> onPreserveChanged;
  final VoidCallback onStart;

  static const List<double> _dbPresets = <double>[-50, -45, -40, -35, -30];
  static const List<double> _durPresets = <double>[
    0.8,
    1.0,
    1.5,
    2.0,
    3.0,
    5.0,
  ];

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    final canRun =
        !isRunning &&
        items.isNotEmpty &&
        outputDir != null &&
        outputDir!.isNotEmpty;

    return AudioToolScaffold(
      icon: LucideIcons.split,
      title: '自動偵測靜音分割',
      emptyTitle: '拖曳有聲書或錄音 MP3 至此處自動分段',
      emptySubtitle: '依停頓自動切成 <檔名>_part01.mp3、part02.mp3...（固定輸出至指定目錄，保護原檔）',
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
      extraHeaderLabel: '分段結果',
      extraHeaderWidth: 110,
      extraRowDetail: (item) {
        final count = splitCounts[item.id];
        return count == null ? '--' : '輸出 $count 段';
      },
      bottomControls: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '靜音門檻',
                  style: TextStyle(
                    fontFamily: StudioTypography.defaultFontFamily,
                    fontSize: 12,
                    color: palette.textSecondary,
                  ),
                ),
                SizedBox(
                  width: 96,
                  child: ShadSelect<double>(
                    enabled: !isRunning,
                    initialValue: thresholdDb,
                    onChanged: (v) {
                      if (v != null) onThresholdChanged(v);
                    },
                    selectedOptionBuilder: (_, v) => Text(
                      '${v.round()} dB',
                      style: StudioTypography.tabular(
                        fontSize: 12,
                        color: palette.textPrimary,
                      ),
                    ),
                    options: _dbPresets
                        .map(
                          (d) => ShadOption<double>(
                            value: d,
                            child: Text(
                              '${d.round()} dB',
                              style: StudioTypography.tabular(fontSize: 12),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
                Text(
                  '最短停頓',
                  style: TextStyle(
                    fontFamily: StudioTypography.defaultFontFamily,
                    fontSize: 12,
                    color: palette.textSecondary,
                  ),
                ),
                SizedBox(
                  width: 88,
                  child: ShadSelect<double>(
                    enabled: !isRunning,
                    initialValue: minSilenceSec,
                    onChanged: (v) {
                      if (v != null) onMinSilenceChanged(v);
                    },
                    selectedOptionBuilder: (_, v) => Text(
                      '${v.toStringAsFixed(1)} 秒',
                      style: StudioTypography.tabular(
                        fontSize: 12,
                        color: palette.textPrimary,
                      ),
                    ),
                    options: _durPresets
                        .map(
                          (s) => ShadOption<double>(
                            value: s,
                            child: Text(
                              '${s.toStringAsFixed(1)} 秒',
                              style: StudioTypography.tabular(fontSize: 12),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
                ShadButton.outline(
                  size: ShadButtonSize.sm,
                  enabled: !isRunning,
                  onPressed: onPickOutputDir,
                  leading: const Icon(LucideIcons.folderOutput, size: 13),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 128),
                    child: Text(
                      outputDir != null && outputDir!.isNotEmpty
                          ? p.basename(outputDir!)
                          : '選擇輸出目錄',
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
                    style: TextStyle(
                      fontFamily: StudioTypography.defaultFontFamily,
                      fontSize: 11.5,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ShadButton(
            size: ShadButtonSize.sm,
            enabled: canRun,
            onPressed: onStart,
            leading: const Icon(LucideIcons.play, size: 13),
            child: Text(isRunning ? '分割中...' : '開始分割'),
          ),
        ],
      ),
    );
  }
}
