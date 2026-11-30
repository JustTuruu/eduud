import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import 'buy_now_logic.dart';

/// Шууд авах боломж, шат бүрийн тооцоо (хэрэглэгчийн оноотой).
final buyNowQuoteProvider = FutureProvider.autoDispose
    .family<BuyNowQuote, String>((ref, auctionId) async {
  final res = await ref.watch(dioProvider).get('/auctions/$auctionId/buy-now');
  return BuyNowQuote.fromJson(res.data as Map<String, dynamic>);
});

/// «Шууд авах» sheet: үнэ, оноо, шатны чип, хөнгөлөлт/төлөх/оноо. Толгой нь «< | Шууд авах | ✓».
/// ✓ дарахад захиалга үүсч, sheet захиалгын id-аар хаагдана (null = болсон).
class BuyNowSheet extends ConsumerStatefulWidget {
  const BuyNowSheet({super.key, required this.auctionId});

  final String auctionId;

  @override
  ConsumerState<BuyNowSheet> createState() => _BuyNowSheetState();
}

class _BuyNowSheetState extends ConsumerState<BuyNowSheet> {
  bool _init = false;
  int? _pct;
  bool _busy = false;
  String? _error;

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref.read(dioProvider).post(
            '/auctions/${widget.auctionId}/buy-now',
            data: buyNowBody(_pct),
          );
      final id = (res.data as Map<String, dynamic>)['id'] as String;
      if (mounted) Navigator.of(context).pop(id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = apiErrorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final quoteAsync = ref.watch(buyNowQuoteProvider(widget.auctionId));
    final quote = quoteAsync.valueOrNull;
    if (quote != null && !_init) {
      _init = true;
      _pct = defaultTierPct(quote);
    }
    final canBuy = quote != null && quote.available && !_busy;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // < | Шууд авах | ✓
            Row(children: [
              AppIconButton(
                icon: LucideIcons.chevronLeft,
                size: 22,
                tooltip: 'Болих',
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: Text('Шууд авах',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink)),
              ),
              AppIconButton(
                icon: LucideIcons.check,
                tooltip: 'Авах',
                color: AppColors.accent,
                loading: _busy,
                onPressed: canBuy ? _confirm : null,
              ),
            ]),
            const SizedBox(height: 16),
            if (quote == null && quoteAsync.hasError)
              _Message(apiErrorMessage(quoteAsync.error!))
            else if (quote == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (!quote.available)
              _Message(buyNowUnavailableText(quote.reason))
            else
              _Body(
                quote: quote,
                pct: _pct,
                error: _error,
                onTier: _busy
                    ? null
                    : (p) => setState(() => _pct = toggleTier(quote, _pct, p)),
              ),
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(text,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: AppColors.muted)),
      );
}

class _Body extends StatelessWidget {
  const _Body({
    required this.quote,
    required this.pct,
    required this.onTier,
    this.error,
  });

  final BuyNowQuote quote;
  final int? pct;
  final String? error;
  final ValueChanged<int>? onTier;

  @override
  Widget build(BuildContext context) {
    final s = summarize(quote, pct);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(formatMnt(s.price),
            textAlign: TextAlign.center, style: AppTheme.price(size: 36)),
        const SizedBox(height: 4),
        Text('Оноо ${quote.spentPoints}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: AppColors.muted)),
        const SizedBox(height: 16),
        Row(children: [
          for (var i = 0; i < quote.tiers.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _TierChip(
                tier: quote.tiers[i],
                selected: pct == quote.tiers[i].pct,
                onTap:
                    onTier == null ? null : () => onTier!(quote.tiers[i].pct),
              ),
            ),
          ],
        ]),
        const SizedBox(height: 16),
        _Line('Хөнгөлөлт',
            s.discountMnt > 0 ? '−${formatMnt(s.discountMnt)}' : '0₮'),
        const SizedBox(height: 6),
        _Line('Төлөх', formatMnt(s.payMnt), strong: true),
        const SizedBox(height: 6),
        _Line('Оноо', s.pointsUsed > 0 ? '−${s.pointsUsed}' : '0'),
        if (error != null) ...[
          const SizedBox(height: 12),
          Row(children: [
            Icon(LucideIcons.circleAlert, size: 16, color: AppColors.danger),
            const SizedBox(width: 6),
            Expanded(
              child: Text(error!,
                  style: TextStyle(fontSize: 13, color: AppColors.danger)),
            ),
          ]),
        ],
      ],
    );
  }
}

/// Шатны чип: хувь + босго оноо. Оноо хүрэхгүй бол идэвхгүй, сонгосон нь jade хүрээтэй.
class _TierChip extends StatelessWidget {
  const _TierChip({required this.tier, required this.selected, this.onTap});

  final BuyNowTier tier;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = tier.eligible && onTap != null;
    final fg = !tier.eligible
        ? AppColors.muted.withValues(alpha: 0.6)
        : selected
            ? AppColors.accent
            : AppColors.ink;
    return Semantics(
      button: true,
      selected: selected,
      enabled: tier.eligible,
      label: '${tier.pct}% хөнгөлөлт, ${tier.threshold} оноо',
      child: AnimatedPressable(
        onPressed: enabled ? onTap : null,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.accent.withValues(alpha: 0.12)
                : AppColors.surfaceHi,
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(
              color: selected ? AppColors.accent : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${tier.pct}%',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: fg,
                    fontFeatures: const [FontFeature.tabularFigures()])),
            const SizedBox(height: 2),
            Text('${tier.threshold}',
                style: TextStyle(
                    fontSize: 11,
                    color: tier.eligible ? AppColors.muted : fg,
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.strong = false});

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
          child: Text(label,
              style: TextStyle(
                  fontSize: strong ? 15 : 14,
                  color: strong ? AppColors.ink : AppColors.inkSoft)),
        ),
        Text(value,
            style: TextStyle(
                fontSize: strong ? 17 : 14,
                fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
                color: AppColors.ink,
                fontFeatures: const [FontFeature.tabularFigures()])),
      ]);
}
