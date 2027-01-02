import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/theme.dart';

/// 左側選單可折疊分組標題列。
class SidebarGroupHeader extends StatefulWidget {
  const SidebarGroupHeader({
    super.key,
    required this.palette,
    required this.title,
    required this.expanded,
    required this.onToggle,
  });

  final StudioPalette palette;
  final String title;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  State<SidebarGroupHeader> createState() => _SidebarGroupHeaderState();
}

class _SidebarGroupHeaderState extends State<SidebarGroupHeader> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onToggle,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          child: Row(
            children: [
              AnimatedRotation(
                turns: widget.expanded ? 0.25 : 0.0,
                duration: const Duration(milliseconds: 150),
                curve: Curves.easeOutCubic,
                child: Icon(
                  LucideIcons.chevronRight,
                  size: 12,
                  color: _hovered
                      ? widget.palette.textSecondary
                      : widget.palette.textMuted,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  widget.title,
                  style: TextStyle(
                    fontFamily: StudioTypography.defaultFontFamily,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: _hovered
                        ? widget.palette.textSecondary
                        : widget.palette.textMuted,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 左側選單項目：
/// - 選中時前方顯示高對比 `accent` 小色條，並與淡化選中底色（`accentSoft` + 細邊框）層次分明。
/// - 滑鼠滑過時底色淡入、圖示與文字微微右移 3px，並浮現較短的半透明小色條預覽。
/// - 支援待處理檔案數徽章與執行中脈動小圓點。
class SidebarNavItem extends StatefulWidget {
  const SidebarNavItem({
    super.key,
    required this.palette,
    required this.icon,
    required this.label,
    required this.selected,
    this.itemCount = 0,
    this.isRunning = false,
    this.disabled = false,
    this.badgeText,
    this.badgeColor,
    this.onTap,
  });

  final StudioPalette palette;
  final IconData icon;
  final String label;
  final bool selected;
  final int itemCount;
  final bool isRunning;
  final bool disabled;
  final String? badgeText;
  final Color? badgeColor;
  final VoidCallback? onTap;

  @override
  State<SidebarNavItem> createState() => _SidebarNavItemState();
}

class _SidebarNavItemState extends State<SidebarNavItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final style = StudioThemeScope.styleOf(context);
    final active = widget.selected;
    final hovered = _hovered && !widget.disabled;

    // 色條與選中底色刻意分層：色條採飽和 accent，底色採淡化 accentSoft + 淡邊框或浮雕/陶土陰影。
    final activeDecoration = style.chipDecoration(
      p,
      selected: true,
      radius: style.controlRadius + 1,
    );
    final bgColor = active
        ? activeDecoration.color
        : (hovered
              ? (style == StudioSurfaceStyle.glass
                    ? p.hoverBg.withValues(alpha: 0.45)
                    : p.hoverBg)
              : const Color(0x00000000));
    final borderColor = active
        ? p.accent.withValues(
            alpha: style == StudioSurfaceStyle.clay ? 0.55 : 0.30,
          )
        : (hovered ? p.border : const Color(0x00000000));
    final barHeight = active ? 22.0 : (hovered ? 12.0 : 0.0);
    final barColor = active
        ? p.accent
        : (hovered
              ? p.accent.withValues(alpha: 0.55)
              : const Color(0x00000000));
    final contentShift = (!active && hovered) ? 3.0 : 0.0;

    return GestureDetector(
      onTap: widget.disabled ? null : widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: MouseRegion(
        cursor: widget.disabled
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          height: 36,
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1.5),
          decoration: BoxDecoration(
            color: active ? bgColor : bgColor,
            gradient: active ? activeDecoration.gradient : null,
            borderRadius: BorderRadius.circular(style.controlRadius + 1),
            border: Border.all(
              color: borderColor,
              width: (active && style == StudioSurfaceStyle.clay) ? 1.2 : 1,
            ),
            boxShadow: active ? activeDecoration.boxShadow : null,
          ),
          child: Row(
            children: [
              const SizedBox(width: 2),
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                curve: Curves.easeOutCubic,
                width: 3.5,
                height: barHeight,
                decoration: BoxDecoration(
                  color: barColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              AnimatedPadding(
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOutCubic,
                padding: EdgeInsets.only(left: 8.5 + contentShift),
                child: Icon(
                  widget.icon,
                  size: 15,
                  color: widget.disabled
                      ? p.textMuted
                      : ((active || hovered) ? p.accent : p.textSecondary),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: StudioTypography.defaultFontFamily,
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    color: widget.disabled
                        ? p.textMuted
                        : ((active || hovered)
                              ? p.textPrimary
                              : p.textSecondary),
                  ),
                ),
              ),
              if (widget.isRunning) ...[
                _PulsingStatusDot(color: p.accent),
                const SizedBox(width: 6),
              ],
              if (widget.badgeText != null)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: p.surfaceBg,
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(
                      color: widget.badgeColor ?? p.border,
                      width: 1,
                    ),
                  ),
                  child: Text(
                    widget.badgeText!,
                    style: TextStyle(
                      fontFamily: StudioTypography.defaultFontFamily,
                      fontSize: 10,
                      color: widget.badgeColor ?? p.textMuted,
                    ),
                  ),
                )
              else if (widget.itemCount > 0)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5.5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: active
                        ? p.accent.withValues(alpha: 0.16)
                        : p.surfaceBg,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: active
                          ? p.accent.withValues(alpha: 0.35)
                          : p.border,
                      width: 1,
                    ),
                  ),
                  child: Text(
                    '${widget.itemCount}',
                    style: StudioTypography.tabular(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: active ? p.accent : p.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PulsingStatusDot extends StatefulWidget {
  const _PulsingStatusDot({required this.color});

  final Color color;

  @override
  State<_PulsingStatusDot> createState() => _PulsingStatusDotState();
}

class _PulsingStatusDotState extends State<_PulsingStatusDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(
        begin: 0.3,
        end: 1.0,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut)),
      child: Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
      ),
    );
  }
}
