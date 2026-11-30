import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

/// Saturation-ыг [s] дахин нэмэгдүүлэх өнгөний матриц — шилэн материалын ард
/// байгаа агуулга бүдгэрэхгүй, харин "амьд" өнгөтэй хэвээр харагдана.
ColorFilter glassSaturation(double s) => ColorFilter.matrix(<double>[
      0.213 + 0.787 * s, 0.715 - 0.715 * s, 0.072 - 0.072 * s, 0, 0, //
      0.213 - 0.213 * s, 0.715 + 0.285 * s, 0.072 - 0.072 * s, 0, 0, //
      0.213 - 0.213 * s, 0.715 - 0.715 * s, 0.072 + 0.928 * s, 0, 0, //
      0, 0, 0, 1, 0,
    ]);

/// Blur + saturation-ийг нэгтгэсэн backdrop filter. Compose дэмжигдээгүй
/// платформ (зарим web renderer) дээр blur-аар л орлуулна.
ImageFilter liquidGlassFilter() {
  final blur = ImageFilter.blur(sigmaX: 24, sigmaY: 24);
  try {
    return ImageFilter.compose(outer: glassSaturation(1.7), inner: blur);
  } catch (_) {
    return blur;
  }
}

/// Specular хүрээ — дээд ирмэг тод, доош уусаж бараг үл харагдана (босоо
/// gradient). [strength] нь pill дарагдах үед хүрээг хүчтэй болгоно.
class GlassRimPainter extends CustomPainter {
  const GlassRimPainter({
    required this.radius,
    required this.dark,
    this.strength = 1,
    this.width = 0.75,
  });

  final double radius;
  final bool dark;
  final double strength;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(width / 2);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final top = ((dark ? 0.22 : 0.90) * strength).clamp(0.0, 1.0);
    final bottom = ((dark ? 0.06 : 0.06) * strength).clamp(0.0, 1.0);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: top),
          Colors.white.withValues(alpha: bottom),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(GlassRimPainter old) =>
      old.radius != radius ||
      old.dark != dark ||
      old.strength != strength ||
      old.width != width;
}

/// Дээд 40%-ийн дотоод highlight (white 8% -> 0%).
class GlassTopHighlight extends StatelessWidget {
  const GlassTopHighlight({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: FractionallySizedBox(
        alignment: Alignment.topCenter,
        heightFactor: 0.4,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.white.withValues(alpha: 0.08),
                Colors.white.withValues(alpha: 0),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
