import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show SelectableText;
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/theme.dart';
import '../../core/models/audio_file_item.dart';
import '../../core/utils/text_encoding_fixer.dart';
import '../../core/utils/time_formatter.dart';

/// 顯示單一 MP3 檔案的完整資訊對話框（檔案屬性、音訊軌規格、封面與全部 ID3 標籤）。
Future<void> showMp3InfoDialog(
  BuildContext context,
  AudioFileItem item, {
  required bool autoConvertS2T,
}) {
  return showShadDialog<void>(
    context: context,
    builder: (dialogContext) {
      final palette = StudioThemeScope.of(context);
      final nameFix = TextEncodingFixer.analyzeText(
        item.fileName,
        convertS2T: autoConvertS2T,
      );
      final sortedTagKeys = item.tags.keys.toList()..sort();

      return ShadDialog(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 600),
        title: Row(
          children: [
            Icon(LucideIcons.fileAudio, size: 16, color: palette.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                item.fileName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        description: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            item.path,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: StudioTypography.mono(
              fontSize: 11,
              color: palette.textMuted,
            ),
          ),
        ),
        actions: [
          ShadButton.outline(
            size: ShadButtonSize.sm,
            onPressed: () {
              Clipboard.setData(ClipboardData(text: item.path));
            },
            leading: const Icon(LucideIcons.copy, size: 13),
            child: const Text('複製路徑'),
          ),
          ShadButton(
            size: ShadButtonSize.sm,
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('關閉'),
          ),
        ],
        child: SizedBox(
          width: 580,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionHeader(title: '檔案與音訊規格', palette: palette),
                const SizedBox(height: 6),
                _InfoGrid(
                  palette: palette,
                  rows: [
                    ('檔案大小', TimeFormatter.formatFileSize(item.sizeBytes)),
                    (
                      '修改時間',
                      item.modifiedAt.toLocal().toString().split('.').first,
                    ),
                    (
                      '精準時長',
                      item.durationMs != null
                          ? '${TimeFormatter.formatDurationMs(item.durationMs)} (${item.durationMs} ms)'
                          : (item.probeStatus == AudioProbeStatus.error
                                ? '讀取失敗'
                                : '尚未掃描完成'),
                    ),
                    ('容器格式', item.formatName ?? '--'),
                    ('音訊編碼', item.codecName ?? '--'),
                    (
                      '位元率',
                      item.bitRate != null
                          ? '${(item.bitRate! / 1000).round()} kbps'
                          : '--',
                    ),
                    (
                      '取樣率',
                      item.sampleRate != null ? '${item.sampleRate} Hz' : '--',
                    ),
                    (
                      '聲道',
                      item.channels != null
                          ? '${item.channels} ch${item.channelLayout != null ? ' (${item.channelLayout})' : ''}'
                          : '--',
                    ),
                    (
                      '內嵌封面',
                      item.hasCoverArt ? (item.coverArtSummary ?? '有') : '無',
                    ),
                    if (nameFix.encodingRepaired || nameFix.hasSimplified)
                      (
                        '檔名偵測',
                        '${nameFix.detectedEncoding}'
                            '${nameFix.hasSimplified ? ' / 含簡體' : ''}'
                            ' → ${nameFix.fixed}',
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                _SectionHeader(
                  title: 'ID3 標籤資訊（${sortedTagKeys.length} 項）',
                  palette: palette,
                ),
                const SizedBox(height: 6),
                if (sortedTagKeys.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.chromeBg,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: palette.border, width: 1),
                    ),
                    child: Text(
                      item.probeStatus == AudioProbeStatus.ready
                          ? '此檔案未包含 ID3 標籤'
                          : '尚在背景掃描標籤資訊中...',
                      style: TextStyle(
                        fontFamily: StudioTypography.defaultFontFamily,
                        fontSize: 12,
                        color: palette.textMuted,
                      ),
                    ),
                  )
                else
                  _InfoGrid(
                    palette: palette,
                    rows: sortedTagKeys.map((key) {
                      final raw = item.tags[key] ?? '';
                      final check = TextEncodingFixer.analyzeText(
                        raw,
                        convertS2T: autoConvertS2T,
                      );
                      final hint = <String>[
                        if (check.encodingRepaired) check.detectedEncoding,
                        if (check.hasSimplified) '簡體',
                      ];
                      final displayValue = hint.isEmpty
                          ? raw
                          : '$raw\n[${hint.join(' · ')}] → ${check.fixed}';
                      return (key, displayValue);
                    }).toList(),
                  ),
                if (item.errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: palette.chromeBg,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: palette.danger, width: 1),
                    ),
                    child: Text(
                      '讀取錯誤：${item.errorMessage}',
                      style: TextStyle(
                        fontFamily: StudioTypography.defaultFontFamily,
                        fontSize: 12,
                        color: palette.danger,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// 顯示「目標響度（LUFS / EBU R128）」說明對話框。
Future<void> showLoudnessInfoDialog(BuildContext context) {
  return showShadDialog<void>(
    context: context,
    builder: (dialogContext) {
      final palette = StudioThemeScope.of(context);
      return ShadDialog(
        constraints: const BoxConstraints(maxWidth: 540),
        title: Row(
          children: [
            Icon(LucideIcons.audioLines, size: 16, color: palette.accent),
            const SizedBox(width: 8),
            const Text('目標響度說明（LUFS / EBU R128）'),
          ],
        ),
        description: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'LUFS（Loudness Units relative to Full Scale）衡量「人耳實際聽到的音量大小」，'
            '數值越接近 0 代表越大聲，比單純拉高峰值更適合讓不同來源的 MP3 保持音量一致。',
            style: TextStyle(
              fontFamily: StudioTypography.defaultFontFamily,
              fontSize: 12.5,
              color: palette.textSecondary,
              height: 1.5,
            ),
          ),
        ),
        actions: [
          ShadButton(
            size: ShadButtonSize.sm,
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('了解'),
          ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _InfoGrid(
                palette: palette,
                rows: const [
                  ('-14.0 LUFS', '響亮飽滿｜適合 Spotify / YouTube / 串流音樂與流行樂'),
                  ('-16.0 LUFS', '均衡推薦（預設）｜適合 Podcast、有聲書、日常隨身聽與混合歌單'),
                  ('-18.0 LUFS', '自然動態｜適合古典樂、現場錄音、爵士等動態範圍較大的音樂'),
                  ('-23.0 LUFS', '廣播標準｜符合 EBU R128 電視與廣播節目規範'),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: palette.chromeBg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: palette.border, width: 1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '固定安全參數',
                      style: TextStyle(
                        fontFamily: StudioTypography.defaultFontFamily,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '• True Peak（真峰值上限）：-1.5 dBTP — 避免轉檔或播放時破音削波。\n'
                      '• LRA（響度範圍目標）：11.0 LU — 保留自然的強弱起伏。\n'
                      '• 若想同時修正檔案或 ID3 標籤的亂碼／簡體字，可勾選下方「修正編碼/繁簡」。',
                      style: StudioTypography.tabular(
                        fontSize: 11.5,
                        color: palette.textSecondary,
                        height: 1.55,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.palette});

  final String title;
  final StudioPalette palette;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        fontFamily: StudioTypography.defaultFontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: palette.textPrimary,
      ),
    );
  }
}

class _InfoGrid extends StatelessWidget {
  const _InfoGrid({required this.palette, required this.rows});

  final StudioPalette palette;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: palette.chromeBg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: palette.border, width: 1),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                border: i == rows.length - 1
                    ? null
                    : Border(
                        bottom: BorderSide(color: palette.border, width: 1),
                      ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 110,
                    child: Text(
                      rows[i].$1,
                      style: StudioTypography.tabular(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: SelectableText(
                      rows[i].$2,
                      style: StudioTypography.tabular(
                        fontSize: 11.5,
                        color: palette.textPrimary,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
