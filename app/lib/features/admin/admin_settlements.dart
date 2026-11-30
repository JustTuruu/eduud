import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'admin_api.dart';
import 'admin_theme.dart';
import 'admin_widgets.dart';

final _setStatusProvider = StateProvider.autoDispose<String>((ref) => '');

const _setFilters = [
  ('', 'Бүгд'),
  ('awaiting_buyer', 'Ялагчийг хүлээж буй'),
  ('ready', 'Олгоход бэлэн'),
  ('paid', 'Олгосон'),
];

/// Барааны эзэнд олгох дүн: дуудлага бүрийн тооцоо, шилжүүлгийг гараар
/// баталгаажуулах.
class AdminSettlementsScreen extends ConsumerWidget {
  const AdminSettlementsScreen({super.key});

  Future<void> _markPaid(BuildContext context, WidgetRef ref, Json s) async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _PaidNoteDialog(
          message:
              '"${jStr(s, 'auctionTitle')}" — ${fmtMnt(jInt(s, 'sellerPayoutMnt'))} '
              '${jStr(jMap(s, 'seller'), 'name')}-д шилжүүлсэн гэж тэмдэглэнэ. '
              'Буцаах боломжгүй.'),
    );
    if (note == null || !context.mounted) return;
    final ok = await runAdminAction(
        context,
        () => ref
            .read(adminApiProvider)
            .markSettlementPaid(jStr(s, 'auctionId'), note),
        success: 'Шилжүүлсэн гэж тэмдэглэлээ');
    if (ok) {
      // Төлвөөр family тул бүх шүүлтүүрийн кэшийг шинэчилнэ.
      ref.invalidate(adminSettlementsProvider);
      ref.invalidate(adminStatsProvider);
      ref.invalidate(adminAuctionsProvider);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(_setStatusProvider);
    final list = ref.watch(adminSettlementsProvider(status));
    return AdminPage(children: [
      AdminPageHeader(
        title: 'Олголт',
        subtitle: 'Барааны эзэнд олгох дүн · системээс гадуур шилжүүлнэ',
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Align(
          alignment: Alignment.centerLeft,
          child: AdminSegments<String>(
            options: _setFilters,
            value: status,
            onChanged: (v) => ref.read(_setStatusProvider.notifier).state = v,
          ),
        ),
      ),
      list.when(
        skipLoadingOnRefresh: true,
        loading: () => const AdminListSkeleton(),
        error: (e, _) => AdminError(e,
            onRetry: () => ref.invalidate(adminSettlementsProvider)),
        data: (rows) => AdminTable<Json>(
          rows: rows,
          empty: 'Тооцоо алга',
          compactBelow: 900,
          columns: [
            AdminColumn('Дуудлага',
                (r) => cellText(jStr(r, 'auctionTitle'), bold: true),
                flex: 3),
            AdminColumn('Эзэн', (r) {
              final u = jMap(r, 'seller');
              return cellText('${jStr(u, 'name')} · ${jStr(u, 'phone')}');
            }, flex: 3),
            AdminColumn(
                'Саналын хувь',
                (r) =>
                    cellText(fmtMnt(jInt(r, 'sellerBidShareMnt')), num: true),
                right: true),
            AdminColumn(
                'Эцсийн үнэ',
                (r) =>
                    cellText(fmtMnt(jInt(r, 'finalPriceCollected')), num: true),
                right: true),
            AdminColumn(
                'Баталгаа',
                (r) =>
                    cellText(fmtMnt(jInt(r, 'guaranteeTopupMnt')), num: true),
                right: true),
            AdminColumn(
                'Олгох дүн',
                (r) => cellText(fmtMnt(jInt(r, 'sellerPayoutMnt')),
                    num: true, bold: true),
                right: true),
            AdminColumn('Платформ',
                (r) => cellText(fmtMnt(jInt(r, 'platformNetMnt')), num: true),
                right: true),
            AdminColumn('Кредит',
                (r) => cellText(fmtMnt(jInt(r, 'creditIssuedMnt')), num: true),
                right: true),
            AdminColumn(
                'Төлөв',
                (r) => jStr(r, 'payoutStatus') == 'paid'
                    ? const StatusPill('Олгосон', tone: PillTone.green)
                    : pillFor(jStr(r, 'payoutStatus')),
                flex: 2),
            AdminColumn(
                '',
                (r) => jStr(r, 'payoutStatus') == 'ready'
                    ? AdminButton('Шилжүүлсэн гэж тэмдэглэх',
                        icon: LucideIcons.check,
                        kind: BtnKind.primary,
                        onPressed: () => _markPaid(context, ref, r))
                    : jStr(r, 'payoutStatus') == 'paid'
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              cellText(fmtDate(r['paidAt']), num: true),
                              if (jStr(r, 'payoutNote').isNotEmpty)
                                cellText(jStr(r, 'payoutNote')),
                            ],
                          )
                        : const SizedBox.shrink(),
                flex: 3,
                right: true),
          ],
        ),
      ),
    ]);
  }
}

class _PaidNoteDialog extends StatefulWidget {
  const _PaidNoteDialog({required this.message});
  final String message;

  @override
  State<_PaidNoteDialog> createState() => _PaidNoteDialogState();
}

class _PaidNoteDialogState extends State<_PaidNoteDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Шилжүүлсэн гэж тэмдэглэх үү?',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(widget.message,
              style: const TextStyle(fontSize: 14, color: AdminColors.muted)),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLines: 2,
            decoration: const InputDecoration(
                hintText: 'Тэмдэглэл (жишээ: банкны гүйлгээний дугаар)'),
          ),
        ]),
        actions: [
          AdminButton('Болих', onPressed: () => Navigator.pop(context)),
          AdminButton('Тэмдэглэх',
              kind: BtnKind.primary,
              onPressed: () => Navigator.pop(context, _note.text.trim())),
        ],
      );
}
