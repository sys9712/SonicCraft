import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// 單一介面主題色彩組合（1px 細邊框取代 Elevation 陰影）。
class StudioPalette {
  const StudioPalette({
    required this.id,
    required this.name,
    required this.brightness,
    required this.workspaceBg,
    required this.chromeBg,
    required this.surfaceBg,
    required this.hoverBg,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentSoft,
    required this.success,
    required this.warning,
    required this.danger,
  });

  final String id;
  final String name;
  final Brightness brightness;
  final Color workspaceBg;
  final Color chromeBg;
  final Color surfaceBg;
  final Color hoverBg;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentSoft;
  final Color success;
  final Color warning;
  final Color danger;

  bool get isLight => brightness == Brightness.light;
}

/// 內建 10 種主題預設。
const List<StudioPalette> kStudioThemes = <StudioPalette>[
  StudioPalette(
    id: 'dark_studio',
    name: 'Dark Studio',
    brightness: Brightness.dark,
    workspaceBg: Color(0xFF111113),
    chromeBg: Color(0xFF161619),
    surfaceBg: Color(0xFF1C1C20),
    hoverBg: Color(0xFF25252B),
    border: Color(0x14FFFFFF),
    borderStrong: Color(0x24FFFFFF),
    textPrimary: Color(0xFFF2F2F5),
    textSecondary: Color(0xFF9A9AA4),
    textMuted: Color(0xFF6B6B76),
    accent: Color(0xFF3B82F6),
    accentSoft: Color(0x243B82F6),
    success: Color(0xFF22C55E),
    warning: Color(0xFFF59E0B),
    danger: Color(0xFFEF4444),
  ),
  StudioPalette(
    id: 'midnight_blue',
    name: '午夜藍',
    brightness: Brightness.dark,
    workspaceBg: Color(0xFF0B1120),
    chromeBg: Color(0xFF0F172A),
    surfaceBg: Color(0xFF152036),
    hoverBg: Color(0xFF1E2D4A),
    border: Color(0x1A93C5FD),
    borderStrong: Color(0x2E93C5FD),
    textPrimary: Color(0xFFF1F5F9),
    textSecondary: Color(0xFF94A3B8),
    textMuted: Color(0xFF64748B),
    accent: Color(0xFF38BDF8),
    accentSoft: Color(0x2638BDF8),
    success: Color(0xFF34D399),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
  ),
  StudioPalette(
    id: 'emerald_studio',
    name: '翡翠錄音室',
    brightness: Brightness.dark,
    workspaceBg: Color(0xFF0D1412),
    chromeBg: Color(0xFF111B18),
    surfaceBg: Color(0xFF172420),
    hoverBg: Color(0xFF1F302B),
    border: Color(0x186EE7B7),
    borderStrong: Color(0x2B6EE7B7),
    textPrimary: Color(0xFFECFDF5),
    textSecondary: Color(0xFF9CAFA8),
    textMuted: Color(0xFF667B73),
    accent: Color(0xFF10B981),
    accentSoft: Color(0x2610B981),
    success: Color(0xFF34D399),
    warning: Color(0xFFF59E0B),
    danger: Color(0xFFFB7185),
  ),
  StudioPalette(
    id: 'amber_tape',
    name: '琥珀磁帶',
    brightness: Brightness.dark,
    workspaceBg: Color(0xFF14110E),
    chromeBg: Color(0xFF1A1612),
    surfaceBg: Color(0xFF221D17),
    hoverBg: Color(0xFF2E271E),
    border: Color(0x1AFCD34D),
    borderStrong: Color(0x2EFCD34D),
    textPrimary: Color(0xFFFAF5EE),
    textSecondary: Color(0xFFB3A695),
    textMuted: Color(0xFF7C7062),
    accent: Color(0xFFF59E0B),
    accentSoft: Color(0x26F59E0B),
    success: Color(0xFF4ADE80),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
  ),
  StudioPalette(
    id: 'violet_vinyl',
    name: '紫韻黑膠',
    brightness: Brightness.dark,
    workspaceBg: Color(0xFF110E19),
    chromeBg: Color(0xFF171321),
    surfaceBg: Color(0xFF1E192C),
    hoverBg: Color(0xFF2A233D),
    border: Color(0x1AC4B5FD),
    borderStrong: Color(0x2EC4B5FD),
    textPrimary: Color(0xFFF5F3FF),
    textSecondary: Color(0xFFA79FC0),
    textMuted: Color(0xFF726A8C),
    accent: Color(0xFFA855F7),
    accentSoft: Color(0x26A855F7),
    success: Color(0xFF4ADE80),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFFB7185),
  ),
  StudioPalette(
    id: 'crimson_mix',
    name: '緋紅混音台',
    brightness: Brightness.dark,
    workspaceBg: Color(0xFF140F11),
    chromeBg: Color(0xFF1B1417),
    surfaceBg: Color(0xFF241B1F),
    hoverBg: Color(0xFF312429),
    border: Color(0x1AFDA4AF),
    borderStrong: Color(0x2EFDA4AF),
    textPrimary: Color(0xFFFFF1F2),
    textSecondary: Color(0xFFB8A1A6),
    textMuted: Color(0xFF816D72),
    accent: Color(0xFFF43F5E),
    accentSoft: Color(0x26F43F5E),
    success: Color(0xFF34D399),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFEF4444),
  ),
  StudioPalette(
    id: 'slate_minimal',
    name: '岩灰極簡',
    brightness: Brightness.dark,
    workspaceBg: Color(0xFF121417),
    chromeBg: Color(0xFF181B20),
    surfaceBg: Color(0xFF1F2329),
    hoverBg: Color(0xFF2A2F38),
    border: Color(0x18FFFFFF),
    borderStrong: Color(0x28FFFFFF),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFF9AA3AF),
    textMuted: Color(0xFF6B7280),
    accent: Color(0xFFE2E8F0),
    accentSoft: Color(0x22E2E8F0),
    success: Color(0xFF4ADE80),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
  ),
  StudioPalette(
    id: 'nord_frost',
    name: '北歐冰霜',
    brightness: Brightness.dark,
    workspaceBg: Color(0xFF1F242E),
    chromeBg: Color(0xFF252B36),
    surfaceBg: Color(0xFF2E3440),
    hoverBg: Color(0xFF3B4252),
    border: Color(0x1DE5E9F0),
    borderStrong: Color(0x30E5E9F0),
    textPrimary: Color(0xFFECEFF4),
    textSecondary: Color(0xFFD8DEE9),
    textMuted: Color(0xFF8E99AD),
    accent: Color(0xFF88C0D0),
    accentSoft: Color(0x2988C0D0),
    success: Color(0xFFA3BE8C),
    warning: Color(0xFFEBCB8B),
    danger: Color(0xFFBF616A),
  ),
  StudioPalette(
    id: 'rose_dusk',
    name: '暮色玫瑰',
    brightness: Brightness.dark,
    workspaceBg: Color(0xFF171318),
    chromeBg: Color(0xFF1D181F),
    surfaceBg: Color(0xFF262028),
    hoverBg: Color(0xFF332B36),
    border: Color(0x1AF5D0FE),
    borderStrong: Color(0x2CF5D0FE),
    textPrimary: Color(0xFFFDF4FF),
    textSecondary: Color(0xFFBBA8BE),
    textMuted: Color(0xFF847287),
    accent: Color(0xFFEC4899),
    accentSoft: Color(0x26EC4899),
    success: Color(0xFF34D399),
    warning: Color(0xFFF59E0B),
    danger: Color(0xFFFB7185),
  ),
  StudioPalette(
    id: 'light_studio',
    name: '晨光工作室',
    brightness: Brightness.light,
    workspaceBg: Color(0xFFF8FAFC),
    chromeBg: Color(0xFFF1F5F9),
    surfaceBg: Color(0xFFFFFFFF),
    hoverBg: Color(0xFFE2E8F0),
    border: Color(0x1A0F172A),
    borderStrong: Color(0x2E0F172A),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475569),
    textMuted: Color(0xFF64748B),
    accent: Color(0xFF2563EB),
    accentSoft: Color(0x1A2563EB),
    success: Color(0xFF16A34A),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
  ),
];

