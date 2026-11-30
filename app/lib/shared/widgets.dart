import 'dart:async';
import 'dart:ui' show FontFeature, ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_theme.dart';
import 'liquid_glass.dart';
import 'responsive.dart';

final _mnt = NumberFormat('#,###', 'en');

String formatMnt(int amount) => '${_mnt.format(amount)}₮';

bool reducedMotion(BuildContext context) =>
    MediaQuery.of(context).disableAnimations;

// ---------------------------------------------------------------------------
// Interaction primitives
// ---------------------------------------------------------------------------

/// Дарахад зөөлөн агшиж (0.97) буцдаг wrapper — бүх tappable элементийн
/// нэгдсэн press feedback. Хуруунд мэдрэгдэх зөөлөн haptic-тэй.
class AnimatedPressable extends StatefulWidget {
  const AnimatedPressable({
    super.key,
    required this.child,
    this.onPressed,
    this.scale = 0.97,
    this.haptic = true,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final double scale;
  final bool haptic;

  @override
  State<AnimatedPressable> createState() => _AnimatedPressableState();
}

class _AnimatedPressableState extends State<AnimatedPressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapCancel: () => setState(() => _down = false),
      onTapUp: enabled
          ? (_) {
              setState(() => _down = false);
              if (widget.haptic) HapticFeedback.selectionClick();
              widget.onPressed!();
            }
          : null,
      child: AnimatedScale(
        scale: _down && !reducedMotion(context) ? widget.scale : 1,
        duration: AppMotion.fast,
        curve: AppMotion.enter,
        child: widget.child,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Surfaces
// ---------------------------------------------------------------------------

/// Карт: энгийн гадаргуу, радиус 16. Light дээр хүрээгүй, dark дээр хүрээгүй
/// (өнгөний зөрүүгээр ялгана). Сүүдэргүй. Дарахад агшина.
class GlowCard extends StatelessWidget {
  const GlowCard({
    super.key,
    required this.child,
    this.onTap,
    this.radius = AppRadius.card,
    this.glow = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double radius;

  /// Хуучин API-тай нийцүүлэх; ашиглагдахгүй.
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(radius),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
    if (onTap == null) return card;
    return AnimatedPressable(onPressed: onTap, scale: 0.98, child: card);
  }
}

/// Шилэн chip — зурган дээр тавихад blur хийж доод давхаргаа нэвт харуулна.
class GlassChip extends StatelessWidget {
  const GlassChip({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.chip),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: AppColors.isDark
                ? AppColors.surfaceHi.withValues(alpha: 0.7)
                : Colors.white.withValues(alpha: 0.75),
            borderRadius: BorderRadius.circular(AppRadius.chip),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Шүрэн цагираг — дансны үлдэгдэл, аватар, countdown-ийн хүрээ.
/// Статик: нимгэн accent зураас (туяагүй).
class CoralRing extends StatelessWidget {
  const CoralRing({
    super.key,
    required this.size,
    required this.child,
    this.strokeWidth = 3.5,
    this.glow = false,
  });

  final double size;
  final Widget child;
  final double strokeWidth;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _CoralRingPainter(strokeWidth: strokeWidth, glow: glow),
        child: SizedBox(
          width: size,
          height: size,
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _CoralRingPainter extends CustomPainter {
  _CoralRingPainter({required this.strokeWidth, required this.glow});

  final double strokeWidth;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - strokeWidth) / 2;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = AppColors.coral
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = strokeWidth,
    );
  }

  @override
  bool shouldRepaint(covariant _CoralRingPainter old) =>
      old.strokeWidth != strokeWidth || old.glow != glow;
}

/// Бүх дэлгэцийн нийтлэг дэвсгэр — энгийн grouped дэвсгэр өнгө.
/// [seed] хуучин API-тай нийцүүлэх; ашиглагдахгүй.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child, this.seed});

  final Widget child;
  final String? seed;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(color: AppColors.bg, child: child);
  }
}

/// Нэвтрэх/бүртгүүлэх дэлгэцийн дэвсгэр — энгийн grouped дэвсгэр.
class AuthBackground extends StatelessWidget {
  const AuthBackground({
    super.key,
    required this.child,
    this.ringCenter = const Alignment(0, -0.12),
  });

  final Widget child;

  /// Хуучин API-тай нийцүүлэх; ашиглагдахгүй.
  final Alignment ringCenter;

  @override
  Widget build(BuildContext context) =>
      AppBackground(seed: 'auth', child: child);
}

// ---------------------------------------------------------------------------
// Badges & labels
// ---------------------------------------------------------------------------

/// "Явагдаж буй" тэмдэг — шүрэн цэг + энгийн текст. Анивчихгүй, том үсэггүй.
class LiveBadge extends StatelessWidget {
  const LiveBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return GlassChip(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 8,
            height: 8,
            child: DecoratedBox(
              decoration:
                  BoxDecoration(color: AppColors.coral, shape: BoxShape.circle),
            ),
          ),
          SizedBox(width: 8),
          Text(
            'Явагдаж буй',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

/// Хэсгийн гарчиг (энгийн жижиг гарчиг — eyebrow биш).
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: Theme.of(context).textTheme.labelSmall);
  }
}

/// Эрхийн үлдэгдлийн chip — icon + "N эрх".
class TokenBalanceChip extends StatelessWidget {
  const TokenBalanceChip({super.key, required this.balance, this.onTap});

  final int balance;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.gem, size: 14, color: AppColors.coral),
          const SizedBox(width: 7),
          Text(
            '$balance эрх',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: AppColors.ink,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return chip;
    return AnimatedPressable(onPressed: onTap, child: chip);
  }
}

// ---------------------------------------------------------------------------
// Buttons
// ---------------------------------------------------------------------------

/// Үндсэн товч — хавтгай accent (ногоон), 50px, радиус 14, цагаан тод шошго.
/// Дарахад агшина; icon өгвөл жижиг "цохих" хөдөлгөөн хийнэ.
class PrimaryButton extends StatefulWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.sublabel,
    this.icon,
    this.onPressed,
    this.loading = false,
    this.gradient,
    this.foreground,
    this.radius,
    this.minHeight = 50,
    this.capWide = true,
    this.alignment = Alignment.centerLeft,
  });

  /// Өргөн дэлгэц (≥ wide) дээр товч 360px-ээс сунахгүй, өндөр 48 болно
  /// (≤480 карт/sheet дотор бүтэн өргөн хэвээр). Бүтэн өргөн хэрэгтэй бол false.
  final bool capWide;
  final Alignment alignment;

  /// Булангийн радиус (default [AppRadius.control]).
  final double? radius;
  final double minHeight;

  final String label;
  final String? sublabel;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool loading;
  final Gradient? gradient;

  /// Товчны текст/icon-ы өнгө. Default нь [AppColors.ctaInk].
  final Color? foreground;

  @override
  State<PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<PrimaryButton>
    with TickerProviderStateMixin {
  bool _pressed = false;
  late final AnimationController _strike = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 380));

  @override
  void dispose() {
    _strike.dispose();
    super.dispose();
  }

  void _handleTap() {
    HapticFeedback.lightImpact();
    if (!reducedMotion(context)) _strike.forward(from: 0);
    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.loading;
    final fg = widget.foreground ?? AppColors.ctaInk;
    final wide = Breakpoints.isWide(context);
    final minH = wide && widget.minHeight > 48 ? 48.0 : widget.minHeight;
    final button = Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: enabled
            ? (_) {
                setState(() => _pressed = false);
                _handleTap();
              }
            : null,
        child: AnimatedScale(
          scale: _pressed && !reducedMotion(context) ? 0.97 : 1,
          duration: AppMotion.fast,
          curve: AppMotion.enter,
          child: AnimatedContainer(
            duration: AppMotion.base,
            curve: AppMotion.enter,
            constraints: BoxConstraints(minHeight: minH),
            decoration: BoxDecoration(
              // gradient өгсөн бол (жиш. danger) эхний өнгийг хавтгайгаар авна.
              color: enabled
                  ? (widget.gradient?.colors.first ?? AppColors.accent)
                  : AppColors.fill,
              borderRadius:
                  BorderRadius.circular(widget.radius ?? AppRadius.control),
            ),
            child: ClipRRect(
              borderRadius:
                  BorderRadius.circular(widget.radius ?? AppRadius.control),
              child: Center(
                child: widget.loading
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.4, color: fg),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.icon != null) ...[
                            AnimatedBuilder(
                              animation: _strike,
                              builder: (context, child) {
                                // Алхны цохилт: эргээд elastic-ээр буцна
                                final t = _strike.value;
                                final angle = t < 0.4
                                    ? -0.55 * Curves.easeOut.transform(t / 0.4)
                                    : -0.55 *
                                        (1 -
                                            Curves.elasticOut
                                                .transform((t - 0.4) / 0.6));
                                return Transform.rotate(
                                    angle: angle, child: child);
                              },
                              child: Icon(widget.icon,
                                  size: 20,
                                  color: enabled ? fg : AppColors.muted),
                            ),
                            const SizedBox(width: 10),
                          ],
                          // Flexible: нарийн товч (web grid, landing CTA) дээр
                          // урт шошго overflow хийхгүй, ellipsis болно.
                          Flexible(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: enabled ? fg : AppColors.muted,
                                  ),
                                ),
                                if (widget.sublabel != null)
                                  Text(
                                    widget.sublabel!,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: (enabled ? fg : AppColors.muted)
                                          .withValues(alpha: 0.75),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
    return widget.capWide
        ? WideCap(alignment: widget.alignment, child: button)
        : button;
  }
}

/// Хоёрдогч товч — accent 12% дүүргэлт, accent шошго (iOS "tinted").
/// [destructive] үед улаан. 50px, радиус 14.
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.destructive = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final color = destructive ? AppColors.danger : AppColors.accent;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: AnimatedPressable(
        onPressed: onPressed,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: enabled ? color.withValues(alpha: 0.12) : AppColors.fill,
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon,
                      size: 20, color: enabled ? color : AppColors.muted),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: enabled ? color : AppColors.muted,
                    ),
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

