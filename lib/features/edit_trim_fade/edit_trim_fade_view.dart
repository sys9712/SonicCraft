import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/theme.dart';
import '../../core/models/audio_file_item.dart';
import '../../core/models/task_session.dart';
import '../queue/tool_shell_widgets.dart';

/// Wave 3 工具：無損剪輯、淡入／淡出與變速不變調（`atempo`）。
class EditTrimFadeView extends StatelessWidget {
  const EditTrimFadeView({
    super.key,
    required this.items,
    required this.itemStatuses,
    required this.startTimeController,
    required this.endTimeController,
    required this.fadeInSec,
    required this.fadeOutSec,
    required this.speed,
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
    required this.onFadeInChanged,
    required this.onFadeOutChanged,
    required this.onSpeedChanged,
    required this.onOverwriteChanged,
    required this.onPickOutputDir,
    required this.onPreserveChanged,
    required this.onStart,
  });

  final List<AudioFileItem> items;
  final Map<String, TaskStatus> itemStatuses;
  final TextEditingController startTimeController;
  final TextEditingController endTimeController;
  final double fadeInSec;
  final double fadeOutSec;
  final double speed;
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
  final ValueChanged<double> onFadeInChanged;
  final ValueChanged<double> onFadeOutChanged;
  final ValueChanged<double> onSpeedChanged;
  final ValueChanged<bool> onOverwriteChanged;
  final VoidCallback onPickOutputDir;
  final ValueChanged<bool> onPreserveChanged;
  final VoidCallback onStart;

  static const List<double> _fadePresets = <double>[0, 1, 2, 3, 5];
  static const List<double> _speedPresets = <double>[
    0.5,
    0.75,
    1.0,
    1.25,
    1.5,
    1.75,
    2.0,
  ];

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    final isLossless =
        fadeInSec == 0 && fadeOutSec == 0 && (speed - 1.0).abs() < 0.001;
    final canRun =
        !isRunning &&
        items.isNotEmpty &&
        (overwriteOriginal || (outputDir != null && outputDir!.isNotEmpty));

    return AudioToolScaffold(
      icon: LucideIcons.scissors,
      title: '剪輯／淡入淡出／變速',
      emptyTitle: '拖曳 MP3 檔案或資料夾至此處剪輯或調速',
      emptySubtitle: '不設淡入淡出且倍速為 1.0x 時自動採無損串流剪輯（-c copy）；支援 atempo 變速不變調',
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
      bottomControls: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 118,
                height: 30,
                child: ShadInput(
                  controller: startTimeController,
                  enabled: !isRunning,
                  placeholder: const Text('起點 00:00:00'),
                ),
              ),
              SizedBox(
                width: 118,
                height: 30,
                child: ShadInput(
                  controller: endTimeController,
                  enabled: !isRunning,
                  placeholder: const Text('終點（留空到結尾）'),
                ),
              ),
              Text(
                '淡入',
                style: TextStyle(
                  fontFamily: StudioTypography.defaultFontFamily,
                  fontSize: 12,
                  color: palette.textSecondary,
                ),
              ),
              SizedBox(
                width: 82,
                child: ShadSelect<double>(
                  enabled: !isRunning,
                  initialValue: fadeInSec,
                  onChanged: (v) {
                    if (v != null) onFadeInChanged(v);
                  },
                  selectedOptionBuilder: (_, v) => Text(
                    v == 0 ? '無' : '${v.round()} 秒',
                    style: StudioTypography.tabular(
                      fontSize: 12,
                      color: palette.textPrimary,
                    ),
                  ),
                  options: _fadePresets
                      .map(
                        (s) => ShadOption<double>(
                          value: s,
                          child: Text(
                            s == 0 ? '無淡入' : '${s.round()} 秒',
                            style: StudioTypography.tabular(fontSize: 12),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              Text(
                '淡出',
                style: TextStyle(
                  fontFamily: StudioTypography.defaultFontFamily,
                  fontSize: 12,
                  color: palette.textSecondary,
                ),
              ),
              SizedBox(
                width: 82,
                child: ShadSelect<double>(
                  enabled: !isRunning,
                  initialValue: fadeOutSec,
                  onChanged: (v) {
                    if (v != null) onFadeOutChanged(v);
                  },
                  selectedOptionBuilder: (_, v) => Text(
                    v == 0 ? '無' : '${v.round()} 秒',
                    style: StudioTypography.tabular(
                      fontSize: 12,
                      color: palette.textPrimary,
                    ),
                  ),
                  options: _fadePresets
                      .map(
                        (s) => ShadOption<double>(
                          value: s,
                          child: Text(
                            s == 0 ? '無淡出' : '${s.round()} 秒',
                            style: StudioTypography.tabular(fontSize: 12),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              Text(
                '倍速',
                style: TextStyle(
                  fontFamily: StudioTypography.defaultFontFamily,
                  fontSize: 12,
                  color: palette.textSecondary,
                ),
              ),
              SizedBox(
                width: 84,
                child: ShadSelect<double>(
                  enabled: !isRunning,
                  initialValue: speed,
                  onChanged: (v) {
                    if (v != null) onSpeedChanged(v);
                  },
                  selectedOptionBuilder: (_, v) => Text(
                    '${v}x',
                    style: StudioTypography.tabular(
                      fontSize: 12,
                      color: palette.textPrimary,
                    ),
                  ),
                  options: _speedPresets
                      .map(
                        (s) => ShadOption<double>(
                          value: s,
                          child: Text(
                            '${s}x',
                            style: StudioTypography.tabular(fontSize: 12),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: palette.surfaceBg,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: palette.border, width: 1),
                ),
                child: Text(
                  isLossless ? '無損剪輯 (-c copy)' : '轉碼套用濾鏡',
                  style: TextStyle(
                    fontFamily: StudioTypography.defaultFontFamily,
                    fontSize: 11,
                    color: isLossless ? palette.success : palette.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutputDestinationControls(
                  overwriteOriginal: overwriteOriginal,
                  outputDir: outputDir,
                  preserveFolderStructure: preserveFolderStructure,
                  isRunning: isRunning,
                  onOverwriteChanged: onOverwriteChanged,
                  onPickOutputDir: onPickOutputDir,
                  onPreserveChanged: onPreserveChanged,
                ),
              ),
              const SizedBox(width: 10),
              ShadButton(
                size: ShadButtonSize.sm,
                enabled: canRun,
                onPressed: onStart,
                leading: const Icon(LucideIcons.play, size: 13),
                child: Text(isRunning ? '處理中...' : '開始處理'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
