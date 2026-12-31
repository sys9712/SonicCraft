import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/theme.dart';
import '../../core/models/audio_file_item.dart';
import '../../core/models/task_session.dart';
import '../queue/tool_shell_widgets.dart';

/// Wave 2 工具：音質規格批次轉換（Bitrate / Sample Rate / 單雙聲道）。
class ConvertFormatView extends StatelessWidget {
  const ConvertFormatView({
    super.key,
    required this.items,
    required this.itemStatuses,
    required this.bitrateKbps,
    required this.sampleRateHz,
    required this.channels,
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
    required this.onBitrateChanged,
    required this.onSampleRateChanged,
    required this.onChannelsChanged,
    required this.onOverwriteChanged,
    required this.onPickOutputDir,
    required this.onPreserveChanged,
    required this.onStart,
  });

  final List<AudioFileItem> items;
  final Map<String, TaskStatus> itemStatuses;
  final int bitrateKbps;
  final int? sampleRateHz;
  final int? channels;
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
  final ValueChanged<int> onBitrateChanged;
  final ValueChanged<int?> onSampleRateChanged;
  final ValueChanged<int?> onChannelsChanged;
  final ValueChanged<bool> onOverwriteChanged;
  final VoidCallback onPickOutputDir;
  final ValueChanged<bool> onPreserveChanged;
  final VoidCallback onStart;

  static const List<int> _bitrates = <int>[96, 128, 160, 192, 256, 320];

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    final canRun =
        !isRunning &&
        items.isNotEmpty &&
        (overwriteOriginal || (outputDir != null && outputDir!.isNotEmpty));

    return AudioToolScaffold(
      icon: LucideIcons.slidersHorizontal,
      title: '音質規格批次轉換',
      emptyTitle: '拖曳 MP3 檔案或資料夾至此處轉換規格',
      emptySubtitle: '批次調整位元率、取樣率與單／雙聲道，自動保留 ID3 標籤與內嵌封面；預設另存保留結構',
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
      extraHeaderLabel: '目前規格',
      extraHeaderWidth: 120,
      extraRowDetail: (item) => item.formatSummary,
      bottomControls: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '位元率',
                  style: TextStyle(
                    fontFamily: StudioTypography.defaultFontFamily,
                    fontSize: 12,
                    color: palette.textSecondary,
                  ),
                ),
                SizedBox(
                  width: 104,
                  child: ShadSelect<int>(
                    enabled: !isRunning,
                    initialValue: bitrateKbps,
                    onChanged: (v) {
                      if (v != null) onBitrateChanged(v);
                    },
                    selectedOptionBuilder: (_, v) => Text(
                      '$v kbps',
                      style: StudioTypography.tabular(
                        fontSize: 12,
                        color: palette.textPrimary,
                      ),
                    ),
                    options: _bitrates
                        .map(
                          (b) => ShadOption<int>(
                            value: b,
                            child: Text(
                              '$b kbps',
                              style: StudioTypography.tabular(fontSize: 12),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
                Text(
                  '取樣率',
                  style: TextStyle(
                    fontFamily: StudioTypography.defaultFontFamily,
                    fontSize: 12,
                    color: palette.textSecondary,
                  ),
                ),
                SizedBox(
                  width: 112,
                  child: ShadSelect<int>(
                    enabled: !isRunning,
                    initialValue: sampleRateHz ?? 0,
                    onChanged: (v) =>
                        onSampleRateChanged(v == null || v == 0 ? null : v),
                    selectedOptionBuilder: (_, v) => Text(
                      v == 0 ? '保留原始' : '${(v / 1000).toStringAsFixed(1)} kHz',
                      style: StudioTypography.tabular(
                        fontSize: 12,
                        color: palette.textPrimary,
                      ),
                    ),
                    options: const [
                      ShadOption<int>(value: 0, child: Text('保留原始')),
                      ShadOption<int>(value: 22050, child: Text('22.1 kHz')),
                      ShadOption<int>(value: 44100, child: Text('44.1 kHz')),
                      ShadOption<int>(value: 48000, child: Text('48.0 kHz')),
                    ],
                  ),
                ),
                Text(
                  '聲道',
                  style: TextStyle(
                    fontFamily: StudioTypography.defaultFontFamily,
                    fontSize: 12,
                    color: palette.textSecondary,
                  ),
                ),
                SizedBox(
                  width: 108,
                  child: ShadSelect<int>(
                    enabled: !isRunning,
                    initialValue: channels ?? 0,
                    onChanged: (v) =>
                        onChannelsChanged(v == null || v == 0 ? null : v),
                    selectedOptionBuilder: (_, v) => Text(
                      switch (v) {
                        1 => '單聲道',
                        2 => '立體聲',
                        _ => '保留原始',
                      },
                      style: TextStyle(
                        fontFamily: StudioTypography.defaultFontFamily,
                        fontSize: 12,
                        color: palette.textPrimary,
                      ),
                    ),
                    options: const [
                      ShadOption<int>(value: 0, child: Text('保留原始')),
                      ShadOption<int>(value: 1, child: Text('單聲道 (1ch)')),
                      ShadOption<int>(value: 2, child: Text('立體聲 (2ch)')),
                    ],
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
            child: Text(isRunning ? '轉換中...' : '開始轉換'),
          ),
        ],
      ),
    );
  }
}