// ---------------------------------------------------------------------------
// Countdown
// ---------------------------------------------------------------------------

class CountdownText extends StatefulWidget {
  const CountdownText({
    super.key,
    required this.endsAt,
    this.serverOffsetMs = 0,
    this.style,
    this.onFinished,
  });

  final DateTime endsAt;
  final int serverOffsetMs;
  final TextStyle? style;
  final VoidCallback? onFinished;

  @override
  State<CountdownText> createState() => _CountdownTextState();
}

class _CountdownTextState extends State<CountdownText> {
  Timer? _timer;
  Duration _left = Duration.zero;
  bool _pulse = false;
  bool _finishedFired = false;

  @override
  void initState() {
    super.initState();
    _tick();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
  }

  @override
  void didUpdateWidget(covariant CountdownText old) {
    super.didUpdateWidget(old);
    if (old.endsAt != widget.endsAt) {
      _finishedFired = false;
      _tick();
    }
  }

  void _tick() {
    final now =
        DateTime.now().add(Duration(milliseconds: widget.serverOffsetMs));
    final left = widget.endsAt.difference(now);
    if (!mounted) return;
    setState(() {
      _left = left.isNegative ? Duration.zero : left;
      if (_left.inSeconds <= 15 && _left.inSeconds > 0) _pulse = !_pulse;
    });
    if (left.inMilliseconds <= 0 && !_finishedFired) {
      _finishedFired = true;
      widget.onFinished?.call();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _format(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    if (d.inHours >= 24) {
      return '${d.inDays}ө ${two(d.inHours % 24)}:${two(d.inMinutes % 60)}';
    }
    if (d.inHours > 0) {
      return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
    }
    return '${two(d.inMinutes)}:${two(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final urgent = _left.inSeconds <= 15 && _left > Duration.zero;
    final base = widget.style ??
        Theme.of(context).textTheme.displayLarge ??
        const TextStyle(fontSize: 34);
    return AnimatedScale(
      scale: urgent && _pulse && !reducedMotion(context) ? 1.05 : 1,
      duration: const Duration(milliseconds: 300),
      curve: AppMotion.enter,
      child: Text(
        _format(_left),
        style: base.copyWith(
          color: urgent ? AppColors.coral : base.color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Дэлгэцийн "гол жүжигчин" — хугацаа тоолуур. Тайван гадаргуу, анимаци
/// байхгүй (хөдөлгөөн нь зөвхөн тоонд).
class CountdownPanel extends StatelessWidget {
  const CountdownPanel({
    super.key,
    required this.label,
    this.endsAt,
    this.serverOffsetMs = 0,
    this.onFinished,
    this.child,
  });

  final String label;
  final DateTime? endsAt;
  final int serverOffsetMs;
  final VoidCallback? onFinished;

  /// endsAt-гүй үед (дууссан г.м.) харуулах агуулга.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        children: [
          Text(label, style: theme.textTheme.bodyMedium),
          if (endsAt != null) ...[
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: CountdownText(
                endsAt: endsAt!,
                serverOffsetMs: serverOffsetMs,
                onFinished: onFinished,
                style: theme.textTheme.displayLarge?.copyWith(
                  fontSize: 44,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ] else if (child != null) ...[
            const SizedBox(height: 8),
            child!,
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Price
// ---------------------------------------------------------------------------

class PriceText extends StatelessWidget {
  const PriceText({
    super.key,
    required this.amount,
    this.fontSize = 20,
    this.color,
  });

  final int amount;
  final double fontSize;

  /// Өгөөгүй бол одоогийн theme-ийн үндсэн текстийн өнгө.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text(formatMnt(amount),
        style: AppTheme.price(size: fontSize, color: color ?? AppColors.ink));
  }
}

/// Үнэ өөрчлөгдөхөд нэг агшин томорч буцдаг хувилбар.
class AnimatedPrice extends StatelessWidget {
  const AnimatedPrice({super.key, required this.amount, this.fontSize = 28});

  final int amount;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      key: ValueKey(amount),
      tween: Tween(begin: reducedMotion(context) ? 1 : 1.14, end: 1),
      duration: AppMotion.slow,
      curve: Curves.elasticOut,
      builder: (context, scale, child) => Transform.scale(
          scale: scale, alignment: Alignment.centerLeft, child: child),
      child: PriceText(amount: amount, fontSize: fontSize),
    );
  }
}

// ---------------------------------------------------------------------------
// Images
// ---------------------------------------------------------------------------

class AuctionImage extends StatelessWidget {
  const AuctionImage({
    super.key,
    this.url,
    this.height,
    this.borderRadius,
    this.scrim = false,
  });

  final String? url;
  final double? height;
  final BorderRadius? borderRadius;

  /// true үед доод хэсэгт нь харанхуй gradient scrim нэмнэ (текст уншигдана).
  final bool scrim;

  @override
  Widget build(BuildContext context) {
    Widget child = url == null || url!.isEmpty
        ? Container(
            height: height,
            color: AppColors.fill,
            child: Center(
              child:
                  Icon(LucideIcons.package, size: 40, color: AppColors.muted),
            ),
          )
        : Image.network(
            url!,
            height: height,
            width: double.infinity,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) =>
                Container(height: height, color: AppColors.fill),
          );

    if (scrim) {
      child = Stack(fit: StackFit.passthrough, children: [
        child,
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.45, 1],
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.55)
                ],
              ),
            ),
          ),
        ),
      ]);
    }
    if (borderRadius == null) return child;
    return ClipRRect(borderRadius: borderRadius!, child: child);
  }
}

