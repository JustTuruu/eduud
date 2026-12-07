import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/storage/token_storage.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../auth/auth_controller.dart';
import 'image_peek.dart';

/// Ялагчийн төлбөр төлөх хугацаа (цаг) — backend-ийн ORDER_PAY_DEADLINE_HOURS.
const payDeadlineHours = 24;

String _key(String userId, String auctionId) => 'agreed.$userId.$auctionId';

/// Тухайн дуудлага худалдаанд өмнө нь зөвшөөрсөн эсэх.
Future<bool> hasAuctionConsent(String userId, String auctionId) async {
  try {
    return await storageRead(_key(userId, auctionId)) == '1';
  } catch (_) {
    return false;
  }
}

Future<void> rememberAuctionConsent(String userId, String auctionId) async {
  try {
    await storageWrite(_key(userId, auctionId), '1');
  } catch (_) {}
}

/// Дуудлага бүрийн анхны оролцооны өмнө дүрмийг харуулж зөвшөөрөл авна.
/// Өмнө зөвшөөрсөн бол шууд true. Болих/хаавал false.
Future<bool> ensureAuctionConsent(
  BuildContext context,
  WidgetRef ref, {
  required String auctionId,
  int? bidTokenCost,
}) async {
  final userId = ref.read(authProvider).valueOrNull?.id;
  if (userId == null) return true; // нэвтрээгүй бол өөр урсгал барина
  if (await hasAuctionConsent(userId, auctionId)) return true;
  if (!context.mounted) return false;
  final ok = await showPeekDialog<bool>(
    context,
    builder: (_) => ConsentSheet(bidTokenCost: bidTokenCost),
  );
  if (ok != true) return false;
  await rememberAuctionConsent(userId, auctionId);
  return true;
}

/// "Оролцохын өмнө" дүрмийн popup карт. Зөвшөөрөл тэмдэглэтэл "Оролцох" идэвхгүй.
class ConsentSheet extends StatefulWidget {
  const ConsentSheet({super.key, this.bidTokenCost});

  /// Нэг саналын эрхийн тоо; мэдэгдэхгүй (жагсаалтаас) бол ерөнхий текст.
  final int? bidTokenCost;

  @override
  State<ConsentSheet> createState() => _ConsentSheetState();
}

class _ConsentSheetState extends State<ConsentSheet> {
  bool _agreed = false;

  void _close(bool v) => Navigator.of(context, rootNavigator: true).pop(v);

  @override
  Widget build(BuildContext context) {
    final rules = <(IconData, String)>[
      (
        LucideIcons.ticket,
        widget.bidTokenCost == null
            ? 'Санал бүр дуудлагад заасан тооны эрх зарцуулна'
            : 'Санал бүр ${widget.bidTokenCost} эрх зарцуулна'
      ),
      (LucideIcons.trendingUp, 'Санал бүр үнийг +1…+5₮ өсгөнө'),
      (LucideIcons.clock, 'Сүүлийн санал ялна'),
      (LucideIcons.wallet, 'Ялвал $payDeadlineHours цагт төлнө'),
      (LucideIcons.piggyBank, 'Хожигдвол төлсөн эрх кредит болно'),
    ];

    final mq = MediaQuery.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 420,
            maxHeight: mq.size.height - mq.padding.vertical - 32,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(70),
                  blurRadius: 40,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: Stack(
              children: [
                SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                  child: _content(rules),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: AppIconButton(
                    icon: LucideIcons.x,
                    tooltip: 'Болих',
                    onPressed: () => _close(false),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(List<(IconData, String)> rules) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // × товчийн доор дарагдахгүй байхаар баруун талд зай үлдээнэ.
        Padding(
          padding: const EdgeInsets.only(right: 40),
          child: Text('Оролцохын өмнө',
              style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink)),
        ),
        const SizedBox(height: 16),
        for (final r in rules)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(r.$1, size: 20, color: AppColors.accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(r.$2,
                      style: TextStyle(
                          fontSize: 16, height: 1.35, color: AppColors.ink)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 4),
        // Зөвшөөрлийн мөр
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _agreed = !_agreed),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Checkbox(
                  value: _agreed,
                  activeColor: AppColors.accent,
                  checkColor: AppColors.ctaInk,
                  onChanged: (v) => setState(() => _agreed = v ?? false),
                ),
                Expanded(
                  child: Text('Дүрмийг уншиж, зөвшөөрч байна',
                      style: TextStyle(fontSize: 16, color: AppColors.ink)),
                ),
              ],
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => context.push('/content/terms'),
            child: Text('Үйлчилгээний нөхцөл',
                style: TextStyle(fontSize: 15, color: AppColors.accent)),
          ),
        ),
        const SizedBox(height: 8),
        PrimaryButton(
          label: 'Оролцох',
          onPressed: _agreed ? () => _close(true) : null,
        ),
      ],
    );
  }
}
