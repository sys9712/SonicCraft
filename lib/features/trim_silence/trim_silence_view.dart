import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/theme.dart';
import '../../core/models/audio_file_item.dart';
import '../../core/models/task_session.dart';
import '../queue/tool_shell_widgets.dart';

/// Wave 3 工具：頭尾靜音自動裁切（預設 -40 dB / 0.5 秒）。
class TrimSilenceView extends StatelessWidget {
  const TrimSilenceView({
    super.key,
    required this.items,
    required this.itemStatuses,
    required this.thresholdDb,
    required this.minDurationSec,
    required this.overwriteOriginal,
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
    required this.onMinDurationChanged,
    required this.onOverwriteChanged,
    required this.onPickOutputDir,
    required this.onPreserveChanged,
    required this.onStart,
  });

  final List<AudioFileItem> items;
  final Map<String, TaskStatus> itemStatuses;
  final double thresholdDb;
  final double minDurationSec;
  final bool overwriteOriginal;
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
  final ValueChanged<double> onMinDurationChanged;
  final ValueChanged<bool> onOverwriteChanged;
  final VoidCallback onPickOutputDir;
  final ValueChanged<bool> onPreserveChanged;
  final VoidCallback onStart;

  static const List<double> _dbPresets = <double>[-50, -45, -40, -35, -30];
  static const List<double> _durPresets = <double>[0.2, 0.5, 1.0, 1.5, 2.0];

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    final canRun =
        !isRunning &&
        items.isNotEmpty &&
        (overwriteOriginal || (outputDir != null && outputDir!.isNotEmpty));

    return AudioToolScaffold(
      icon: LucideIcons.scissorsLineDashed,
      title: '頭尾靜音自動裁切',
      emptyTitle: '拖曳 MP3 檔案或資料夾至此處自動裁切頭尾靜音',
      emptySubtitle: '可調整靜音門檻（預設 -40 dB）與最短靜音秒數（預設 0.5s），適合錄音／播客／有聲書',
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
                  '最短靜音',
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
                    initialValue: minDurationSec,
                    onChanged: (v) {
                      if (v != null) onMinDurationChanged(v);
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
                OutputDestinationControls(
                  overwriteOriginal: overwriteOriginal,
                  outputDir: outputDir,
                  preserveFolderStructure: preserveFolderStructure,
                  isRunning: isRunning,
                  onOverwriteChanged: onOverwriteChanged,
                  onPickOutputDir: onPickOutputDir,
                  onPreserveChanged: onPreserveChanged,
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
            child: Text(isRunning ? '裁切中...' : '開始裁切'),
          ),
        ],
      ),
    );
  }
}