// ---------------------------------------------------------------------------
// Loading / empty
// ---------------------------------------------------------------------------

/// Skeleton — саарал дүүргэлт дээгүүр зөөлөн гэрэл өнгөрнө.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.height = 16, this.width, this.radius = 10});

  final double height;
  final double? width;
  final double radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !reducedMotion(context)) _c.repeat();
    });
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
      builder: (context, _) {
        return Container(
          height: widget.height,
          width: widget.width,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(-1.5 + 3 * _c.value, 0),
              end: Alignment(-0.5 + 3 * _c.value, 0),
              colors: [
                AppColors.fill,
                AppColors.fill.withValues(alpha: AppColors.fill.a * 0.5),
                AppColors.fill,
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Auction картын skeleton.
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key});

  @override
  Widget build(BuildContext context) {
    return GlowCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Skeleton(height: 160, radius: 0),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Skeleton(height: 16, width: 200),
                SizedBox(height: 12),
                Skeleton(height: 24, width: 110),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 56),
      child: Column(
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.fill,
            ),
            child: Icon(icon, size: 30, color: AppColors.muted),
          ),
          const SizedBox(height: 18),
          Text(title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(subtitle!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Sheets & dialogs
// ---------------------------------------------------------------------------

/// Нэгдсэн bottom sheet — бариул, энгийн гадаргуу.
///
/// `useRootNavigator: true` нь чухал: үгүй бол sheet нь shell-ийн салбар
/// navigator дотор нээгдэж, доод навигацийн мөр түүний доод хэсгийг дарна.
Future<T?> showAppSheet<T>(BuildContext context,
    {required WidgetBuilder builder}) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    barrierColor: Colors.black.withValues(alpha: 0.4),
    backgroundColor: Colors.transparent,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.of(context).size.height * 0.92,
    ),
    builder: (context) => Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius:
            const BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(top: 12),
            decoration: BoxDecoration(
              color: AppColors.fill,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Flexible(child: builder(context)),
        ],
      ),
    ),
  );
}

