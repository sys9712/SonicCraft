import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/theme.dart';
import '../../core/models/audio_file_item.dart';
import '../../core/models/task_session.dart';
import '../queue/tool_shell_widgets.dart';

/// Wave 2 工具：ID3 標籤批次編輯器（支援檔名解析曲名／曲目編號與批次套用封面）。
class Id3EditorView extends StatelessWidget {
  const Id3EditorView({
    super.key,
    required this.items,
    required this.itemStatuses,
    required this.artistController,
    required this.albumController,
    required this.yearController,
    required this.genreController,
    required this.autoNumberTracks,
    required this.parseFromFilename,
    required this.coverImagePath,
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
    required this.onAutoNumberChanged,
    required this.onParseFromFilenameChanged,
    required this.onPickCoverImage,
    required this.onClearCoverImage,
    required this.onOverwriteChanged,
    required this.onPickOutputDir,
    required this.onPreserveChanged,
    required this.onStart,
  });

  final List<AudioFileItem> items;
  final Map<String, TaskStatus> itemStatuses;
  final TextEditingController artistController;
  final TextEditingController albumController;
  final TextEditingController yearController;
  final TextEditingController genreController;
  final bool autoNumberTracks;
  final bool parseFromFilename;
  final String? coverImagePath;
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
  final ValueChanged<bool> onAutoNumberChanged;
  final ValueChanged<bool> onParseFromFilenameChanged;
  final VoidCallback onPickCoverImage;
  final VoidCallback onClearCoverImage;
  final ValueChanged<bool> onOverwriteChanged;
  final VoidCallback onPickOutputDir;
  final ValueChanged<bool> onPreserveChanged;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    final canRun =
        !isRunning &&
        items.isNotEmpty &&
        (overwriteOriginal || (outputDir != null && outputDir!.isNotEmpty));

    return AudioToolScaffold(
      icon: LucideIcons.tags,
      title: 'ID3 標籤批次編輯',
      emptyTitle: '拖曳 MP3 檔案或資料夾至此處編輯標籤',
      emptySubtitle: '可批次設定演出者／專輯／年份／類型、自動從檔名解析曲目與套用封面圖；預設另存保留結構',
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
      extraHeaderLabel: '目前演出者 / 專輯',
      extraHeaderWidth: 180,
      extraRowDetail: (item) {
        final artist = item.tags['artist'] ?? item.tags['ARTIST'] ?? '';
        final album = item.tags['album'] ?? item.tags['ALBUM'] ?? '';
        final parts = <String>[
          if (artist.isNotEmpty) artist,
          if (album.isNotEmpty) album,
        ];
        return parts.isEmpty ? '--' : parts.join(' / ');
      },
      bottomControls: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 156,
                height: 30,
                child: ShadInput(
                  controller: artistController,
                  enabled: !isRunning,
                  placeholder: const Text('演出者（留空不改）'),
                ),
              ),
              SizedBox(
                width: 168,
                height: 30,
                child: ShadInput(
                  controller: albumController,
                  enabled: !isRunning,
                  placeholder: const Text('專輯名稱（留空不改）'),
                ),
              ),
              SizedBox(
                width: 84,
                height: 30,
                child: ShadInput(
                  controller: yearController,
                  enabled: !isRunning,
                  placeholder: const Text('年份'),
                ),
              ),
              SizedBox(
                width: 112,
                height: 30,
                child: ShadInput(
                  controller: genreController,
                  enabled: !isRunning,
                  placeholder: const Text('類型 Genre'),
                ),
              ),
              ShadButton.outline(
                size: ShadButtonSize.sm,
                enabled: !isRunning,
                onPressed: onPickCoverImage,
                leading: const Icon(LucideIcons.imagePlus, size: 13),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 120),
                  child: Text(
                    coverImagePath != null
                        ? p.basename(coverImagePath!)
                        : '套用封面圖',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (coverImagePath != null)
                ShadButton.ghost(
                  size: ShadButtonSize.sm,
                  enabled: !isRunning,
                  onPressed: onClearCoverImage,
                  child: Icon(
                    LucideIcons.x,
                    size: 13,
                    color: palette.textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ShadCheckbox(
                      value: parseFromFilename,
                      enabled: !isRunning,
                      onChanged: onParseFromFilenameChanged,
                      label: Text(
                        '從檔名解析曲名／曲號',
                        style: TextStyle(
                          fontFamily: StudioTypography.defaultFontFamily,
                          fontSize: 11.5,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    ShadCheckbox(
                      value: autoNumberTracks,
                      enabled: !isRunning,
                      onChanged: onAutoNumberChanged,
                      label: Text(
                        '依序自動編號',
                        style: TextStyle(
                          fontFamily: StudioTypography.defaultFontFamily,
                          fontSize: 11.5,
                          color: palette.textPrimary,
                        ),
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
                leading: const Icon(LucideIcons.save, size: 13),
                child: Text(isRunning ? '套用中...' : '套用標籤'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
