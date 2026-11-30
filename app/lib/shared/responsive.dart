import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Web/desktop болон утасны нэг кодын responsive дүрэм.
///
/// Утас болон web **яг ижил** үйлдэлтэй — зөвхөн зай хуваарилалт өөр:
/// өргөн дэлгэц дээр доод навигацийн оронд дээд навигац, жагсаалт grid болно,
/// агуулга төвдөө хязгаарлагдана.
abstract class Breakpoints {
  /// Үүнээс өргөн бол "өргөн" (web/tablet landscape) горим.
  static const wide = 900.0;

  /// Жагсаалтын карт 2 багана болох өргөн.
  static const twoColumns = 700.0;

  /// 3 багана.
  static const threeColumns = 1080.0;

  static bool isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= wide;

  static int gridColumns(double width) {
    if (width >= threeColumns) return 3;
    if (width >= twoColumns) return 2;
    return 1;
  }
}

/// Хуудасны агуулгыг өргөн дэлгэц дээр төвд, [maxWidth]-ээс хэтрүүлэхгүй.
/// Утас дээр (өргөн нь [maxWidth]-ээс бага) юу ч өөрчлөхгүй.
class PageFrame extends StatelessWidget {
  const PageFrame({super.key, required this.child, this.maxWidth = 720});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Зургийн «<» «>» сумыг харуулах эсэх: мышь холбоотой эсвэл өргөн дэлгэц.
/// Утасны хуруугаар шудрах дэлгэц дээр (web ч гэсэн) нуугдана.
bool shouldShowPagerArrows({required double width, required bool mouse}) =>
    mouse || width >= Breakpoints.wide;

/// Мышь холбогдсон эсэхийг дагаж [builder]-ийг дахин зурна.
class MouseAwareBuilder extends StatefulWidget {
  const MouseAwareBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, bool mouse) builder;

  @override
  State<MouseAwareBuilder> createState() => _MouseAwareBuilderState();
}

class _MouseAwareBuilderState extends State<MouseAwareBuilder> {
  late final MouseTracker _tracker = RendererBinding.instance.mouseTracker;

  @override
  void initState() {
    super.initState();
    _tracker.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tracker.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _tracker.mouseIsConnected);
}

/// Өргөн дэлгэц дээр товчийг [max] (default 360) өргөнөөс хэтрүүлэхгүй,
/// зүүн тийш чиглүүлнэ. Утас болон нарийн карт/sheet (≤ 480) дотор юу ч
/// өөрчлөхгүй (бүтэн өргөн).
class WideCap extends StatelessWidget {
  const WideCap({
    super.key,
    required this.child,
    this.max = 360,
    this.alignment = Alignment.centerLeft,
  });

  final Widget child;
  final double max;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    if (!Breakpoints.isWide(context)) return child;
    return LayoutBuilder(builder: (context, box) {
      if (!box.hasBoundedWidth || box.maxWidth <= 480) return child;
      return Align(
        alignment: alignment,
        child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: max), child: child),
      );
    });
  }
}
