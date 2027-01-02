import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// 介面表面質感模式（搭配全部 15 種暗／亮主題即時切換）。
enum StudioSurfaceStyle {
  standard(id: 'standard', label: '標準', subtitle: '1px 細邊框工作室質感'),
  glass(id: 'glass', label: 'Glassmorphism', subtitle: '毛玻璃透光層次與柔和光暈'),
  neumorphism(
    id: 'neumorphism',
    label: 'Neumorphism / Soft UI',
    subtitle: '柔和雙向浮雕與低對比陰影',
  ),
  clay(id: 'clay', label: 'Claymorphism', subtitle: '圓潤立體陶土與蓬鬆柔光');

  const StudioSurfaceStyle({
    required this.id,
    required this.label,
    required this.subtitle,
  });

  final String id;
  final String label;
  final String subtitle;

  double get cardRadius => switch (this) {
    StudioSurfaceStyle.standard => 6.0,
    StudioSurfaceStyle.glass => 12.0,
    StudioSurfaceStyle.neumorphism => 14.0,
    StudioSurfaceStyle.clay => 20.0,
  };

  double get controlRadius => switch (this) {
    StudioSurfaceStyle.standard => 5.0,
    StudioSurfaceStyle.glass => 8.0,
    StudioSurfaceStyle.neumorphism => 10.0,
    StudioSurfaceStyle.clay => 14.0,
  };

  double get blurSigma => this == StudioSurfaceStyle.glass ? 14.0 : 0.0;

  /// 衍生柔和亮部／暗部色彩，確保 8 暗色與 7 亮色主題皆有清楚立體層次。
  static Color _mix(Color base, Color target, double t) =>
      Color.lerp(base, target, t) ?? base;

  Color panelFill(StudioPalette p, {Color? baseColor, bool subtle = false}) {
    final base = baseColor ?? p.surfaceBg;
    return switch (this) {
      StudioSurfaceStyle.standard => base,
      StudioSurfaceStyle.glass => base.withValues(
        alpha: p.isLight ? (subtle ? 0.56 : 0.68) : (subtle ? 0.50 : 0.62),
      ),
      StudioSurfaceStyle.neumorphism =>
        baseColor ??
            _mix(
              p.workspaceBg,
              p.isLight ? const Color(0xFFFFFFFF) : const Color(0xFF000000),
              p.isLight ? 0.20 : 0.02,
            ),
      StudioSurfaceStyle.clay =>
        baseColor ?? _mix(p.surfaceBg, p.accent, p.isLight ? 0.045 : 0.05),
    };
  }

