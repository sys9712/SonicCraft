import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Dark Studio 風格色彩 Token（細邊框取代陰影，高對比深色工作區）。
class StudioColors {
  const StudioColors._();

  /// 主工作區底色 `#111113`
  static const Color workspaceBg = Color(0xFF111113);

  /// 側邊欄 / 頂部列 / 底部列底色 `#161619`
  static const Color chromeBg = Color(0xFF161619);

  /// 卡片 / 拖曳區底色 `#1C1C20`
  static const Color surfaceBg = Color(0xFF1C1C20);

  /// 選中 / Hover 底色 `#25252B`
  static const Color hoverBg = Color(0xFF25252B);

  /// 1px 細邊框與分隔線 `rgba(255, 255, 255, 0.08)`
  static const Color border = Color(0x14FFFFFF);

  /// 強調邊框 `rgba(255, 255, 255, 0.14)`
  static const Color borderStrong = Color(0x24FFFFFF);

  /// 主要文字 `#F2F2F5`
  static const Color textPrimary = Color(0xFFF2F2F5);

  /// 次要文字 `#9A9AA4`
  static const Color textSecondary = Color(0xFF9A9AA4);

  /// 更低階層提示文字
  static const Color textMuted = Color(0xFF6B6B76);

  /// 主強調色 `#3B82F6`
  static const Color accent = Color(0xFF3B82F6);

  /// 強調色半透明背景
  static const Color accentSoft = Color(0x243B82F6);

  /// 成功 / 警告 / 錯誤狀態色
  static const Color success = Color(0xFF22C55E);
  static const Color warning = Color(0xFFF59E0B);
  static const Color danger = Color(0xFFEF4444);
}

/// Dark Studio 排版與等寬數字樣式輔助工具。
class StudioTypography {
  const StudioTypography._();

  /// 預留跨平台繁體中文字體設定：後續若打包 Noto Sans TC / PingFang 等字型，
  /// 僅需在此處調整即可全域套用至 `ShadThemeData`。
  static String? get defaultFontFamily {
    if (Platform.isMacOS) return 'PingFang TC';
    if (Platform.isWindows) return 'Microsoft JhengHei UI';
    return 'Noto Sans CJK TC';
  }

  /// 等寬字體（用於即時 Log 檢視器）。
  static String get monoFontFamily {
    if (Platform.isMacOS) return 'Menlo';
    if (Platform.isWindows) return 'Consolas';
    return 'monospace';
  }

  /// 套用 `FontFeature.tabularFigures()` 的等寬數字樣式（用於編號、大小、時長、LUFS、百分比）。
  static TextStyle tabular({
    double fontSize = 12,
    FontWeight fontWeight = FontWeight.w400,
    Color color = StudioColors.textPrimary,
    double? height,
  }) {
    return TextStyle(
      fontFamily: defaultFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
  }

  /// 等寬 Log 文字樣式。
  static TextStyle mono({
    double fontSize = 11.5,
    Color color = StudioColors.textSecondary,
    double height = 1.45,
  }) {
    return TextStyle(
      fontFamily: monoFontFamily,
      fontSize: fontSize,
      color: color,
      height: height,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
  }
}

/// 建立音律工坊 · SonicCraft 專用的 Dark Studio `ShadThemeData`。
ShadThemeData buildDarkStudioTheme({String? fontFamily}) {
  final effectiveFontFamily = fontFamily ?? StudioTypography.defaultFontFamily;

  return ShadThemeData(
    brightness: Brightness.dark,
    colorScheme: const ShadZincColorScheme.dark(
      background: StudioColors.workspaceBg,
      foreground: StudioColors.textPrimary,
      card: StudioColors.surfaceBg,
      cardForeground: StudioColors.textPrimary,
      popover: StudioColors.surfaceBg,
      popoverForeground: StudioColors.textPrimary,
      primary: StudioColors.accent,
      primaryForeground: StudioColors.textPrimary,
      secondary: StudioColors.hoverBg,
      secondaryForeground: StudioColors.textPrimary,
      muted: StudioColors.chromeBg,
      mutedForeground: StudioColors.textSecondary,
      accent: StudioColors.hoverBg,
      accentForeground: StudioColors.textPrimary,
      destructive: StudioColors.danger,
      destructiveForeground: StudioColors.textPrimary,
      border: StudioColors.border,
      input: StudioColors.borderStrong,
      ring: StudioColors.accent,
      selection: StudioColors.accentSoft,
    ),
    textTheme: ShadTextTheme(family: effectiveFontFamily),
    radius: BorderRadius.circular(6),
  );
}
