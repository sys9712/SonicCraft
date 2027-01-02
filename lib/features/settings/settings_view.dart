import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/theme.dart';
import '../../core/models/app_settings.dart';
import '../../core/services/binary_locator.dart';

/// 系統設定頁：FFmpeg/FFprobe 偵測與安裝、15 種主題與 4 種質感切換、字型大小、繁簡與系統匣設定。
class SettingsView extends StatelessWidget {
  const SettingsView({
    super.key,
    required this.settings,
    required this.envStatus,
    required this.updateStatus,
    required this.isCheckingEnv,
    required this.isCheckingUpdate,
    required this.isInstallingFfmpeg,
    required this.installMessage,
    required this.onSettingsChanged,
    required this.onRecheckFfmpeg,
    required this.onCheckFfmpegUpdate,
    required this.onPickFfmpegDir,
    required this.onClearFfmpegDir,
    required this.onAutoInstallFfmpeg,
    required this.onUpgradeFfmpeg,
    required this.backLabel,
    required this.onBack,
  });

  final AppSettings settings;
  final FfmpegEnvironmentStatus? envStatus;
  final FfmpegUpdateStatus? updateStatus;
  final bool isCheckingEnv;
  final bool isCheckingUpdate;
  final bool isInstallingFfmpeg;
  final String? installMessage;
  final String backLabel;

  final ValueChanged<AppSettings> onSettingsChanged;
  final VoidCallback onRecheckFfmpeg;
  final VoidCallback onCheckFfmpegUpdate;
  final VoidCallback onPickFfmpegDir;
  final VoidCallback onClearFfmpegDir;
  final VoidCallback onAutoInstallFfmpeg;
  final VoidCallback onUpgradeFfmpeg;
  final VoidCallback onBack;

  static const List<double> _fontSizePresets = <double>[
    11.0,
    12.0,
    13.0,
    14.0,
    15.0,
    16.0,
    17.0,
  ];

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    final surfaceStyle = StudioThemeScope.styleOf(context);
    final busy = isCheckingEnv || isCheckingUpdate || isInstallingFfmpeg;
    final installed = envStatus?.isReady ?? false;
    final hasUpdate = updateStatus?.updateAvailable ?? false;