  /// 主內容面板與卡片樣式（表格容器、設定區塊、預覽卡）。
  BoxDecoration panelDecoration(
    StudioPalette p, {
    Color? baseColor,
    double? radius,
    bool selected = false,
    bool subtle = false,
  }) {
    final r = BorderRadius.circular(radius ?? cardRadius);
    final fill = panelFill(p, baseColor: baseColor, subtle: subtle);

    return switch (this) {
      StudioSurfaceStyle.standard => BoxDecoration(
        color: fill,
        borderRadius: r,
        border: Border.all(
          color: selected ? p.accent : p.border,
          width: selected ? 1.5 : 1,
        ),
      ),
      StudioSurfaceStyle.glass => BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _mix(
              fill,
              const Color(0xFFFFFFFF),
              p.isLight ? 0.35 : 0.10,
            ).withValues(alpha: fill.a),
            fill,
          ],
        ),
        borderRadius: r,
        border: Border.all(
          color: selected
              ? p.accent.withValues(alpha: 0.78)
              : (p.isLight ? const Color(0x99FFFFFF) : const Color(0x2EFFFFFF)),
          width: selected ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: (p.isLight ? p.accent : const Color(0xFF000000)).withValues(
              alpha: p.isLight ? 0.08 : 0.28,
            ),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      StudioSurfaceStyle.neumorphism => BoxDecoration(
        color: fill,
        borderRadius: r,
        border: Border.all(
          color: selected
              ? p.accent.withValues(alpha: 0.65)
              : (p.isLight ? const Color(0x40FFFFFF) : const Color(0x0DFFFFFF)),
          width: selected ? 1.5 : 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: p.isLight
                ? const Color(0xCCFFFFFF)
                : _mix(
                    fill,
                    const Color(0xFFFFFFFF),
                    0.10,
                  ).withValues(alpha: 0.42),
            offset: const Offset(-5, -5),
            blurRadius: 12,
          ),
          BoxShadow(
            color: p.isLight
                ? _mix(
                    p.borderStrong,
                    const Color(0xFF000000),
                    0.12,
                  ).withValues(alpha: 0.22)
                : const Color(0x7A000000),
            offset: const Offset(6, 6),
            blurRadius: 14,
          ),
        ],
      ),
      StudioSurfaceStyle.clay => BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _mix(fill, const Color(0xFFFFFFFF), p.isLight ? 0.48 : 0.14),
            fill,
            _mix(fill, p.accent, p.isLight ? 0.07 : 0.10),
          ],
        ),
        borderRadius: r,
        border: Border.all(
          color: selected
              ? p.accent
              : (p.isLight ? const Color(0xB8FFFFFF) : const Color(0x28FFFFFF)),
          width: selected ? 2.0 : 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: _mix(
              p.accent,
              const Color(0xFF000000),
              p.isLight ? 0.35 : 0.68,
            ).withValues(alpha: p.isLight ? 0.18 : 0.36),
            offset: const Offset(0, 10),
            blurRadius: 20,
            spreadRadius: -2,
          ),
          BoxShadow(
            color: p.isLight
                ? const Color(0xE6FFFFFF)
                : _mix(
                    fill,
                    const Color(0xFFFFFFFF),
                    0.18,
                  ).withValues(alpha: 0.16),
            offset: const Offset(-2, -3),
            blurRadius: 6,
          ),
        ],
      ),
    };
  }

  /// 表格偶／奇列與選取列背景色（避免實色底遮蔽毛玻璃、浮雕或陶土卡片質感）。
  Color rowBackground(
    StudioPalette p, {
    required bool isEven,
    required bool selected,
  }) {
    if (selected) {
      return this == StudioSurfaceStyle.glass
          ? p.accent.withValues(alpha: p.isLight ? 0.16 : 0.24)
          : p.accentSoft;
    }
    return switch (this) {
      StudioSurfaceStyle.standard => isEven ? p.workspaceBg : p.chromeBg,
      StudioSurfaceStyle.glass =>
        isEven
            ? const Color(0x00000000)
            : (p.isLight ? const Color(0x14000000) : const Color(0x0BFFFFFF)),
      StudioSurfaceStyle.neumorphism =>
        isEven
            ? const Color(0x00000000)
            : (p.isLight ? const Color(0x08000000) : const Color(0x08FFFFFF)),
      StudioSurfaceStyle.clay =>
        isEven
            ? const Color(0x00000000)
            : (p.isLight
                  ? p.accent.withValues(alpha: 0.035)
                  : const Color(0x0AFFFFFF)),
    };
  }

  /// 頂列／側欄／底列與工具頁標題列／控制條樣式。
  BoxDecoration chromeDecoration(
    StudioPalette p, {
    bool top = false,
    bool bottom = false,
    bool right = false,
  }) {
    final borderColor = switch (this) {
      StudioSurfaceStyle.standard => p.border,
      StudioSurfaceStyle.glass =>
        p.isLight ? const Color(0x80FFFFFF) : const Color(0x24FFFFFF),
      StudioSurfaceStyle.neumorphism =>
        p.isLight ? const Color(0x14000000) : const Color(0x14FFFFFF),
      StudioSurfaceStyle.clay =>
        p.isLight ? const Color(0x66FFFFFF) : const Color(0x1AFFFFFF),
    };
    final color = switch (this) {
      StudioSurfaceStyle.standard => p.chromeBg,
      StudioSurfaceStyle.glass => p.chromeBg.withValues(
        alpha: p.isLight ? 0.56 : 0.54,
      ),
      StudioSurfaceStyle.neumorphism => _mix(p.workspaceBg, p.chromeBg, 0.55),
      StudioSurfaceStyle.clay => _mix(
        p.chromeBg,
        p.accent,
        p.isLight ? 0.03 : 0.04,
      ),
    };
    return BoxDecoration(
      color: color,
      border: Border(
        top: top ? BorderSide(color: borderColor, width: 1) : BorderSide.none,
        bottom: bottom
            ? BorderSide(color: borderColor, width: 1)
            : BorderSide.none,
        right: right
            ? BorderSide(color: borderColor, width: 1)
            : BorderSide.none,
      ),
      boxShadow: switch (this) {
        StudioSurfaceStyle.neumorphism when right => [
          BoxShadow(
            color: p.isLight
                ? const Color(0x18000000)
                : const Color(0x45000000),
            offset: const Offset(4, 0),
            blurRadius: 10,
          ),
        ],
        StudioSurfaceStyle.clay when right => [
          BoxShadow(
            color: p.accent.withValues(alpha: p.isLight ? 0.08 : 0.14),
            offset: const Offset(4, 0),
            blurRadius: 14,
          ),
        ],
        _ => null,
      },
    );
  }

  /// 小型按鈕／晶片／側欄選中項裝飾。
  BoxDecoration chipDecoration(
    StudioPalette p, {
    required bool selected,
    Color? baseColor,
    double? radius,
  }) {
    final r = BorderRadius.circular(radius ?? controlRadius);
    final fill = selected
        ? (this == StudioSurfaceStyle.clay
              ? _mix(p.accentSoft, p.surfaceBg, 0.35)
              : p.accentSoft)
        : panelFill(p, baseColor: baseColor ?? p.chromeBg, subtle: true);
    return switch (this) {
      StudioSurfaceStyle.standard => BoxDecoration(
        color: fill,
        borderRadius: r,
        border: Border.all(color: selected ? p.accent : p.border, width: 1),
      ),
      StudioSurfaceStyle.glass => BoxDecoration(
        color: selected
            ? p.accent.withValues(alpha: p.isLight ? 0.16 : 0.24)
            : fill,
        borderRadius: r,
        border: Border.all(
          color: selected
              ? p.accent.withValues(alpha: 0.65)
              : (p.isLight ? const Color(0x88FFFFFF) : const Color(0x22FFFFFF)),
          width: 1,
        ),
      ),
      StudioSurfaceStyle.neumorphism => BoxDecoration(
        color: selected ? _mix(p.workspaceBg, p.accent, 0.14) : fill,
        borderRadius: r,
        border: Border.all(
          color: selected
              ? p.accent.withValues(alpha: 0.40)
              : const Color(0x00000000),
          width: 1,
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: p.isLight
                      ? const Color(0xCCFFFFFF)
                      : _mix(
                          p.workspaceBg,
                          const Color(0xFFFFFFFF),
                          0.08,
                        ).withValues(alpha: 0.35),
                  offset: const Offset(-2.5, -2.5),
                  blurRadius: 6,
                ),
                BoxShadow(
                  color: p.isLight
                      ? const Color(0x26000000)
                      : const Color(0x66000000),
                  offset: const Offset(3, 3),
                  blurRadius: 7,
                ),
              ]
            : null,
      ),
      StudioSurfaceStyle.clay => BoxDecoration(
        gradient: selected
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  p.accent.withValues(alpha: p.isLight ? 0.22 : 0.34),
                  p.accent.withValues(alpha: p.isLight ? 0.12 : 0.20),
                ],
              )
            : null,
        color: selected ? null : fill,
        borderRadius: r,
        border: Border.all(
          color: selected
              ? p.accent.withValues(alpha: 0.65)
              : (p.isLight ? const Color(0x99FFFFFF) : const Color(0x20FFFFFF)),
          width: selected ? 1.4 : 1,
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: p.accent.withValues(alpha: p.isLight ? 0.22 : 0.30),
                  offset: const Offset(0, 4),
                  blurRadius: 10,
                ),
              ]
            : null,
      ),
    };
  }
}