/// Нэгдсэн dialog — төвд нь орж ирнэ.
Future<T?> showAppDialog<T>(BuildContext context,
    {required WidgetBuilder builder}) {
  return showGeneralDialog<T>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'Хаах',
    barrierColor: Colors.black.withValues(alpha: 0.4),
    transitionDuration: AppMotion.base,
    transitionBuilder: (context, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: AppMotion.fluid);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween(begin: 0.92, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (context, _, __) => Center(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 28),
        constraints: const BoxConstraints(maxWidth: 420),
        child: Material(
          color: Colors.transparent,
          child: GlowCard(child: builder(context)),
        ),
      ),
    ),
  );
}

/// Зургийн хуудасны заагч: идэвхтэй нь 18×6 урт хэлбэртэй, бусад нь 6×6;
/// өргөн 200мс easeOutCubic-аар хөдөлнө (reducedMotion үед хөдөлгөөнгүй).
/// Доор нь «1 / N» тоолуур ([showCounter]). Дэлгэрэнгүй болон бүтэн дэлгэцийн
/// зураг үзэгчид адил харагдахын тулд хоёуланд нь энийг ашиглана.
class PageDots extends StatelessWidget {
  const PageDots({
    super.key,
    required this.count,
    required this.index,
    required this.activeColor,
    required this.inactiveColor,
    this.counterColor,
    this.showCounter = true,
  });