    return Column(
      children: [
        // 頂部標題列（48px，含返回主頁按鈕）
        StudioChromeSurface(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          bottom: true,
          child: Row(
            children: [
              ShadButton.outline(
                size: ShadButtonSize.sm,
                onPressed: onBack,
                leading: const Icon(LucideIcons.arrowLeft, size: 13),
                child: Text(backLabel),
              ),
              const SizedBox(width: 12),
              Icon(LucideIcons.settings, size: 16, color: palette.accent),
              const SizedBox(width: 8),
              Text(
                '系統設定',
                style: TextStyle(
                  fontFamily: StudioTypography.defaultFontFamily,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
            ],
          ),
        ),

        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 區塊 1：FFmpeg / FFprobe 環境偵測
                    _SectionCard(
                      palette: palette,
                      icon: LucideIcons.terminal,
                      title: '音訊引擎（ffmpeg / ffprobe）',
                      subtitle: '系統啟動時自動偵測執行檔與版本；未安裝時可手動選取目錄或嘗試自動安裝。',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _BinaryRow(
                            palette: palette,
                            name: 'ffmpeg',
                            info: envStatus?.ffmpeg,
                            checking: isCheckingEnv,
                          ),
                          const SizedBox(height: 8),
                          _BinaryRow(
                            palette: palette,
                            name: 'ffprobe',
                            info: envStatus?.ffprobe,
                            checking: isCheckingEnv,
                          ),
                          if (settings.customFfmpegDir != null &&
                              settings.customFfmpegDir!.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '手動指定目錄：${settings.customFfmpegDir}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: StudioTypography.mono(
                                      fontSize: 11,
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ShadButton.ghost(
                                  size: ShadButtonSize.sm,
                                  enabled: !busy,
                                  onPressed: onClearFfmpegDir,
                                  child: const Text('恢復自動偵測'),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              ShadButton.outline(
                                size: ShadButtonSize.sm,
                                enabled: !busy,
                                onPressed: onRecheckFfmpeg,
                                leading: const Icon(
                                  LucideIcons.refreshCw,
                                  size: 13,
                                ),
                                child: Text(isCheckingEnv ? '偵測中...' : '重新偵測'),
                              ),
                              const SizedBox(width: 8),
                              ShadButton.outline(
                                size: ShadButtonSize.sm,
                                enabled: !busy,
                                onPressed: onPickFfmpegDir,
                                leading: const Icon(
                                  LucideIcons.folderOpen,
                                  size: 13,
                                ),
                                child: const Text('手動選取安裝目錄'),
                              ),
                              const SizedBox(width: 8),
                              if (installed && hasUpdate)
                                ShadButton(
                                  size: ShadButtonSize.sm,
                                  enabled: !busy,
                                  onPressed: onUpgradeFfmpeg,
                                  leading: const Icon(
                                    LucideIcons.arrowUpCircle,
                                    size: 13,
                                  ),
                                  child: Text(
                                    isInstallingFfmpeg ? '更新中...' : '更新 FFmpeg',
                                  ),
                                )
                              else if (installed)
                                ShadButton.outline(
                                  size: ShadButtonSize.sm,
                                  enabled: false,
                                  onPressed: null,
                                  leading: const Icon(
                                    LucideIcons.check,
                                    size: 13,
                                  ),
                                  child: const Text('已安裝'),
                                )
                              else
                                ShadButton(
                                  size: ShadButtonSize.sm,
                                  enabled: !busy && envStatus != null,
                                  onPressed: onAutoInstallFfmpeg,
                                  leading: const Icon(
                                    LucideIcons.download,
                                    size: 13,
                                  ),
                                  child: Text(
                                    isInstallingFfmpeg
                                        ? '安裝中...'
                                        : '自動安裝 FFmpeg',
                                  ),
                                ),
                              const Spacer(),
                              ShadButton.outline(
                                size: ShadButtonSize.sm,
                                enabled: !busy && installed,
                                onPressed: onCheckFfmpegUpdate,
                                leading: const Icon(
                                  LucideIcons.search,
                                  size: 13,
                                ),
                                child: Text(
                                  isCheckingUpdate ? '檢查中...' : '檢查更新',
                                ),
                              ),
                            ],
                          ),
                          if (updateStatus != null &&
                              updateStatus!.message.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              updateStatus!.message,
                              style: StudioTypography.tabular(
                                fontSize: 11.5,
                                color: updateStatus!.updateAvailable
                                    ? palette.warning
                                    : palette.textSecondary,
                              ),
                            ),
                          ],
                          if (installMessage != null &&
                              installMessage!.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              installMessage!,
                              style: TextStyle(
                                fontFamily: StudioTypography.defaultFontFamily,
                                fontSize: 11.5,
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // 區塊 2：15 種主題切換（8 暗 + 7 亮，固定 3 排 × 5 列）
                    _SectionCard(
                      palette: palette,
                      icon: LucideIcons.palette,
                      title: '介面主題（15 種預設：8 暗色 / 7 亮色）',
                      subtitle: '點擊即可即時套用並自動儲存設定。',
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          const columns = 5;
                          const spacing = 10.0;
                          final itemWidth =
                              (constraints.maxWidth - spacing * (columns - 1)) /
                              columns;
                          return Wrap(
                            spacing: spacing,
                            runSpacing: spacing,
                            children: kStudioThemes.map((preset) {
                              final selected = settings.themeId == preset.id;
                              return GestureDetector(
                                onTap: () => onSettingsChanged(
                                  settings.copyWith(themeId: preset.id),
                                ),
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: Container(
                                    width: itemWidth,
                                    padding: const EdgeInsets.all(10),
                                    decoration: surfaceStyle.panelDecoration(
                                      preset,
                                      selected: selected,
                                      radius: surfaceStyle.controlRadius + 2,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            _SwatchDot(preset.workspaceBg),
                                            const SizedBox(width: 4),
                                            _SwatchDot(preset.chromeBg),
                                            const SizedBox(width: 4),
                                            _SwatchDot(preset.accent),
                                            const Spacer(),
                                            if (selected)
                                              Icon(
                                                LucideIcons.check,
                                                size: 13,
                                                color: preset.accent,
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          preset.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: StudioTypography
                                                .defaultFontFamily,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                            color: preset.textPrimary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          );
                        },
                      ),
                    ),

                    const SizedBox(height: 16),

                    // 區塊 2.5：介面質感切換（標準 / Glassmorphism / Neumorphism / Claymorphism）
                    _SectionCard(
                      palette: palette,
                      icon: LucideIcons.layers,
                      title: '介面質感（4 種風格）',
                      subtitle: '可搭配上方任一暗色或亮色主題即時切換並自動儲存。',
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          const columns = 4;
                          const spacing = 12.0;
                          final cardWidth =
                              (constraints.maxWidth - spacing * (columns - 1)) /
                              columns;
                          return Wrap(
                            spacing: spacing,
                            runSpacing: spacing,
                            children: StudioSurfaceStyle.values.map((preset) {
                              final selected = surfaceStyle == preset;
                              return _SurfaceStyleCard(
                                palette: palette,
                                stylePreset: preset,
                                width: cardWidth,
                                selected: selected,
                                onTap: () => onSettingsChanged(
                                  settings.copyWith(surfaceStyle: preset.id),
                                ),
                              );
                            }).toList(),
                          );
                        },
                      ),
                    ),

                    const SizedBox(height: 16),

                    // 區塊 3：介面字型大小
                    _SectionCard(
                      palette: palette,
                      icon: LucideIcons.type,
                      title: '介面字型大小',
                      subtitle: '調整整個應用程式的文字縮放比例（預設 13 px）。',
                      child: Row(
                        children: [
                          for (final size in _fontSizePresets) ...[
                            _FontSizeChip(
                              palette: palette,
                              sizePx: size,
                              selected:
                                  (settings.uiFontSize - size).abs() < 0.1,
                              onTap: () => onSettingsChanged(
                                settings.copyWith(uiFontSize: size),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          const Spacer(),
                          Text(
                            '目前：${settings.uiFontSize.round()} px (${(settings.textScaleFactor * 100).round()}%)',
                            style: StudioTypography.tabular(
                              fontSize: 12,
                              color: palette.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // 區塊 4：檔案／標籤編碼與輸出結構設定
                    _SectionCard(
                      palette: palette,
                      icon: LucideIcons.languages,
                      title: '檔名與 ID3 標籤編碼',
                      subtitle: '非 UTF-8 編碼（Big5 / GBK / GB18030 / 日文 Shift_JIS / EUC-JP 與雙重亂碼）會自動辨識並修復為 UTF-8；日文內容自動跳過簡轉繁。',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ShadCheckbox(
                            value: settings.applyTextFixInTools,
                            onChanged: (v) => onSettingsChanged(
                              settings.copyWith(applyTextFixInTools: v),
                            ),
                            label: Text(
                              '在「音量平均化／MP3 合併／影片抽音訊／簡易降噪」執行時同步套用編碼與繁簡修正',
                              style: TextStyle(
                                fontFamily: StudioTypography.defaultFontFamily,
                                fontSize: 12.5,
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          ShadCheckbox(
                            value: settings.autoConvertS2T,
                            onChanged: (v) => onSettingsChanged(
                              settings.copyWith(autoConvertS2T: v),
                            ),
                            label: Text(
                              '偵測到簡體中文時，自動轉換為繁體中文（日文會自動略過）',
                              style: TextStyle(
                                fontFamily: StudioTypography.defaultFontFamily,
                                fontSize: 12.5,
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          ShadCheckbox(
                            value: settings.fixFolderNames,
                            onChanged: (v) => onSettingsChanged(
                              settings.copyWith(fixFolderNames: v),
                            ),
                            label: Text(
                              '資料夾名稱若為亂碼（中／日文）或簡體中文，一併修復／轉換（可選）',
                              style: TextStyle(
                                fontFamily: StudioTypography.defaultFontFamily,
                                fontSize: 12.5,
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          ShadCheckbox(
                            value: settings.preserveFolderStructure,
                            onChanged: (v) => onSettingsChanged(
                              settings.copyWith(preserveFolderStructure: v),
                            ),
                            label: Text(
                              '另存至指定目錄時，預設保留原始資料夾結構（含所選根目錄）',
                              style: TextStyle(
                                fontFamily: StudioTypography.defaultFontFamily,
                                fontSize: 12.5,
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // 區塊 5：系統匣行為
                    _SectionCard(
                      palette: palette,
                      icon: LucideIcons.panelBottom,
                      title: '系統匣與背景執行',
                      subtitle: '縮至系統匣後可於選單與提示文字即時查看任務進度。',
                      child: ShadCheckbox(
                        value: settings.minimizeToTrayOnClose,
                        onChanged: (v) => onSettingsChanged(
                          settings.copyWith(minimizeToTrayOnClose: v),
                        ),
                        label: Text(
                          '點擊右上角關閉按鈕時縮至系統匣（而非直接結束程式）',
                          style: TextStyle(
                            fontFamily: StudioTypography.defaultFontFamily,
                            fontSize: 12.5,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.palette,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final StudioPalette palette;
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final surfaceStyle = StudioThemeScope.styleOf(context);
    return StudioSurfacePanel(
      padding: const EdgeInsets.all(16),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 15, color: palette.accent),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: StudioTypography.defaultFontFamily,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(
                fontFamily: StudioTypography.defaultFontFamily,
                fontSize: 12,
                color: palette.textSecondary,
              ),
            ),
            SizedBox(height: surfaceStyle == StudioSurfaceStyle.clay ? 16 : 14),
            child,
          ],
        ),
      ),
    );
  }
}

class _SurfaceStyleCard extends StatelessWidget {
  const _SurfaceStyleCard({
    required this.palette,
    required this.stylePreset,
    required this.width,
    required this.selected,
    required this.onTap,
  });

  final StudioPalette palette;
  final StudioSurfaceStyle stylePreset;
  final double width;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final previewBg = stylePreset == StudioSurfaceStyle.glass
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              palette.accent.withValues(alpha: palette.isLight ? 0.30 : 0.42),
              palette.workspaceBg,
              palette.success.withValues(alpha: palette.isLight ? 0.22 : 0.26),
            ],
          )
        : null;
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          width: width,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: stylePreset == StudioSurfaceStyle.glass
                ? null
                : palette.workspaceBg,
            gradient: previewBg,
            borderRadius: BorderRadius.circular(stylePreset.cardRadius * 0.75),
            border: Border.all(
              color: selected ? palette.accent : palette.border,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 以該質感本身繪製迷你示範卡片
              Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: stylePreset.panelDecoration(
                  palette,
                  radius: stylePreset.controlRadius + 2,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: palette.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 6,
                        decoration: BoxDecoration(
                          color: palette.textSecondary.withValues(alpha: 0.38),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      stylePreset.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: StudioTypography.defaultFontFamily,
                        fontSize: 12,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: selected ? palette.accent : palette.textPrimary,
                      ),
                    ),
                  ),
                  if (selected)
                    Icon(LucideIcons.check, size: 13, color: palette.accent),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                stylePreset.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: StudioTypography.defaultFontFamily,
                  fontSize: 10.5,
                  color: palette.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BinaryRow extends StatelessWidget {
  const _BinaryRow({
    required this.palette,
    required this.name,
    required this.info,
    required this.checking,
  });

  final StudioPalette palette;
  final String name;
  final BinaryCheckInfo? info;
  final bool checking;

  @override
  Widget build(BuildContext context) {
    final surfaceStyle = StudioThemeScope.styleOf(context);
    final installed = info?.installed == true;
    final dotColor = checking
        ? palette.warning
        : (installed ? palette.success : palette.danger);
    final detail = checking
        ? '偵測中...'
        : (info == null
              ? '尚未偵測'
              : (installed
                    ? (info!.versionLine ?? '已安裝')
                    : '未安裝或無法執行（${info!.error ?? info!.resolvedPath}）'));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: surfaceStyle.chipDecoration(palette, selected: false),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 68,
            child: Text(
              name,
              style: StudioTypography.mono(
                fontSize: 12,
                color: palette.textPrimary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: StudioTypography.mono(
                fontSize: 11.5,
                color: installed ? palette.textSecondary : palette.danger,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SwatchDot extends StatelessWidget {
  const _SwatchDot(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0x33FFFFFF), width: 1),
      ),
    );
  }
}

class _FontSizeChip extends StatelessWidget {
  const _FontSizeChip({
    required this.palette,
    required this.sizePx,
    required this.selected,
    required this.onTap,
  });

  final StudioPalette palette;
  final double sizePx;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surfaceStyle = StudioThemeScope.styleOf(context);
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: surfaceStyle.chipDecoration(palette, selected: selected),
          child: Text(
            '${sizePx.round()}',
            style: StudioTypography.tabular(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? palette.accent : palette.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