/// 依質感 ID 解析 [StudioSurfaceStyle]，未知值安全回退至 `standard`。
StudioSurfaceStyle resolveStudioSurfaceStyle(String id) {
  return StudioSurfaceStyle.values.firstWhere(
    (s) => s.id == id,
    orElse: () => StudioSurfaceStyle.standard,
  );
}

/// 單一介面主題色彩組合。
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

/// 內建 15 種主題預設（8 暗色 / 7 亮色）。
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
  StudioPalette(
    id: 'paper_warm',
    name: '暖紙米白',
    brightness: Brightness.light,
    workspaceBg: Color(0xFFFAF7F2),
    chromeBg: Color(0xFFF2ECE3),
    surfaceBg: Color(0xFFFFFDF9),
    hoverBg: Color(0xFFE8DFD3),
    border: Color(0x1A3E2F1E),
    borderStrong: Color(0x2E3E2F1E),
    textPrimary: Color(0xFF2C2218),
    textSecondary: Color(0xFF6B5846),
    textMuted: Color(0xFF8C7966),
    accent: Color(0xFFC2642C),
    accentSoft: Color(0x1AC2642C),
    success: Color(0xFF15803D),
    warning: Color(0xFFB45309),
    danger: Color(0xFFDC2626),
  ),
  StudioPalette(
    id: 'sage_mist',
    name: '鼠尾草霧',
    brightness: Brightness.light,
    workspaceBg: Color(0xFFF4F8F5),
    chromeBg: Color(0xFFE9F1EC),
    surfaceBg: Color(0xFFFCFDFC),
    hoverBg: Color(0xFFDCE7E0),
    border: Color(0x1A1E3A2F),
    borderStrong: Color(0x2E1E3A2F),
    textPrimary: Color(0xFF172B23),
    textSecondary: Color(0xFF4A6359),
    textMuted: Color(0xFF6E857B),
    accent: Color(0xFF2F855A),
    accentSoft: Color(0x1A2F855A),
    success: Color(0xFF15803D),
    warning: Color(0xFFB45309),
    danger: Color(0xFFC53030),
  ),
  StudioPalette(
    id: 'sky_breeze',
    name: '晴空微風',
    brightness: Brightness.light,
    workspaceBg: Color(0xFFF2F8FD),
    chromeBg: Color(0xFFE6F0FA),
    surfaceBg: Color(0xFFFFFFFF),
    hoverBg: Color(0xFFD6E6F6),
    border: Color(0x1A0C4A6E),
    borderStrong: Color(0x2E0C4A6E),
    textPrimary: Color(0xFF0F2940),
    textSecondary: Color(0xFF45627D),
    textMuted: Color(0xFF6B859D),
    accent: Color(0xFF0284C7),
    accentSoft: Color(0x1A0284C7),
    success: Color(0xFF15803D),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
  ),
  StudioPalette(
    id: 'lavender_milk',
    name: '薰衣草牛奶',
    brightness: Brightness.light,
    workspaceBg: Color(0xFFF7F5FC),
    chromeBg: Color(0xFFEEEAF7),
    surfaceBg: Color(0xFFFFFFFF),
    hoverBg: Color(0xFFE2DBF2),
    border: Color(0x1A3B2861),
    borderStrong: Color(0x2E3B2861),
    textPrimary: Color(0xFF241A3B),
    textSecondary: Color(0xFF5D507A),
    textMuted: Color(0xFF81749C),
    accent: Color(0xFF7C3AED),
    accentSoft: Color(0x1A7C3AED),
    success: Color(0xFF16A34A),
    warning: Color(0xFFD97706),
    danger: Color(0xFFE11D48),
  ),
  StudioPalette(
    id: 'peach_cream',
    name: '蜜桃奶霜',
    brightness: Brightness.light,
    workspaceBg: Color(0xFFFFF6F2),
    chromeBg: Color(0xFFFAECE6),
    surfaceBg: Color(0xFFFFFCFA),
    hoverBg: Color(0xFFF2DCD3),
    border: Color(0x1A5C2C1E),
    borderStrong: Color(0x2E5C2C1E),
    textPrimary: Color(0xFF361D17),
    textSecondary: Color(0xFF7A5349),
    textMuted: Color(0xFF9C766C),
    accent: Color(0xFFEA580C),
    accentSoft: Color(0x1AEA580C),
    success: Color(0xFF15803D),
    warning: Color(0xFFB45309),
    danger: Color(0xFFDC2626),
  ),
  StudioPalette(
    id: 'mint_cloud',
    name: '薄荷雲朵',
    brightness: Brightness.light,
    workspaceBg: Color(0xFFF1FAF9),
    chromeBg: Color(0xFFE3F4F2),
    surfaceBg: Color(0xFFFFFFFF),
    hoverBg: Color(0xFFD0EAE7),
    border: Color(0x1A134E4A),
    borderStrong: Color(0x2E134E4A),
    textPrimary: Color(0xFF112F2E),
    textSecondary: Color(0xFF3F6A67),
    textMuted: Color(0xFF668E8B),
    accent: Color(0xFF0D9488),
    accentSoft: Color(0x1A0D9488),
    success: Color(0xFF15803D),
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

/// 透過 InheritedWidget 將目前選中的 [StudioPalette] 與 [StudioSurfaceStyle] 提供給子元件。
class StudioThemeScope extends InheritedWidget {
  const StudioThemeScope({
    super.key,
    required this.palette,
    this.surfaceStyle = StudioSurfaceStyle.standard,
    required super.child,
  });

  final StudioPalette palette;
  final StudioSurfaceStyle surfaceStyle;

  static StudioPalette of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<StudioThemeScope>();
    return scope?.palette ?? kStudioThemes.first;
  }

  static StudioSurfaceStyle styleOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<StudioThemeScope>();
    return scope?.surfaceStyle ?? StudioSurfaceStyle.standard;
  }

  @override
  bool updateShouldNotify(StudioThemeScope oldWidget) =>
      palette.id != oldWidget.palette.id ||
      surfaceStyle != oldWidget.surfaceStyle;
}

