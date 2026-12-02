import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_theme.dart';
import 'liquid_glass.dart';
import 'widgets.dart';

class NavDestination {
  const NavDestination({required this.icon, required this.label});

  final IconData icon;
  final String label;
}

/// Хөвөгч шилэн навигацийн өндөр (margin-тай) — дэлгэцүүд доод padding-даа
/// үүнийг нэмж агуулгыг нав дарахаас сэргийлнэ.
abstract class NavMetrics {
  static const barHeight = 64.0;
  static const bottomGap = 8.0;

  /// Өргөн дэлгэцийн дээд навын өндөр (SafeArea-гүй) — агуулга дээд padding-д нэмнэ.
  static const topHeight = 84.0;

  static double bottomInset(BuildContext context) =>
      barHeight + bottomGap + 16 + MediaQuery.paddingOf(context).bottom;
}

/// iOS 26 "Liquid Glass" материал — blur (sigma 24) + saturation 1.7, маш
/// тунгалаг дүүргэлт, specular хүрээ, дээд 40%-ийн дотоод highlight, зөөлөн
/// сүүдэр. Зөвхөн хөвөгч chrome-д хэрэглэнэ (DESIGN.md "Liquid Glass Rule").
class _Glass extends StatelessWidget {
  const _Glass({required this.radius, required this.child});

  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark;
    final fill = dark
        ? AppColors.surface.withValues(alpha: 0.42)
        : Colors.white.withValues(alpha: 0.55);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.35 : 0.12),
            blurRadius: 30,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: liquidGlassFilter(),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(radius),
            ),
            child: Stack(
              children: [
                const Positioned.fill(child: GlassTopHighlight()),
                child,
                // Specular хүрээ
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                        painter: GlassRimPainter(radius: radius, dark: dark)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Шилэн капсул доторх таб мөр: идэвхтэй таб дотор цайвар шилэн pill пүршин
/// (spring) хөдөлгөөнээр гулсана. [horizontal] үед icon+шошго нэг мөрөнд
/// (өргөн дэлгэцийн дээд нав), үгүй бол icon дээр, шошго доор (доод нав).
///
/// Удаан дарж барьвал pill "өргөгдөж" (scale 1.12, гэрэлтэж), хуруугаар
/// чирэхэд дагаж, суллахад доорх таб сонгогдоно (iOS 26 Liquid Glass).
class _GlassTabs extends StatefulWidget {
  const _GlassTabs({
    required this.destinations,
    required this.currentIndex,
    required this.onSelected,
    required this.radius,
    this.horizontal = false,
  });

  final List<NavDestination> destinations;
  final int currentIndex;
  final ValueChanged<int> onSelected;
  final double radius;
  final bool horizontal;

  @override
  State<_GlassTabs> createState() => _GlassTabsState();
}

class _GlassTabsState extends State<_GlassTabs> with TickerProviderStateMixin {
  static const _spring =
      SpringDescription(mass: 1, stiffness: 320, damping: 26);
  static const _inset = 6.0;
  static const _holdDelay = Duration(milliseconds: 150);

  late final AnimationController _pos = AnimationController.unbounded(
      vsync: this, value: widget.currentIndex.toDouble());

  /// 0 = амарт, 1 = өргөгдсөн (дарж барьсан).
  late final AnimationController _lift =
      AnimationController.unbounded(vsync: this, value: 0);

  bool _dragging = false;
  int _hover = 0;
  double _w = 1;

  @override
  void didUpdateWidget(covariant _GlassTabs old) {
    super.didUpdateWidget(old);
    if (old.currentIndex != widget.currentIndex && !_dragging) {
      _moveTo(widget.currentIndex.toDouble());
    }
  }

  @override
  void dispose() {
    _pos.dispose();
    _lift.dispose();
    super.dispose();
  }

  void _moveTo(double target) {
    if (reducedMotion(context)) {
      _pos.stop();
      _pos.value = target;
    } else {
      _pos.animateWith(
          SpringSimulation(_spring, _pos.value, target, _pos.velocity));
    }
  }

  void _setLift(double target) {
    if (reducedMotion(context)) {
      _lift.stop();
      _lift.value = 0;
      return;
    }
    _lift.animateWith(
        SpringSimulation(_spring, _lift.value, target, _lift.velocity));
  }

  double _posFor(double dx) => ((dx - _inset) / _w - 0.5)
      .clamp(0.0, (widget.destinations.length - 1).toDouble());

  void _onHoldStart(LongPressStartDetails d) {
    HapticFeedback.selectionClick();
    setState(() {
      _dragging = true;
      _hover = _pos.value.round();
    });
    _setLift(1);
    _follow(d.localPosition.dx);
  }

  void _follow(double dx) {
    final p = _posFor(dx);
    _pos.stop();
    _pos.value = p;
    final idx = p.round();
    if (idx != _hover) {
      HapticFeedback.selectionClick();
      setState(() => _hover = idx);
    }
  }

  void _onHoldEnd() {
    if (!_dragging) return;
    final idx = _pos.value.round();
    setState(() => _dragging = false);
    _setLift(0);
    _moveTo(idx.toDouble());
    if (idx != widget.currentIndex) widget.onSelected(idx);
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.destinations.length;
    final dark = AppColors.isDark;
    final still = reducedMotion(context);
    final visualIndex = _dragging ? _hover : widget.currentIndex;
    final pillRadius = widget.radius - _inset;
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: {
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(duration: _holdDelay),
          (r) {
            r.onLongPressStart = _onHoldStart;
            r.onLongPressMoveUpdate = (d) => _follow(d.localPosition.dx);
            r.onLongPressEnd = (_) => _onHoldEnd();
            r.onLongPressCancel = _onHoldEnd;
          },
        ),
      },
      child: SizedBox(
        height: widget.horizontal ? 52 : NavMetrics.barHeight,
        width: widget.horizontal ? count * 150.0 + _inset * 2 : null,
        child: LayoutBuilder(
          builder: (context, box) {
            final w = (box.maxWidth - _inset * 2) / count;
            _w = w;
            return Stack(
              children: [
                // Барьж байхад капсулын дүүргэлт бага зэрэг гэрэлтэнэ (+8%).
                if (!still)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _lift,
                        builder: (context, _) => ColoredBox(
                          color: Colors.white.withValues(
                              alpha: 0.08 * _lift.value.clamp(0.0, 1.0)),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(_inset),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AnimatedBuilder(
                        animation: Listenable.merge([_pos, _lift]),
                        builder: (context, _) {
                          final l = still ? 0.0 : _lift.value;
                          final lc = l.clamp(0.0, 1.0);
                          final fillAlpha = dark
                              ? 0.10 + (0.19 - 0.10) * lc
                              : 0.06 + (0.12 - 0.06) * lc;
                          final base = dark ? AppColors.ink : Colors.black;
                          return Positioned(
                            left: _pos.value * w,
                            top: 0,
                            bottom: 0,
                            width: w,
                            child: Transform.scale(
                              scale: 1 + 0.12 * l,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: base.withValues(alpha: fillAlpha),
                                  borderRadius:
                                      BorderRadius.circular(pillRadius),
                                  boxShadow: lc > 0
                                      ? [
                                          BoxShadow(
                                            color: Colors.white
                                                .withValues(alpha: 0.10 * lc),
                                            blurRadius: 18,
                                          ),
                                        ]
                                      : null,
                                ),
                                child: CustomPaint(
                                  painter: GlassRimPainter(
                                    radius: pillRadius,
                                    dark: dark,
                                    strength: 0.7 + 0.6 * lc,
                                    width: 0.75,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      Row(
                        children: [
                          for (var i = 0; i < count; i++)
                            Expanded(
                              child: _NavItem(
                                destination: widget.destinations[i],
                                selected: i == widget.currentIndex,
                                highlighted: i == visualIndex,
                                lifted: _dragging && !still && i == _hover,
                                horizontal: widget.horizontal,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  widget.onSelected(i);
                                },
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Доод навигаци — Apple Music (iOS 26) маягийн хөвөгч шилэн капсул.
/// Өргөн: хажуу тал 16, доод = safe area + 8.
///
/// [collapsed] үед (агуулгыг доош гүйлгэхэд) зүүн доод буланд зөвхөн идэвхтэй
/// табын icon-той жижиг капсул болж хураагдана; дарвал [onExpand] дуудагдана.
class AppNavBar extends StatefulWidget {
  const AppNavBar({
    super.key,
    required this.destinations,
    required this.currentIndex,
    required this.onSelected,
    this.collapsed = false,
    this.onExpand,
  });

  final List<NavDestination> destinations;
  final int currentIndex;
  final ValueChanged<int> onSelected;
  final bool collapsed;
  final VoidCallback? onExpand;

  @override
  State<AppNavBar> createState() => _AppNavBarState();
}

class _AppNavBarState extends State<AppNavBar>
    with SingleTickerProviderStateMixin {
  static const _collapsedWidth = 56.0;
  static const _collapsedHeight = 48.0;

  /// 0 = бүтэн капсул, 1 = хураагдсан.
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 350),
    value: widget.collapsed ? 1 : 0,
  );

  @override
  void didUpdateWidget(covariant AppNavBar old) {
    super.didUpdateWidget(old);
    if (old.collapsed != widget.collapsed) {
      final target = widget.collapsed ? 1.0 : 0.0;
      if (reducedMotion(context)) {
        _c.value = target;
      } else {
        _c.animateTo(target, curve: Curves.easeOutCubic);
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomSafe = MediaQuery.paddingOf(context).bottom;
    // Слотын өндөр тогтмол — хураагдахад агуулгын padding үсрэхгүй.
    return SizedBox(
      height: NavMetrics.barHeight + NavMetrics.bottomGap + bottomSafe,
      child: Padding(
        padding:
            EdgeInsets.fromLTRB(16, 0, 16, NavMetrics.bottomGap + bottomSafe),
        child: LayoutBuilder(
          builder: (context, box) {
            final full = math.min(box.maxWidth, 480.0);
            return AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                final t = _c.value;
                final width = full + (_collapsedWidth - full) * t;
                final height = NavMetrics.barHeight +
                    (_collapsedHeight - NavMetrics.barHeight) * t;
                final left = (box.maxWidth - full) / 2 * (1 - t);
                final radius = 32 - 8 * t;
                final dest = widget.destinations[widget.currentIndex];
                // Бусад icon/шошго эхэлж бүдгэрч, жижиг icon дараа нь орж ирнэ.
                final fullOpacity = (1 - t * 1.6).clamp(0.0, 1.0);
                final miniOpacity = ((t - 0.4) / 0.6).clamp(0.0, 1.0);
                return Align(
                  alignment: Alignment.bottomLeft,
                  child: Padding(
                    padding: EdgeInsets.only(left: left),
                    child: SizedBox(
                      width: width,
                      height: height,
                      child: _Glass(
                        radius: radius,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (fullOpacity > 0)
                              IgnorePointer(
                                ignoring: widget.collapsed,
                                child: Opacity(
                                  opacity: fullOpacity,
                                  child: Transform.scale(
                                    alignment: Alignment.centerLeft,
                                    scale: 1 - 0.12 * t,
                                    child: OverflowBox(
                                      alignment: Alignment.centerLeft,
                                      minWidth: full,
                                      maxWidth: full,
                                      minHeight: NavMetrics.barHeight,
                                      maxHeight: NavMetrics.barHeight,
                                      child: _GlassTabs(
                                        destinations: widget.destinations,
                                        currentIndex: widget.currentIndex,
                                        onSelected: widget.onSelected,
                                        radius: 32,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            if (miniOpacity > 0)
                              Opacity(
                                opacity: miniOpacity,
                                child: Semantics(
                                  button: true,
                                  label: dest.label,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: widget.collapsed
                                        ? () {
                                            HapticFeedback.selectionClick();
                                            widget.onExpand?.call();
                                          }
                                        : null,
                                    child: Center(
                                      child: Transform.scale(
                                        scale: 0.8 + 0.2 * t,
                                        child: Icon(dest.icon,
                                            size: 24, color: AppColors.accent),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.destination,
    required this.selected,
    required this.highlighted,
    required this.lifted,
    required this.horizontal,
    required this.onTap,
  });

  final NavDestination destination;

  /// Семантик (жинхэнэ сонгогдсон таб).
  final bool selected;

  /// Харагдах accent өнгө — чирж байхад pill-ийн доорх таб.
  final bool highlighted;

  /// Pill өргөгдсөн үед icon 1.1 болж томорно.
  final bool lifted;
  final bool horizontal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Идэвхгүй = үндсэн текстийн ~85%, идэвхтэй = accent.
    final color =
        highlighted ? AppColors.accent : AppColors.ink.withValues(alpha: 0.85);
    final icon = AnimatedScale(
      scale: lifted ? 1.1 : 1,
      duration: AppMotion.fast,
      curve: Curves.easeOutBack,
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: color),
        duration: AppMotion.fast,
        builder: (context, c, _) =>
            Icon(destination.icon, size: horizontal ? 20 : 24, color: c),
      ),
    );
    final labelText = AnimatedDefaultTextStyle(
      duration: AppMotion.fast,
      style: TextStyle(
        fontSize: horizontal ? 14 : 11,
        fontWeight: FontWeight.w600,
        color: color,
      ),
      child: Text(destination.label, maxLines: 1),
    );
    // Нарийн дэлгэц (5 таб) дээр урт шошго багтахгүй бол жижигрүүлнэ.
    final label = horizontal
        ? labelText
        : FittedBox(fit: BoxFit.scaleDown, child: labelText);
    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: horizontal
              ? FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    icon,
                    const SizedBox(width: 6),
                    label,
                  ]),
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [icon, const SizedBox(height: 2), label],
                ),
        ),
      ),
    );
  }
}

/// Таб солигдоход агуулгыг зөөлөн оруулж ирнэ.
///
/// IndexedStack-ийг орлуулахгүй, зөвхөн дээрээс нь тунгалаг байдал/шилжилт
/// нэмнэ — тиймээс салбар бүрийн scroll болон төлөв хэвээр хадгалагдана.
class AnimatedShellBody extends StatefulWidget {
  const AnimatedShellBody({
    super.key,
    required this.index,
    required this.child,
  });

  final int index;
  final Widget child;

  @override
  State<AnimatedShellBody> createState() => _AnimatedShellBodyState();
}

class _AnimatedShellBodyState extends State<AnimatedShellBody>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: AppMotion.base,
    value: 1,
  );

  /// Урагш шилжвэл баруунаас, ухарвал зүүнээс орж ирнэ.
  double _direction = 1;

  @override
  void didUpdateWidget(covariant AnimatedShellBody old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _direction = widget.index > old.index ? 1 : -1;
      if (reducedMotion(context)) {
        _c.value = 1;
      } else {
        _c.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        if (_c.isCompleted) return child!;
        final t = AppMotion.fluid.transform(_c.value);
        return Opacity(
          opacity: 0.25 + 0.75 * t,
          child: Transform.translate(
            offset: Offset((1 - t) * 22 * _direction, 0),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// Өргөн дэлгэц (web/desktop) дээрх дээд навигац — төвд нь доод навтай ижил
/// шилэн капсул (таб хэвтээ), зүүн талд wordmark, баруун талд token chip.
class AppTopNav extends StatelessWidget {
  const AppTopNav({
    super.key,
    required this.destinations,
    required this.currentIndex,
    required this.onSelected,
    this.trailing,
  });

  final List<NavDestination> destinations;
  final int currentIndex;
  final ValueChanged<int> onSelected;

  /// Баруун талд — жиш. token үлдэгдлийн chip.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Wordmark(),
                  ),
                ),
                _Glass(
                  radius: 26,
                  child: _GlassTabs(
                    destinations: destinations,
                    currentIndex: currentIndex,
                    onSelected: onSelected,
                    radius: 26,
                    horizontal: true,
                  ),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: trailing ?? const SizedBox.shrink(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// E-Duud wordmark + accent цэг — landing болон дээд нав нэг хэлбэртэй.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 21, this.onTap});

  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dot = size * 0.29;
    final mark = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('E-Duud',
            style: TextStyle(
                fontSize: size,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: AppColors.ink)),
        Container(
          width: dot,
          height: dot,
          margin: EdgeInsets.only(left: size * 0.14, top: size * 0.4),
          decoration:
              BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
        ),
      ],
    );
    if (onTap == null) return mark;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(onTap: onTap, child: mark),
    );
  }
}
