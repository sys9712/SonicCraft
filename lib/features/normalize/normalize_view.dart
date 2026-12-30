import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/theme.dart';
import '../../core/models/audio_file_item.dart';
import '../../core/models/task_session.dart';
import '../../core/utils/time_formatter.dart';

/// 工具 1：音量平均化（Batch Loudness Normalizer）工作區。
class NormalizeView extends StatefulWidget {
  const NormalizeView({
    super.key,
    required this.items,
    required this.itemStatuses,
    required this.targetLufs,
    required this.overwriteOriginal,
    required this.outputDir,
    required this.isRunning,
    required this.onFilesDropped,
    required this.onPickFiles,
    required this.onPickFolder,
    required this.onClearAll,
    required this.onRemoveItem,
    required this.onTargetLufsChanged,
    required this.onOverwriteChanged,
    required this.onPickOutputDir,
    required this.onStart,
  });

  final List<AudioFileItem> items;
  final Map<String, TaskStatus> itemStatuses;
  final double targetLufs;
  final bool overwriteOriginal;
  final String? outputDir;
  final bool isRunning;

  final ValueChanged<List<String>> onFilesDropped;
  final VoidCallback onPickFiles;
  final VoidCallback onPickFolder;
  final VoidCallback onClearAll;
  final ValueChanged<String> onRemoveItem;
  final ValueChanged<double> onTargetLufsChanged;
  final ValueChanged<bool> onOverwriteChanged;
  final VoidCallback onPickOutputDir;
  final VoidCallback onStart;

  @override
  State<NormalizeView> createState() => _NormalizeViewState();
}

class _NormalizeViewState extends State<NormalizeView> {
  bool _isDragging = false;

  static const List<double> _lufsPresets = <double>[-14.0, -16.0, -18.0, -23.0];