/// 依目前質感模式繪製面板容器（僅 `glass` 模式啟用 `BackdropFilter` 模糊，避免其餘模式額外開銷）。
class StudioSurfacePanel extends StatelessWidget {
  const StudioSurfacePanel({
    super.key,
    required this.child,
    this.padding,
    this.baseColor,
    this.radius,
    this.selected = false,
    this.subtle = false,
    this.styleOverride,
    this.paletteOverride,
    this.clipContent = true,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? baseColor;
  final double? radius;
  final bool selected;
  final bool subtle;
  final StudioSurfaceStyle? styleOverride;
  final StudioPalette? paletteOverride;
  final bool clipContent;

  @override
  Widget build(BuildContext context) {
    final palette = paletteOverride ?? StudioThemeScope.of(context);
    final style = styleOverride ?? StudioThemeScope.styleOf(context);
    final r = radius ?? style.cardRadius;
    final decoration = style.panelDecoration(
      palette,
      baseColor: baseColor,
      radius: r,
      selected: selected,
      subtle: subtle,
    );

    Widget inner = Container(
      padding: padding,
      decoration: decoration,
      clipBehavior: clipContent ? Clip.antiAlias : Clip.none,
      child: child,
    );

    if (style.blurSigma > 0) {
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(r),
          boxShadow: decoration.boxShadow,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(r),
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: style.blurSigma,
              sigmaY: style.blurSigma,
            ),
            child: Container(
              padding: padding,
              decoration: decoration.copyWith(boxShadow: const <BoxShadow>[]),
              clipBehavior: clipContent ? Clip.antiAlias : Clip.none,
              child: child,
            ),
          ),
        ),
      );
    }

    return inner;
  }
}

