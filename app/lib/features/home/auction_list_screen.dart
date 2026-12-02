import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/models.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/app_nav_bar.dart' show NavMetrics;
import '../../shared/responsive.dart';
import '../../shared/tab_header.dart';
import '../../shared/widgets.dart';
import 'auction_tiles.dart';
import 'auction_timing.dart';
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
    final content = PageFrame(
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
          if (items.isEmpty && status == 'live') {
            return _LiveEmpty(inTab: inTab);
          }
          if (items.isEmpty) {
            return EmptyState(
              icon: LucideIcons.gavel,
              title: switch (status) {
                'scheduled' => 'Удахгүй эхлэх дуудлага алга',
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
    );

    // Таб горимд Нүүр/Профайлтай ижил том зүүн гарчиг; push хийсэн үед AppBar.
    if (inTab) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              PageFrame(
                maxWidth: 1100,
                child: TabHeader(title: _title),
              ),
              Expanded(child: content),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        leading: const AppBackButton(),
        automaticallyImplyLeading: false,
        title: Text(_title),
      ),
      body: content,
    );
  }
}

/// Явагдаж буй дуудлага байхгүй үед: хоосон мессеж, дор нь удахгүй эхлэх
/// дуудлагууд; тэдгээр ч байхгүй бол "Дууссан дуудлагууд" руу товч.
class _LiveEmpty extends ConsumerWidget {
  const _LiveEmpty({required this.inTab});

  final bool inTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(auctionListProvider('scheduled'));
    final upcoming = async.valueOrNull == null
        ? const <AuctionSummary>[]
        : ([...async.valueOrNull!]
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt)));
    final loaded = async.hasValue;
    final next = upcoming.isEmpty ? null : upcoming.first;

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: EmptyState(
            icon: LucideIcons.gavel,
            title: 'Явагдаж буй дуудлага алга',
            subtitle: next == null
                ? null
                : 'Дараагийнх ${formatStartLabel(next.startsAt, DateTime.now())}-д эхэлнэ',
          ),
        ),
        if (loaded && upcoming.isEmpty)
          Center(
            child: SizedBox(
              width: 260,
              child: SecondaryButton(
                label: 'Дууссан дуудлагууд',
                icon: LucideIcons.history,
                onPressed: () => context.go('/closed'),
              ),
            ),
          ),
        if (upcoming.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Text('Удахгүй эхлэх',
                style: Theme.of(context).textTheme.displayMedium),
          ),
      ],
    );

    return RefreshIndicator(
      color: AppColors.accent,
      onRefresh: () async {
        ref.invalidate(auctionListProvider('live'));
        ref.invalidate(auctionListProvider('scheduled'));
        await ref.read(auctionListProvider('live').future);
      },
      child: _Grid(
        inTab: inTab,
        header: header,
        count: upcoming.length,
        builder: (i) => AuctionTile(
          auction: upcoming[i],
          onTap: () => context.push('/auctions/${upcoming[i].id}'),
        ),
      ),
    );
  }
}

/// Дөрвөлжин зурагтай картуудын сүлжээ; [builder] байхгүй бол skeleton.
/// [header] өгвөл сүлжээний дээр нэг scroll-д орно.
class _Grid extends StatelessWidget {
  const _Grid(
      {required this.count, this.builder, this.inTab = false, this.header});

  final int count;
  final Widget Function(int i)? builder;
  final bool inTab;
  final Widget? header;

  /// Skeleton-ийн нэг мөр: [lineH] өндөртэй зайд [h] өндөртэй саарал зурвас.
  static Widget _line(double lineH, double h, double w) => SizedBox(
        height: lineH,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Skeleton(height: h, width: w, radius: 6),
        ),
      );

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
      return CustomScrollView(
        physics: builder == null
            ? const NeverScrollableScrollPhysics()
            : const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (header != null) SliverToBoxAdapter(child: header),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(pad, 8, pad, bottom),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                mainAxisExtent: w + 8 + 86 * scale,
                crossAxisSpacing: gap,
                mainAxisSpacing: 20,
              ),
              delegate: SliverChildBuilderDelegate(
                childCount: count,
                (context, i) => builder != null
                    ? builder!(i)
                    // AuctionTile-тай ижил бүтэц: зураг, 2 мөр нэр, үнэ, дэд
                    // мөр — ачаалж дуусахад өндөр үсрэхгүй.
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Skeleton(height: w, width: w, radius: 16),
                          const SizedBox(height: 8),
                          _line(19 * scale, 15, w * 0.85),
                          _line(19 * scale, 15, w * 0.55),
                          const SizedBox(height: 2),
                          _line(22 * scale, 17, w * 0.45),
                          const SizedBox(height: 2),
                          _line(16 * scale, 13, w * 0.6),
                        ],
                      ),
              ),
            ),
          ),
        ],
      );
    });
  }
}