  @override
  Widget build(BuildContext context) {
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
          decoration: const BoxDecoration(
            color: StudioColors.workspaceBg,
            border: Border(
              bottom: BorderSide(color: StudioColors.border, width: 1),
            ),
          ),
          child: Row(
            children: [
              const Icon(
                LucideIcons.audioLines,
                size: 16,
                color: StudioColors.accent,
              ),
              const SizedBox(width: 8),
              Text(
                '音量平均化',
                style: TextStyle(
                  fontFamily: StudioTypography.defaultFontFamily,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: StudioColors.textPrimary,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: StudioColors.surfaceBg,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: StudioColors.border, width: 1),
                ),
                child: Text(
                  '${widget.items.length} 個檔案',
                  style: StudioTypography.tabular(
                    fontSize: 11,
                    color: StudioColors.textSecondary,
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
                child: const Text('清空'),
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
              if (paths.isNotEmpty) {
                widget.onFilesDropped(paths);
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Container(
                decoration: BoxDecoration(
                  color: widget.items.isEmpty
                      ? StudioColors.surfaceBg
                      : StudioColors.workspaceBg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: _isDragging
                        ? StudioColors.accent
                        : StudioColors.border,
                    width: 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: widget.items.isEmpty
                    ? _buildEmptyDropZone()
                    : _buildFileTable(),
              ),
            ),
          ),
        ),

        // 底部參數控制條（56px）
        Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: const BoxDecoration(
            color: StudioColors.chromeBg,
            border: Border(
              top: BorderSide(color: StudioColors.border, width: 1),
            ),
          ),
          child: Row(
            children: [
              Text(
                '目標響度',
                style: TextStyle(
                  fontFamily: StudioTypography.defaultFontFamily,
                  fontSize: 12,
                  color: StudioColors.textSecondary,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 128,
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
                      color: StudioColors.textPrimary,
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
              const SizedBox(width: 16),
              Text(
                '輸出方式',
                style: TextStyle(
                  fontFamily: StudioTypography.defaultFontFamily,
                  fontSize: 12,
                  color: StudioColors.textSecondary,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 186,
                child: ShadSelect<bool>(
                  enabled: !widget.isRunning,
                  initialValue: widget.overwriteOriginal,
                  onChanged: (value) {
                    if (value != null) widget.onOverwriteChanged(value);
                  },
                  selectedOptionBuilder: (context, value) => Text(
                    value ? '覆蓋原檔（安全暫存）' : '另存至指定目錄',
                    style: TextStyle(
                      fontFamily: StudioTypography.defaultFontFamily,
                      fontSize: 12,
                      color: StudioColors.textPrimary,
                    ),
                  ),
                  options: const [
                    ShadOption<bool>(value: true, child: Text('覆蓋原檔（安全暫存）')),
                    ShadOption<bool>(value: false, child: Text('另存至指定目錄')),
                  ],
                ),
              ),
              if (!widget.overwriteOriginal) ...[
                const SizedBox(width: 8),
                ShadButton.outline(
                  size: ShadButtonSize.sm,
                  enabled: !widget.isRunning,
                  onPressed: widget.onPickOutputDir,
                  leading: const Icon(LucideIcons.folderOutput, size: 13),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: Text(
                      widget.outputDir != null && widget.outputDir!.isNotEmpty
                          ? p.basename(widget.outputDir!)
                          : '選擇輸出資料夾',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
              const Spacer(),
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

  Widget _buildEmptyDropZone() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _isDragging
                  ? StudioColors.accentSoft
                  : StudioColors.hoverBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: _isDragging ? StudioColors.accent : StudioColors.border,
              ),
            ),
            child: Icon(
              LucideIcons.upload,
              size: 20,
              color: _isDragging
                  ? StudioColors.accent
                  : StudioColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _isDragging ? '放開滑鼠以載入 MP3 檔案' : '拖曳 MP3 檔案或整個資料夾至此處',
            style: TextStyle(
              fontFamily: StudioTypography.defaultFontFamily,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: StudioColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '採用 EBU R128 響度標準化，自動保留 ID3 標籤與內嵌封面，覆蓋原檔一律經 .tmp.mp3 原子替換',
            style: TextStyle(
              fontFamily: StudioTypography.defaultFontFamily,
              fontSize: 12,
              color: StudioColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFileTable() {
    return Column(
      children: [
        // 表頭（固定 34px）
        Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: const BoxDecoration(
            color: StudioColors.surfaceBg,
            border: Border(
              bottom: BorderSide(color: StudioColors.border, width: 1),
            ),
          ),
          child: Row(
            children: [
              SizedBox(width: 40, child: _headerText('#')),
              Expanded(flex: 5, child: _headerText('檔案名稱')),
              SizedBox(width: 84, child: _headerText('大小', alignRight: true)),
              SizedBox(width: 92, child: _headerText('時長', alignRight: true)),
              SizedBox(width: 112, child: _headerText('規格', alignRight: true)),
              SizedBox(width: 96, child: _headerText('狀態', alignRight: true)),
              const SizedBox(width: 34),
            ],
          ),
        ),

        // 高密度表格列（列高 38px）
        Expanded(
          child: ListView.builder(
            itemCount: widget.items.length,
            itemExtent: 38,
            itemBuilder: (context, index) {
              final item = widget.items[index];
              final taskStatus = widget.itemStatuses[item.id];
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: index.isEven
                      ? StudioColors.workspaceBg
                      : StudioColors.chromeBg,
                  border: const Border(
                    bottom: BorderSide(color: StudioColors.border, width: 1),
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
                          color: StudioColors.textMuted,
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
                          color: StudioColors.textPrimary,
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
                          color: StudioColors.textSecondary,
                        ),
                      ),
                    ),
                    SizedBox(width: 92, child: _buildDurationCell(item)),
                    SizedBox(
                      width: 112,
                      child: Text(
                        item.formatSummary,
                        textAlign: TextAlign.right,
                        style: StudioTypography.tabular(
                          fontSize: 11.5,
                          color: StudioColors.textSecondary,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 96,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: _buildStatusLabel(item, taskStatus),
                      ),
                    ),
                    SizedBox(
                      width: 34,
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
                                  ? StudioColors.textMuted
                                  : StudioColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _headerText(String label, {bool alignRight = false}) {
    return Text(
      label,
      textAlign: alignRight ? TextAlign.right : TextAlign.left,
      style: TextStyle(
        fontFamily: StudioTypography.defaultFontFamily,
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
        color: StudioColors.textSecondary,
      ),
    );
  }

  Widget _buildDurationCell(AudioFileItem item) {
    if (item.probeStatus == AudioProbeStatus.error) {
      return Text(
        '錯誤／無法讀取',
        textAlign: TextAlign.right,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: StudioTypography.tabular(
          fontSize: 11,
          color: StudioColors.danger,
        ),
      );
    }
    if (item.probeStatus == AudioProbeStatus.scanning ||
        item.probeStatus == AudioProbeStatus.pending) {
      return Text(
        '掃描中...',
        textAlign: TextAlign.right,
        style: StudioTypography.tabular(
          fontSize: 11.5,
          color: StudioColors.textMuted,
        ),
      );
    }
    return Text(
      TimeFormatter.formatDurationMs(item.durationMs),
      textAlign: TextAlign.right,
      style: StudioTypography.tabular(
        fontSize: 12,
        color: StudioColors.textPrimary,
      ),
    );
  }

  Widget _buildStatusLabel(AudioFileItem item, TaskStatus? status) {
    if (item.probeStatus == AudioProbeStatus.error) {
      return Text(
        '無法讀取',
        style: StudioTypography.tabular(
          fontSize: 11.5,
          color: StudioColors.danger,
        ),
      );
    }
    return switch (status) {
      TaskStatus.processing => Text(
        '處理中',
        style: StudioTypography.tabular(
          fontSize: 11.5,
          color: StudioColors.accent,
        ),
      ),
      TaskStatus.completed => Text(
        '已完成',
        style: StudioTypography.tabular(
          fontSize: 11.5,
          color: StudioColors.success,
        ),
      ),
      TaskStatus.failed => Text(
        '失敗',
        style: StudioTypography.tabular(
          fontSize: 11.5,
          color: StudioColors.danger,
        ),
      ),
      TaskStatus.cancelled => Text(
        '已取消',
        style: StudioTypography.tabular(
          fontSize: 11.5,
          color: StudioColors.warning,
        ),
      ),
      _ => Text(
        '待命',
        style: StudioTypography.tabular(
          fontSize: 11.5,
          color: StudioColors.textMuted,
        ),
      ),
    };
  }
}