/// 頂列／側欄／底列與工具頁控制條共用外殼（`glass` 模式下自動套用毛玻璃模糊）。
class StudioChromeSurface extends StatelessWidget {
  const StudioChromeSurface({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.padding,
    this.top = false,
    this.bottom = false,
    this.right = false,
  });

  final Widget child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final bool top;
  final bool bottom;
  final bool right;

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    final style = StudioThemeScope.styleOf(context);
    final box = Container(
      width: width,
      height: height,
      padding: padding,
      decoration: style.chromeDecoration(
        palette,
        top: top,
        bottom: bottom,
        right: right,
      ),
      child: child,
    );
    if (style.blurSigma > 0) {
      return ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: style.blurSigma,
            sigmaY: style.blurSigma,
          ),
          child: box,
        ),
      );
    }
    return box;
  }
}

/// 依質感模式渲染主視窗底層背景：
/// - `standard`：純淨 `workspaceBg`
/// - `glass`：柔和多點環境光暈供毛玻璃折射
/// - `neumorphism`：一致霧面基底以突顯雙向浮雕陰影
/// - `clay`：微幅主題色漸層底布襯托圓潤立體卡片
class StudioAmbientBackdrop extends StatelessWidget {
  const StudioAmbientBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = StudioThemeScope.of(context);
    final style = StudioThemeScope.styleOf(context);