/// 依主題 ID 取得對應的 [StudioPalette]，找不到時退回 Dark Studio。
StudioPalette resolveStudioTheme(String id) {
  return kStudioThemes.firstWhere(
    (t) => t.id == id,
    orElse: () => kStudioThemes.first,
  );
}

/// 透過 InheritedWidget 將目前選中的 [StudioPalette] 提供給子元件。
class StudioThemeScope extends InheritedWidget {
  const StudioThemeScope({
    super.key,
    required this.palette,
    required super.child,
  });

  final StudioPalette palette;

  static StudioPalette of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<StudioThemeScope>();
    return scope?.palette ?? kStudioThemes.first;
  }

  @override
  bool updateShouldNotify(StudioThemeScope oldWidget) =>
      palette.id != oldWidget.palette.id;
}

/// 排版與等寬數字樣式輔助工具。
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
    Color? color,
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
    Color? color,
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

/// 依 [StudioPalette] 建立對應的 `ShadThemeData`。
ShadThemeData buildStudioTheme(StudioPalette palette, {String? fontFamily}) {
  final effectiveFontFamily = fontFamily ?? StudioTypography.defaultFontFamily;
  final primaryFg = palette.accent.computeLuminance() > 0.55
      ? const Color(0xFF0F172A)
      : const Color(0xFFFFFFFF);

  final scheme = palette.isLight
      ? ShadZincColorScheme.light(
          background: palette.workspaceBg,
          foreground: palette.textPrimary,
          card: palette.surfaceBg,
          cardForeground: palette.textPrimary,
          popover: palette.surfaceBg,
          popoverForeground: palette.textPrimary,
          primary: palette.accent,
          primaryForeground: primaryFg,
          secondary: palette.hoverBg,
          secondaryForeground: palette.textPrimary,
          muted: palette.chromeBg,
          mutedForeground: palette.textSecondary,
          accent: palette.hoverBg,
          accentForeground: palette.textPrimary,
          destructive: palette.danger,
          destructiveForeground: const Color(0xFFFFFFFF),
          border: palette.border,
          input: palette.borderStrong,
          ring: palette.accent,
          selection: palette.accentSoft,
        )
      : ShadZincColorScheme.dark(
          background: palette.workspaceBg,
          foreground: palette.textPrimary,
          card: palette.surfaceBg,
          cardForeground: palette.textPrimary,
          popover: palette.surfaceBg,
          popoverForeground: palette.textPrimary,
          primary: palette.accent,
          primaryForeground: primaryFg,
          secondary: palette.hoverBg,
          secondaryForeground: palette.textPrimary,
          muted: palette.chromeBg,
          mutedForeground: palette.textSecondary,
          accent: palette.hoverBg,
          accentForeground: palette.textPrimary,
          destructive: palette.danger,
          destructiveForeground: const Color(0xFFFFFFFF),
          border: palette.border,
          input: palette.borderStrong,
          ring: palette.accent,
          selection: palette.accentSoft,
        );

  return ShadThemeData(
    brightness: palette.brightness,
    colorScheme: scheme,
    textTheme: ShadTextTheme(family: effectiveFontFamily),
    radius: BorderRadius.circular(6),
  );
}
