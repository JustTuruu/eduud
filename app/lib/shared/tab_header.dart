import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/auth_controller.dart';
import 'responsive.dart';
import 'widgets.dart';

/// Доод навын таб бүрийн дээд хэсэг: зүүн тийш цэгцэлсэн гарчиг (26px)
/// + (утсан дээр) эрхийн үлдэгдлийн chip. Нүүр, Явагдаж буй, Дууссан,
/// Зарах, Профайл бүгд нэг хэлбэртэй байхын тулд нэг widget-ээр зурна.
class TabHeader extends ConsumerWidget {
  const TabHeader({
    super.key,
    required this.title,
    this.padding,
    this.showBalance = true,
  });

  final String title;

  /// Анхдагч нь (20, 8, 20, 12) — нүүрийн гарчигтай ижил.
  final EdgeInsetsGeometry? padding;

  /// Утсан дээр эрхийн үлдэгдлийн chip харуулах эсэх. Профайл дээр түрийвчний
  /// карт доор нь байдаг тул давхардуулахгүй гэж false өгнө.
  final bool showBalance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = Breakpoints.isWide(context);
    final user = ref.watch(authProvider).valueOrNull;
    return Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                // 34px-ийн headlineMedium хэт том тул энд 26px болгов.
                style: Theme.of(context)
                    .textTheme
                    .headlineMedium
                    ?.copyWith(fontSize: 26)),
          ),
          // Өргөн дэлгэц дээр chip дээд навигацид байдаг.
          if (showBalance && !wide && user != null)
            TokenBalanceChip(
              balance: user.balance,
              onTap: () => context.push('/wallet'),
            ),
        ],
      ),
    );
  }
}