    if (style == StudioSurfaceStyle.standard) {
      return ColoredBox(color: palette.workspaceBg, child: child);
    }

    if (style == StudioSurfaceStyle.neumorphism) {
      final base =
          Color.lerp(
            palette.workspaceBg,
            palette.chromeBg,
            palette.isLight ? 0.55 : 0.35,
          ) ??
          palette.workspaceBg;
      return ColoredBox(color: base, child: child);
    }

    if (style == StudioSurfaceStyle.clay) {
      final top =
          Color.lerp(
            palette.workspaceBg,
            palette.accent,
            palette.isLight ? 0.08 : 0.12,
          ) ??
          palette.workspaceBg;
      final bottom =
          Color.lerp(
            palette.chromeBg,
            palette.accent,
            palette.isLight ? 0.04 : 0.06,
          ) ??
          palette.chromeBg;
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [top, palette.workspaceBg, bottom],
          ),
        ),
        child: child,
      );
    }

    // glass：低調雙光點背景，讓半透明毛玻璃側欄、卡片與底列展現真實透光層次。
    final glowA = palette.accent.withValues(
      alpha: palette.isLight ? 0.18 : 0.24,
    );
    final glowB =
        (Color.lerp(palette.accent, palette.success, 0.55) ?? palette.accent)
            .withValues(alpha: palette.isLight ? 0.14 : 0.16);
    final glowC =
        (Color.lerp(palette.accent, palette.warning, 0.45) ?? palette.accent)
            .withValues(alpha: palette.isLight ? 0.10 : 0.12);

    return ColoredBox(
      color: palette.workspaceBg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.78, -0.72),
                  radius: 0.95,
                  colors: [glowA, const Color(0x00000000)],
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.82, 0.78),
                  radius: 0.90,
                  colors: [glowB, const Color(0x00000000)],
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.55, -0.65),
                  radius: 0.72,
                  colors: [glowC, const Color(0x00000000)],
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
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

/// 依 [StudioPalette] 與 [StudioSurfaceStyle] 建立對應的 `ShadThemeData`。
ShadThemeData buildStudioTheme(
  StudioPalette palette, {
  StudioSurfaceStyle surfaceStyle = StudioSurfaceStyle.standard,
  String? fontFamily,
}) {
  final effectiveFontFamily = fontFamily ?? StudioTypography.defaultFontFamily;
  final primaryFg = palette.accent.computeLuminance() > 0.55
      ? const Color(0xFF0F172A)
      : const Color(0xFFFFFFFF);
  final radius = switch (surfaceStyle) {
    StudioSurfaceStyle.standard => 6.0,
    StudioSurfaceStyle.glass => 10.0,
    StudioSurfaceStyle.neumorphism => 11.0,
    StudioSurfaceStyle.clay => 14.0,
  };
  final cardBg = surfaceStyle.panelFill(palette);

  final scheme = palette.isLight
      ? ShadZincColorScheme.light(
          background: palette.workspaceBg,
          foreground: palette.textPrimary,
          card: cardBg,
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
          card: cardBg,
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
    radius: BorderRadius.circular(radius),
  );
}
