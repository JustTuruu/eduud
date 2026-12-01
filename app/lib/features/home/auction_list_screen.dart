import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/app_nav_bar.dart' show NavMetrics;
import '../../shared/responsive.dart';
import '../../shared/widgets.dart';
import 'auction_tiles.dart';
import 'home_screen.dart' show auctionListProvider;

/// "Бүгд" — Удахгүй эхлэх / Дууссан дуудлагуудын бүтэн жагсаалт.
/// Нүүрийн хэвтээ мөрүүдтэй ижил зураг-картуудын сүлжээ.
class AuctionListScreen extends ConsumerWidget {
  const AuctionListScreen({
    super.key,
    required this.status,
    this.inTab = false,
  });

  final String status;

  /// Доод навын таб болгон харуулах үед: буцах товчгүй, доод padding нь
  /// хөвөгч навын өндрийг тооцно.
  final bool inTab;

  String get _title => switch (status) {
        'scheduled' => 'Удахгүй эхлэх',
        'live' => 'Явагдаж буй',
        _ => 'Дууссан',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(auctionListProvider(status));
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        leading: inTab ? null : const AppBackButton(),
        automaticallyImplyLeading: false,
        title: Text(_title),
      ),
      body: PageFrame(
        maxWidth: 1100,
        child: async.when(
          loading: () => _Grid(count: 6, inTab: inTab),
          error: (e, _) => Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  EmptyState(
                    icon: LucideIcons.triangleAlert,
                    title: apiErrorMessage(e),
                  ),
                  SizedBox(
                    width: 220,
                    child: PrimaryButton(
                      label: 'Дахин оролдох',
                      onPressed: () =>
                          ref.invalidate(auctionListProvider(status)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          data: (list) {
            final items = [...list]..sort((a, b) => status == 'scheduled'
                ? a.startsAt.compareTo(b.startsAt)
                : b.endsAt.compareTo(a.endsAt));
            if (items.isEmpty) {
              return EmptyState(
                icon: LucideIcons.gavel,
                title: switch (status) {
                  'scheduled' => 'Удахгүй эхлэх дуудлага алга',
                  'live' => 'Явагдаж буй дуудлага алга',
                  _ => 'Дууссан дуудлага алга',
                },
              );
            }
            return RefreshIndicator(
              color: AppColors.accent,
              onRefresh: () async {
                ref.invalidate(auctionListProvider(status));
                await ref.read(auctionListProvider(status).future);
              },
              child: _Grid(
                inTab: inTab,
                count: items.length,
                builder: (i) => AuctionTile(
                  auction: items[i],
                  onTap: () => context.push('/auctions/${items[i].id}'),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Дөрвөлжин зурагтай картуудын сүлжээ; [builder] байхгүй бол skeleton.
class _Grid extends StatelessWidget {
  const _Grid({required this.count, this.builder, this.inTab = false});

  final int count;
  final Widget Function(int i)? builder;
  final bool inTab;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.6);
    // Таб горимд хөвөгч доод нав (утсан дээр) агуулгыг дарахгүй байх зай.
    final bottom = inTab && !Breakpoints.isWide(context)
        ? NavMetrics.bottomInset(context) + 16
        : 40.0;
    return LayoutBuilder(builder: (context, box) {
      const pad = 20.0;
      const gap = 16.0;
      final cols =
          ((box.maxWidth - pad * 2 + gap) / (170 + gap)).floor().clamp(2, 6);
      final w = (box.maxWidth - pad * 2 - gap * (cols - 1)) / cols;
      return GridView.builder(
        physics: builder == null
            ? const NeverScrollableScrollPhysics()
            : const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(pad, 8, pad, bottom),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          mainAxisExtent: w + 8 + 86 * scale,
          crossAxisSpacing: gap,
          mainAxisSpacing: 20,
        ),
        itemCount: count,
        itemBuilder: (context, i) => builder != null
            ? builder!(i)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Skeleton(height: w, width: w, radius: 14),
                  const SizedBox(height: 10),
                  const Skeleton(height: 14, width: 110),
                  const SizedBox(height: 6),
                  const Skeleton(height: 12, width: 70),
                ],
              ),
      );
    });
  }
}