  final int count;
  final int index;
  final Color activeColor;
  final Color inactiveColor;

  /// Тоолуурын өнгө; өгөхгүй бол [activeColor].
  final Color? counterColor;
  final bool showCounter;

  @override
  Widget build(BuildContext context) {
    final d = reducedMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < count; i++)
              AnimatedContainer(
                key: ValueKey('peek-dot-$i'),
                duration: d,
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == index ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(3),
                  color: i == index ? activeColor : inactiveColor,
                ),
              ),
          ],
        ),
        if (showCounter) ...[
          const SizedBox(height: 6),
          Text(
            '${index + 1} / $count',
            style: TextStyle(
                color: counterColor ?? activeColor,
                fontSize: 11,
                fontWeight: FontWeight.w600),
          ),
        ],
      ],
    );
  }
}

/// Текст товчны оронд тавих icon товч (Болих/Буцах → сум, Хаах → X,
/// Засах → харандаа, Цуцлах → хогийн сав). Хамгийн багадаа 44×44 хүрэх талбай,
/// [tooltip] нь screen reader болон hover-т хуучин монгол текстийг өгнө.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
    this.size = 19,
    this.loading = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// true үед дүрсийн оронд жижиг spinner (өнгө нь [color]).
  final bool loading;

  /// Дүрсний өнгө — default нь ink (accent/danger-ийг утга учиртай үед л өгнө).
  final Color? color;
  final double size;

  /// Харагдах дугуйн диаметр; хүрэх талбай нь 44px хэвээр.
  static const _diameter = 40.0;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final c = enabled ? (color ?? AppColors.ink) : AppColors.muted;
    final dark = AppColors.isDark;
    // iOS маягийн шилэн дугуй: blur + тунгалаг дүүргэлт + нимгэн хүрээ.
    final glass = DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.20),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipOval(
        child: BackdropFilter(
          filter: liquidGlassFilter(),
          child: Container(
            width: _diameter,
            height: _diameter,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: dark
                  ? AppColors.surface.withValues(alpha: 0.42)
                  : Colors.white.withValues(alpha: 0.55),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Positioned.fill(child: GlassTopHighlight()),
                if (loading)
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: color ?? AppColors.ink),
                  )
                else
                  Icon(icon, size: size, color: c, weight: 500),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter:
                          GlassRimPainter(radius: _diameter / 2, dark: dark),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        child: AnimatedPressable(
          onPressed: enabled
              ? () {
                  HapticFeedback.lightImpact();
                  onPressed!();
                }
              : null,
          scale: 0.94,
          haptic: false,
          child: SizedBox(width: 44, height: 44, child: Center(child: glass)),
        ),
      ),
    );
  }
}

/// Push хийсэн дэлгэцийн буцах товч. Web дээр холбоосоор шууд орж ирсэн бол
/// буцах түүх байхгүй — [fallback] руу очно.
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.fallback = '/'});

  final String fallback;

  @override
  Widget build(BuildContext context) {
    return BackButton(
      onPressed: () => context.canPop() ? context.pop() : context.go(fallback),
    );
  }
}
