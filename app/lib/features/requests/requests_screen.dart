import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:go_router/go_router.dart';

import '../../core/api/api_client.dart';
import '../../core/api/socket_client.dart';
import '../../core/models.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/app_nav_bar.dart';
import '../../shared/form_widgets.dart';
import '../../shared/responsive.dart';
import '../../shared/widgets.dart';
import '../wallet/sub_page.dart';
import 'request_logic.dart';
import 'request_validators.dart';
import '../../shared/top_toast.dart';

/// Миний хүсэлтүүд. Socket-ийн `request_updated` / `payout_updated` ирэхэд,
/// мөн идэвхтэй (товлогдсон/явагдаж буй) дуудлага байвал 15 секунд тутам
/// шинэчлэгдэнэ.
final myRequestsProvider =
    FutureProvider.autoDispose<List<AuctionRequest>>((ref) async {
  final socket = ref.watch(socketProvider);
  void refresh(dynamic _) => ref.invalidateSelf();
  socket.on('request_updated', refresh);
  socket.on('payout_updated', refresh);
  ref.onDispose(() {
    socket.off('request_updated', refresh);
    socket.off('payout_updated', refresh);
  });

  final res = await ref.watch(dioProvider).get('/auction-requests/mine');
  final list = (res.data as List)
      .map((e) => AuctionRequest.fromJson(e as Map<String, dynamic>))
      .toList();
  if (list.any((r) => r.auction?.isActive ?? false)) {
    final timer = Timer(const Duration(seconds: 15), ref.invalidateSelf);
    ref.onDispose(timer.cancel);
  }
  return list;
});

/// Ангилал: backend-ээс (GET /categories), алдаа гарвал доорх жагсаалт.
final requestCategoriesProvider = FutureProvider<List<String>>((ref) async {
  try {
    final res = await ref.watch(dioProvider).get('/categories');
    final names = [
      for (final e in res.data as List)
        if (e is Map && e['name'] != null) e['name'].toString()
    ];
    return names.isEmpty ? _categories : names;
  } catch (_) {
    return _categories;
  }
});

const _categories = [
  'Электроник',
  'Гэр ахуй',
  'Хувцас',
  'Тээврийн хэрэгсэл',
  'Бусад',
];

/// Хүсэлтийн маягтыг бүтэн дэлгэцээр нээнэ (Нүүр, Хүсэлт дэлгэцээс дуудна).
Future<void> openRequestForm(BuildContext context,
    {AuctionRequest? edit}) async {
  final msg = await Navigator.of(context, rootNavigator: true).push<String>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _RequestFormPage(initial: edit),
    ),
  );
  if (msg == null || !context.mounted) return;
  showTopToast(context, msg, kind: TopToastKind.success);
}

/// Хүсэлт — дээр нь тойм (шинэ хүсэлт илгээх + миний хүсэлтүүд),
/// маягтыг бүтэн дэлгэцээр нээнэ.
class RequestsScreen extends ConsumerWidget {
  const RequestsScreen({super.key});

  Future<void> _openForm(BuildContext context, {AuctionRequest? edit}) =>
      openRequestForm(context, edit: edit);

  Future<void> _cancel(
      BuildContext context, WidgetRef ref, AuctionRequest r) async {
    final ok = await showAppSheet<bool>(
      context,
      builder: (ctx) => _CancelSheet(title: r.title),
    );
    if (ok != true) return;
    try {
      await ref.read(dioProvider).post('/auction-requests/${r.id}/cancel');
      ref.invalidate(myRequestsProvider);
      if (!context.mounted) return;
      showTopToast(context, 'Хүсэлт цуцлагдлаа.', kind: TopToastKind.success);
    } catch (e) {
      if (!context.mounted) return;
      showTopToast(context, apiErrorMessage(e), kind: TopToastKind.error);
    }
  }

  Future<void> _termsAction(BuildContext context, WidgetRef ref,
      AuctionRequest r, String action) async {
    final String? note;
    final String path;
    Map<String, dynamic>? body;
    switch (action) {
      case 'accept':
        note = await showDialog<String>(
          context: context,
          builder: (_) => const _NoteDialog(
            title: 'Нөхцөлийг зөвшөөрөх үү?',
            message: 'Зөвшөөрсний дараа зохион байгуулагч дуудлагыг нийтэлнэ. '
                'Олгох дүн нь ирсэн саналын тооноос хамаарна.',
            confirmLabel: 'Зөвшөөрөх',
          ),
        );
        path = 'accept';
      case 'revise':
        note = await showDialog<String>(
          context: context,
          builder: (_) => const _NoteDialog(
            title: 'Засвар хүсэх',
            message: 'Ямар засвар хэрэгтэйг бичнэ үү.',
            hint: 'Жишээ: эхлэх үнийг өөрчилнө үү',
            field: true,
            required: true,
            confirmLabel: 'Илгээх',
          ),
        );
        path = 'revise';
        if (note != null) body = {'note': note};
      default:
        note = await showDialog<String>(
          context: context,
          builder: (_) => const _NoteDialog(
            title: 'Татгалзах уу?',
            message: 'Татгалзвал энэ дуудлага цуцлагдах бөгөөд буцаах '
                'боломжгүй.',
            hint: 'Шалтгаан (заавал биш)',
            field: true,
            danger: true,
            confirmLabel: 'Татгалзах',
          ),
        );
        path = 'decline';
        if (note != null) {
          body = note.isEmpty ? <String, dynamic>{} : {'reason': note};
        }
    }
    if (note == null) return;
    try {
      await ref
          .read(dioProvider)
          .post('/auction-requests/${r.id}/terms/$path', data: body);
      ref.invalidate(myRequestsProvider);
      if (!context.mounted) return;
      showTopToast(
          context,
          switch (action) {
            'accept' => 'Нөхцөлийг зөвшөөрлөө.',
            'revise' => 'Засварын хүсэлт илгээгдлээ.',
            _ => 'Та нөхцөлөөс татгалзлаа.',
          },
          kind: TopToastKind.success);
    } catch (e) {
      if (!context.mounted) return;
      showTopToast(context, apiErrorMessage(e), kind: TopToastKind.error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final history = ref.watch(myRequestsProvider);
    final wide = Breakpoints.isWide(context);
    // Хөвөгч навын доор сүүлийн картын товч (жишээ нь «Засвар хүсэх») нуугдахгүй
    // байхаар home-той ижил NavMetrics-ийн дээр нэмэлт зай үлдээнэ.
    final bottom = wide ? 40.0 : NavMetrics.bottomInset(context) + 32;

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: PageFrame(
          maxWidth: 720,
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, 12, 16, bottom),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text('Дуудлага зохион байгуулах',
                    style: text.headlineMedium),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  'Өөрийн бараагаа бусад хэрэглэгчдэд дуудлага худалдаагаар зарна',
                  style: TextStyle(fontSize: 15, color: AppColors.muted),
                ),
              ),
              const SizedBox(height: 16),
              _ProcessStepper(
                  active: overallStep(history.valueOrNull ?? const [])),
              const SizedBox(height: 16),
              _NewRequestCard(onTap: () => _openForm(context)),
              const SizedBox(height: 28),
              history.when(
                skipLoadingOnReload: true,
                loading: () => const Column(children: [
                  Skeleton(height: 72, radius: 16),
                  SizedBox(height: 8),
                  Skeleton(height: 72, radius: 16),
                ]),
                error: (e, _) => Column(children: [
                  Text(apiErrorMessage(e),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => ref.invalidate(myRequestsProvider),
                    child: const Text('Дахин оролдох'),
                  ),
                ]),
                data: (list) => list.isEmpty
                    ? Column(children: [
                        _EmptyCta(onTap: () => _openForm(context)),
                        const SizedBox(height: 28),
                        const _HowItWorks(),
                      ])
                    : GroupSection(
                        title: 'Миний хүсэлтүүд',
                        children: [
                          for (final r in list)
                            _RequestRow(
                              item: r,
                              onEdit: r.canEdit
                                  ? () => _openForm(context, edit: r)
                                  : null,
                              onCancel: () =>
                                  unawaited(_cancel(context, ref, r)),
                              onTerms: (a) =>
                                  unawaited(_termsAction(context, ref, r, a)),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Шинэ хүсэлт илгээх том карт.
class _NewRequestCard extends StatelessWidget {
  const _NewRequestCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Шинэ хүсэлт илгээх',
      child: AnimatedPressable(
        onPressed: onTap,
        scale: 0.985,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.accent,
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child:
                  const Icon(LucideIcons.plus, size: 24, color: Colors.white),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Шинэ хүсэлт илгээх',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: Colors.white)),
                  SizedBox(height: 2),
                  Text('Бид хянаад 1–2 хоногт хариу өгнө',
                      style: TextStyle(fontSize: 13, color: Color(0xCCFFFFFF))),
                ],
              ),
            ),
            const Icon(LucideIcons.chevronRight, size: 20, color: Colors.white),
          ]),
        ),
      ),
    );
  }
}

/// Үйл явцын 5 алхам — нягт хэвтээ stepper.
class _ProcessStepper extends StatelessWidget {
  const _ProcessStepper({this.active});

  /// Идэвхтэй алхам (0..4), 5 = бүгд дууссан, null = хүсэлт байхгүй.
  final int? active;

  static const _steps = [
    (LucideIcons.send, 'Хүсэлт илгээх'),
    (LucideIcons.searchCheck, 'Хянагдах'),
    (LucideIcons.fileCheck, 'Нөхцөл зөвшөөрөх'),
    (LucideIcons.gavel, 'Зарлагдах'),
    (LucideIcons.wallet, 'Төлбөр авах'),
  ];

  Widget _stepDot(int i) {
    final a = active;
    final done = a != null && i < a;
    final current = a != null && i == a;
    final future = a != null && i > a;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done
            ? AppColors.accent
            : future
                ? AppColors.fill
                : AppColors.accent.withValues(alpha: 0.14),
        border: current ? Border.all(color: AppColors.accent, width: 2) : null,
      ),
      child: Icon(done ? LucideIcons.check : _steps[i].$1,
          size: 18,
          color: done
              ? Colors.white
              : future
                  ? AppColors.muted
                  : AppColors.accent),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < _steps.length; i++)
              Expanded(
                child: Column(children: [
                  _stepDot(i),
                  const SizedBox(height: 6),
                  Text('${i + 1}. ${_steps[i].$2}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 11,
                          height: 1.25,
                          fontWeight: FontWeight.w500,
                          color: AppColors.ink)),
                ]),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Нөхцөл, олгох дүнг зохион байгуулагчтай тохиролцоно.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, height: 1.35, color: AppColors.muted),
        ),
      ]),
    );
  }
}

/// Хүсэлт байхгүй үеийн том урилга.
class _EmptyCta extends StatelessWidget {
  const _EmptyCta({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(children: [
        Icon(LucideIcons.packagePlus, size: 36, color: AppColors.accent),
        const SizedBox(height: 10),
        Text('Анхны хүсэлтээ илгээгээрэй',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: AppColors.ink)),
        const SizedBox(height: 6),
        Text('Барааныхаа зураг, тайлбарыг илгээхэд л хангалттай.',
            textAlign: TextAlign.center,
            style:
                TextStyle(fontSize: 14, height: 1.35, color: AppColors.muted)),
        const SizedBox(height: 16),
        PrimaryButton(label: 'Хүсэлт илгээх', onPressed: onTap),
      ]),
    );
  }
}

/// Хүсэлт байхгүй үед — үйл явцын 3 алхам.
class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  static const _steps = [
    'Барааныхаа мэдээллийг илгээнэ',
    'Бид хянаж, шаардлагатай бол холбогдоно',
    'Зөвшөөрөгдвөл дуудлага худалдаанд гарна',
  ];

  @override
  Widget build(BuildContext context) {
    return GroupSection(
      title: 'Хэрхэн явагддаг вэ',
      children: [
        for (var i = 0; i < _steps.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.accent.withValues(alpha: 0.14),
                ),
                child: Text('${i + 1}',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.accent)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(_steps[i],
                    style: TextStyle(
                        fontSize: 16, height: 1.3, color: AppColors.ink)),
              ),
            ]),
          ),
      ],
    );
  }
}

Color _toneColor(StatusTone t) => switch (t) {
      StatusTone.success => AppColors.success,
      StatusTone.danger => AppColors.danger,
      StatusTone.warn => AppColors.warn,
      StatusTone.info => const Color(0xFF0A84FF),
      StatusTone.muted => AppColors.muted,
    };

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.request);

  final AuctionRequest request;

  @override
  Widget build(BuildContext context) {
    final color = _toneColor(requestBadgeTone(request));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(
        requestBadgeLabel(request),
        style:
            TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }
}

class _RequestRow extends StatelessWidget {
  const _RequestRow({
    required this.item,
    required this.onCancel,
    required this.onTerms,
    this.onEdit,
  });

  final AuctionRequest item;
  final VoidCallback onCancel;
  final void Function(String action) onTerms;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final note = item.adminNote?.trim() ?? '';
    final meta = TextStyle(fontSize: 13, height: 1.4, color: AppColors.muted);
    final actionStyle = TextButton.styleFrom(
      minimumSize: const Size(44, 36),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
    );
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink),
                ),
              ),
              const SizedBox(width: 12),
              _StatusPill(item),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            [
              if (item.category != null) item.category!,
              if (item.startPrice != null) formatMnt(item.startPrice!),
              DateFormat('yyyy.MM.dd').format(item.createdAt.toLocal()),
            ].join(' · '),
            style: meta,
          ),
          if (requestHint(item).isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(requestHint(item),
                style: meta.copyWith(
                    color: _toneColor(requestBadgeTone(item)),
                    fontWeight: FontWeight.w500)),
          ],
          if (note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.only(left: 10),
              decoration: BoxDecoration(
                border: Border(
                    left: BorderSide(color: AppColors.borderHi, width: 2)),
              ),
              child: Text('“$note”',
                  style: meta.copyWith(fontStyle: FontStyle.italic)),
            ),
          ],
          if ((item.ownerNote ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Таны тэмдэглэл: “${item.ownerNote!.trim()}”',
                style: meta.copyWith(fontStyle: FontStyle.italic)),
          ],
          if (item.awaitingTerms && item.auction != null) ...[
            const SizedBox(height: 12),
            _TermsCard(
                request: item, auction: item.auction!, onAction: onTerms),
          ],
          if (item.auction != null &&
              item.auction!.isActive &&
              item.status == 'confirmed') ...[
            const SizedBox(height: 12),
            _AgreedTerms(request: item, auction: item.auction!),
            const SizedBox(height: 8),
            _AuctionProgress(auction: item.auction!),
          ],
          if (item.auction?.settlement != null) ...[
            const SizedBox(height: 12),
            _SettlementCard(settlement: item.auction!.settlement!),
          ],
          if (onEdit != null || item.canCancel)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(children: [
                if (onEdit != null)
                  TextButton(
                    onPressed: onEdit,
                    style: actionStyle.copyWith(
                        foregroundColor:
                            WidgetStatePropertyAll(AppColors.accent)),
                    child: Text(
                        item.status == 'draft' ? 'Засаад илгээх' : 'Засах'),
                  ),
                const Spacer(),
                if (item.canCancel)
                  TextButton(
                    onPressed: onCancel,
                    style: actionStyle.copyWith(
                        foregroundColor:
                            WidgetStatePropertyAll(AppColors.danger)),
                    child: const Text('Цуцлах'),
                  ),
              ]),
            ),
          if (onEdit == null && !item.canCancel) const SizedBox(height: 4),
        ],
      ),
    );
    if (onEdit == null) return content;
    return Semantics(
      button: true,
      label: item.title,
      child: AnimatedPressable(onPressed: onEdit, scale: 0.99, child: content),
    );
  }
}

/// Эзэнд харуулах нөхцөлийн карт: огноо, үнэ, хувь, баталгаа, таамаглал.
class _TermsCard extends StatelessWidget {
  const _TermsCard(
      {required this.request, required this.auction, required this.onAction});

  final AuctionRequest request;
  final OwnerAuction auction;
  final void Function(String action) onAction;

  @override
  Widget build(BuildContext context) {
    final a = auction;
    final df = DateFormat('yyyy.MM.dd HH:mm');
    final deadline = request.confirmDeadline;
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
                width: 112,
                child: Text(k,
                    style: TextStyle(fontSize: 13, color: AppColors.muted))),
            Expanded(
                child: Text(v,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: AppColors.ink))),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Дуудлагын нөхцөл',
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.ink)),
        if (deadline != null) ...[
          const SizedBox(height: 2),
          Text(
              'Шийдэх хугацаа: ${deadlineText(deadline, DateTime.now())} '
              '(${df.format(deadline.toLocal())} хүртэл)',
              style: TextStyle(fontSize: 12, color: AppColors.warn)),
        ],
        const SizedBox(height: 12),
        if (a.startsAt != null) row('Эхлэх', df.format(a.startsAt!.toLocal())),
        if (a.endsAt != null) row('Дуусах', df.format(a.endsAt!.toLocal())),
        row('Эхлэх үнэ', mntText(a.startPrice)),
        row('Үнийн алхам', mntText(a.increment)),
        const Divider(height: 20),
        Text(bidShareFormula(a.sellerSharePct, a.bidValueMnt),
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.ink)),
        const SizedBox(height: 4),
        Text('Эцсийн үнэ бүхэлдээ танд',
            style: TextStyle(fontSize: 14, color: AppColors.ink)),
        if (a.guaranteeMnt > 0) ...[
          const SizedBox(height: 4),
          Text('Баталгаат доод дүн: ${mntText(a.guaranteeMnt)}',
              style: TextStyle(fontSize: 14, color: AppColors.ink)),
        ],
        if (desiredPriceText(request, a) != null) ...[
          const SizedBox(height: 4),
          Text(desiredPriceText(request, a)!,
              style: TextStyle(fontSize: 14, color: AppColors.ink)),
        ],
        if (a.estimates.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Таамаглалт олгох дүн',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted)),
          const SizedBox(height: 4),
          for (final e in a.estimates)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(estimateText(e),
                  style: TextStyle(fontSize: 14, color: AppColors.ink)),
            ),
          Text('Таамаг нь бодит дүнтэй зөрж болно.',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ],
        const SizedBox(height: 14),
        PrimaryButton(label: 'Зөвшөөрөх', onPressed: () => onAction('accept')),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(
            child: TextButton(
                onPressed: () => onAction('revise'),
                child: const Text('Засвар хүсэх')),
          ),
          Expanded(
            child: TextButton(
                onPressed: () => onAction('decline'),
                style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                child: const Text('Татгалзах')),
          ),
        ]),
      ]),
    );
  }
}

/// Эзэн зөвшөөрсний дараа үлдэх, тохиролцсон нөхцөлийн товч хураангуй.
class _AgreedTerms extends StatelessWidget {
  const _AgreedTerms({required this.request, required this.auction});

  final AuctionRequest request;
  final OwnerAuction auction;

  @override
  Widget build(BuildContext context) {
    final a = auction;
    final desired = desiredPriceText(request, a);
    final style = TextStyle(fontSize: 13, height: 1.4, color: AppColors.ink);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.fill,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Тохиролцсон нөхцөл',
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.muted)),
        const SizedBox(height: 4),
        Text(agreedShareText(a.sellerSharePct, a.bidValueMnt),
            style: style.copyWith(fontWeight: FontWeight.w600)),
        if (a.guaranteeMnt > 0)
          Text('Баталгаат доод дүн: ${mntText(a.guaranteeMnt)}', style: style),
        if (desired != null) Text(desired, style: style),
      ]),
    );
  }
}

/// Товлогдсон / явагдаж буй дуудлагын бодит явц.
class _AuctionProgress extends StatelessWidget {
  const _AuctionProgress({required this.auction});

  final OwnerAuction auction;

  @override
  Widget build(BuildContext context) {
    final a = auction;
    Widget stat(String k, String v) => Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(k, style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 2),
            Text(v,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.fill,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(a.status == 'live' ? 'Явагдаж байна' : 'Товлогдсон',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.accent)),
        const SizedBox(height: 8),
        Row(children: [
          stat('Санал', '${a.bidCount}'),
          stat('Одоогийн үнэ', mntText(a.currentPrice)),
        ]),
        const SizedBox(height: 10),
        Text('Одоогийн тооцоолсон дүн',
            style: TextStyle(fontSize: 12, color: AppColors.muted)),
        Text(mntText(a.currentPayoutMnt),
            style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppColors.ink)),
        TextButton(
          onPressed: () => context.push('/auctions/${a.id}'),
          style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(44, 32),
              alignment: Alignment.centerLeft),
          child: const Text('Дуудлагыг харах'),
        ),
      ]),
    );
  }
}

/// Дууссан дуудлагын олголтын задаргаа ба төлөв.
class _SettlementCard extends StatelessWidget {
  const _SettlementCard({required this.settlement});

  final OwnerSettlement settlement;

  @override
  Widget build(BuildContext context) {
    final s = settlement;
    final color = _toneColor(settlementTone(s.status));
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Олголтын тооцоо',
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.ink)),
        const SizedBox(height: 8),
        for (final l in payoutBreakdown(s))
          Padding(
            padding: EdgeInsets.only(bottom: 4, top: l.total ? 6 : 0),
            child: Row(children: [
              Expanded(
                  child: Text(l.label,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight:
                              l.total ? FontWeight.w700 : FontWeight.w400,
                          color: AppColors.ink))),
              Text(mntText(l.amountMnt),
                  style: TextStyle(
                      fontSize: l.total ? 16 : 14,
                      fontWeight: l.total ? FontWeight.w700 : FontWeight.w500,
                      color: AppColors.ink)),
            ]),
          ),
        const SizedBox(height: 6),
        Text(settlementStatusLabel(s.status),
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w600, color: color)),
        if (s.status == 'paid') ...[
          if (s.paidAt != null)
            Text(DateFormat('yyyy.MM.dd HH:mm').format(s.paidAt!.toLocal()),
                style: TextStyle(fontSize: 12, color: AppColors.muted)),
          if ((s.payoutNote ?? '').trim().isNotEmpty)
            Text('Тэмдэглэл: ${s.payoutNote!.trim()}',
                style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ],
      ]),
    );
  }
}

/// Баталгаажуулах / тэмдэглэл авах dialog. Буцаах утга: null = болих,
/// '' = тэмдэглэлгүй баталгаажуулсан, бусад = тэмдэглэл.
class _NoteDialog extends StatefulWidget {
  const _NoteDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    this.hint,
    this.field = false,
    this.required = false,
    this.danger = false,
  });

  final String title, message, confirmLabel;
  final String? hint;
  final bool field, required, danger;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final v = _ctrl.text.trim();
    if (widget.required && v.isEmpty) {
      setState(() => _error = 'Тэмдэглэл бичнэ үү.');
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.message),
          if (widget.field) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              maxLines: 3,
              maxLength: 500,
              decoration:
                  InputDecoration(hintText: widget.hint, errorText: _error),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Болих')),
        TextButton(
          onPressed: _submit,
          style: widget.danger
              ? TextButton.styleFrom(foregroundColor: AppColors.danger)
              : null,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Маягт
// ---------------------------------------------------------------------------

/// Цифрыг мянгатаар бүлэглэж харуулна (1 250 000). Утга нь зөвхөн цифр.
class _ThousandsFormatter extends TextInputFormatter {
  static String group(String digits) {
    final b = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) b.write(' ');
      b.write(digits[i]);
    }
    return b.toString();
  }

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final text = group(digits);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

class _RequestFormPage extends ConsumerStatefulWidget {
  const _RequestFormPage({this.initial});

  /// Засах ноорог (эсвэл мэдээлэл дутуу хүсэлт). null бол шинэ хүсэлт.
  final AuctionRequest? initial;

  @override
  ConsumerState<_RequestFormPage> createState() => _RequestFormPageState();
}

class _RequestFormPageState extends ConsumerState<_RequestFormPage> {
  static const _quickDates = [
    'Энэ долоо хоногт',
    'Дараа долоо хоногт',
    'Хамаагүй',
  ];

  late final _title = TextEditingController(text: widget.initial?.title);
  late final _description =
      TextEditingController(text: widget.initial?.description);
  late final _price = TextEditingController(
      text: widget.initial?.startPrice == null
          ? ''
          : _ThousandsFormatter.group('${widget.initial!.startPrice}'));
  late final _preferred =
      TextEditingController(text: widget.initial?.preferredDate);
  late final _other = TextEditingController(text: widget.initial?.otherInfo);

  final _titleFocus = FocusNode();
  final _descFocus = FocusNode();
  final _priceFocus = FocusNode();

  late String? _category = widget.initial?.category;
  bool _loading = false;
  int _shake = 0;
  String? _formError;

  // Талбар бүрийн алдааг зөвхөн нэг удаа орхисны дараа эсвэл илгээх үед үзүүлнэ.
  bool _titleTouched = false;
  bool _descTouched = false;
  bool _priceTouched = false;

  bool get _editing => widget.initial != null;

  String get _priceDigits => _price.text.replaceAll(RegExp(r'\D'), '');

  String? get _titleError =>
      _titleTouched ? RequestValidators.title(_title.text) : null;
  String? get _descError =>
      _descTouched ? RequestValidators.description(_description.text) : null;
  String? get _priceError =>
      _priceTouched ? RequestValidators.startPrice(_priceDigits) : null;

  bool get _dirty {
    final i = widget.initial;
    String v(String? s) => (s ?? '').trim();
    return v(_title.text) != v(i?.title) ||
        v(_description.text) != v(i?.description) ||
        _priceDigits != (i?.startPrice?.toString() ?? '') ||
        v(_preferred.text) != v(i?.preferredDate) ||
        v(_other.text) != v(i?.otherInfo) ||
        _category != i?.category;
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    for (final c in [_title, _description, _price, _preferred, _other]) {
      c.addListener(_rebuild);
    }
    _titleFocus.addListener(() {
      if (!_titleFocus.hasFocus) setState(() => _titleTouched = true);
    });
    _descFocus.addListener(() {
      if (!_descFocus.hasFocus) setState(() => _descTouched = true);
    });
    _priceFocus.addListener(() {
      if (!_priceFocus.hasFocus) setState(() => _priceTouched = true);
    });
  }

  @override
  void dispose() {
    for (final c in [_title, _description, _price, _preferred, _other]) {
      c.dispose();
    }
    _titleFocus.dispose();
    _descFocus.dispose();
    _priceFocus.dispose();
    super.dispose();
  }

  bool _validate() {
    setState(() {
      _titleTouched = _descTouched = _priceTouched = true;
      _formError = null;
    });
    final ok = RequestValidators.title(_title.text) == null &&
        RequestValidators.description(_description.text) == null &&
        RequestValidators.startPrice(_priceDigits) == null;
    if (!ok) setState(() => _shake++);
    return ok;
  }

  Future<void> _submit({required bool draft}) async {
    if (!_validate()) return;
    setState(() => _loading = true);
    String? opt(TextEditingController c) {
      final v = c.text.trim();
      return v.isEmpty ? null : v;
    }

    final body = {
      'title': _title.text.trim(),
      'description': _description.text.trim(),
      if (_category != null) 'category': _category,
      if (_priceDigits.isNotEmpty) 'startPrice': int.parse(_priceDigits),
      if (opt(_preferred) != null) 'preferredDate': opt(_preferred),
      if (opt(_other) != null) 'otherInfo': opt(_other),
    };
    try {
      final dio = ref.read(dioProvider);
      if (_editing) {
        await dio.patch('/auction-requests/${widget.initial!.id}',
            data: {...body, if (!draft) 'submit': true});
      } else {
        await dio.post('/auction-requests',
            data: {...body, if (draft) 'draft': true});
      }
      ref.invalidate(myRequestsProvider);
      if (!mounted) return;
      FocusScope.of(context).unfocus();
      Navigator.of(context).pop(draft
          ? 'Ноорог хадгалагдлаа.'
          : 'Хүсэлт илгээгдлээ. Бид хянаад холбогдоно.');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _formError = apiErrorMessage(e);
        _shake++;
      });
    }
  }

  Future<void> _close() async {
    FocusScope.of(context).unfocus();
    if (!_dirty || _loading) {
      Navigator.of(context).pop();
      return;
    }
    final leave = await showAppSheet<bool>(
      context,
      builder: (ctx) => const _DiscardSheet(),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final wide = Breakpoints.isWide(context);
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_close());
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          centerTitle: true,
          automaticallyImplyLeading: false,
          leadingWidth: 92,
          leading: Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _close,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accent,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                textStyle: const TextStyle(fontSize: 17),
              ),
              child: const Text('Болих'),
            ),
          ),
          title: Text(_editing ? 'Хүсэлт засах' : 'Шинэ хүсэлт'),
        ),
        bottomNavigationBar: _ActionBar(
          loading: _loading,
          draftLabel: widget.initial?.status == 'info_requested'
              ? 'Хадгалах'
              : 'Ноорог болгож хадгалах',
          onSend: () => _submit(draft: false),
          onDraft: () => _submit(draft: true),
        ),
        body: PageFrame(
          maxWidth: 720,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(16, 8, 16, wide ? 40 : 24),
            children: [
              ErrorBanner(message: _formError, shakeToken: _shake),
              const _SectionTitle('Бараа'),
              _FieldCard(
                label: 'Барааны нэр',
                required: true,
                error: _titleError,
                child: _plainField(
                  controller: _title,
                  focusNode: _titleFocus,
                  hint: 'Жишээ: iPhone 15 Pro 256GB',
                  maxLength: 120,
                  textInputAction: TextInputAction.next,
                ),
              ),
              const SizedBox(height: 12),
              _FieldCard(
                label: 'Ангилал',
                child: AppChoiceChips<String>(
                  options: [
                    for (final c
                        in ref.watch(requestCategoriesProvider).valueOrNull ??
                            _categories)
                      ChipOption(c, c)
                  ],
                  selected: _category,
                  onSelected: (v) {
                    if (_loading) return;
                    FocusScope.of(context).unfocus();
                    setState(() => _category = v == _category ? null : v);
                  },
                ),
              ),
              const SizedBox(height: 12),
              _FieldCard(
                label: 'Тайлбар',
                required: true,
                error: _descError,
                footer: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '${_description.text.characters.length} / 4000',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ),
                child: _plainField(
                  controller: _description,
                  focusNode: _descFocus,
                  hint: 'Байдал, жил, дутагдал, багцад юу орохыг бичнэ үү',
                  maxLines: 8,
                  minLines: 4,
                  maxLength: 4000,
                ),
              ),
              const _SectionTitle('Үнэ ба хугацаа'),
              _FieldCard(
                label: 'Хүссэн эхлэх үнэ',
                error: _priceError,
                child: Row(children: [
                  Expanded(
                    child: _plainField(
                      controller: _price,
                      focusNode: _priceFocus,
                      hint: '0',
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(12),
                        _ThousandsFormatter(),
                      ],
                    ),
                  ),
                  Text('₮',
                      style: TextStyle(fontSize: 17, color: AppColors.muted)),
                ]),
              ),
              const SizedBox(height: 12),
              _FieldCard(
                label: 'Тохиромжтой хугацаа',
                footer: Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final q in _quickDates)
                    _QuickChip(
                      label: q,
                      selected: _preferred.text.trim() == q,
                      onTap: _loading ? null : () => _preferred.text = q,
                    ),
                ]),
                child: _plainField(
                  controller: _preferred,
                  hint: 'Жишээ: 12 сарын 20-ны дотор',
                  maxLength: 120,
                ),
              ),
              const _SectionTitle('Нэмэлт'),
              _FieldCard(
                label: 'Нэмэлт мэдээлэл',
                child: _plainField(
                  controller: _other,
                  hint: 'Бидэнд мэдэгдэх өөр зүйл байвал бичнэ үү',
                  maxLines: 6,
                  minLines: 3,
                  maxLength: 2000,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _plainField({
    required TextEditingController controller,
    required String hint,
    FocusNode? focusNode,
    int? maxLength,
    int maxLines = 1,
    int? minLines,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    TextInputAction? textInputAction,
  }) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: !_loading,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      maxLength: maxLength,
      maxLines: maxLines,
      minLines: minLines,
      textInputAction: textInputAction,
      textCapitalization: keyboardType == null
          ? TextCapitalization.sentences
          : TextCapitalization.none,
      cursorColor: AppColors.accent,
      style: TextStyle(fontSize: 17, color: AppColors.ink),
      buildCounter:
          (_, {required currentLength, required isFocused, maxLength}) => null,
      decoration: InputDecoration.collapsed(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 17, color: AppColors.muted),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
      child: Text(text.toUpperCase(),
          style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
              color: AppColors.muted)),
    );
  }
}

/// Дээрээ тод шошготой, доор нь алдаа / нэмэлт зүйлтэй талбарын карт.
class _FieldCard extends StatelessWidget {
  const _FieldCard({
    required this.label,
    required this.child,
    this.required = false,
    this.error,
    this.footer,
  });

  final String label;
  final Widget child;
  final bool required;
  final String? error;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: error != null
            ? Color.alphaBlend(AppColors.dangerBg, AppColors.surface)
            : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
              TextSpan(children: [
                TextSpan(text: label),
                if (required)
                  TextSpan(
                      text: ' *', style: TextStyle(color: AppColors.danger)),
              ]),
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted)),
          const SizedBox(height: 8),
          child,
          if (footer != null) ...[const SizedBox(height: 10), footer!],
          if (error != null) ...[
            const SizedBox(height: 8),
            Text(error!,
                style: TextStyle(fontSize: 13, color: AppColors.danger)),
          ],
        ],
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({required this.label, required this.selected, this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: AnimatedPressable(
        onPressed: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.accent.withValues(alpha: 0.14)
                : AppColors.fill,
            borderRadius: BorderRadius.circular(100),
          ),
          child: Text(label,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: selected ? AppColors.accent : AppColors.inkSoft)),
        ),
      ),
    );
  }
}

/// Доор бэхлэгдсэн үйлдлийн мөр.
class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.loading,
    required this.draftLabel,
    required this.onSend,
    required this.onDraft,
  });

  final bool loading;
  final String draftLabel;
  final VoidCallback onSend;
  final VoidCallback onDraft;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border, width: 0.5)),
      ),
      child: SafeArea(
        top: false,
        // heightFactor: 1 — үгүй бол Align бүх өндрийг эзэлж маягтыг дарна.
        child: Align(
          heightFactor: 1,
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                PrimaryButton(
                  label: 'Илгээх',
                  loading: loading,
                  onPressed: loading ? null : onSend,
                ),
                TextButton(
                  onPressed: loading ? null : onDraft,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.accent,
                    minimumSize: const Size(44, 44),
                    textStyle: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  child: Text(draftLabel),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _DiscardSheet extends StatelessWidget {
  const _DiscardSheet();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 16 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Хадгалахгүй гарах уу?',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.displaySmall),
          const SizedBox(height: 8),
          Text(
            'Бичсэн зүйл тань устах болно.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.muted),
          ),
          const SizedBox(height: 20),
          PrimaryButton(
            label: 'Гарах',
            gradient: AppColors.dangerGradient,
            onPressed: () => Navigator.pop(context, true),
          ),
          const SizedBox(height: 8),
          SecondaryButton(
            label: 'Үргэлжлүүлэх',
            onPressed: () => Navigator.pop(context, false),
          ),
        ],
      ),
    );
  }
}

class _CancelSheet extends StatelessWidget {
  const _CancelSheet({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 16 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Хүсэлтийг цуцлах уу?',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.displaySmall),
          const SizedBox(height: 8),
          Text(
            '“$title” хүсэлт цуцлагдана. Үүнийг буцаах боломжгүй.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.muted),
          ),
          const SizedBox(height: 20),
          PrimaryButton(
            label: 'Цуцлах',
            gradient: AppColors.dangerGradient,
            onPressed: () => Navigator.pop(context, true),
          ),
          const SizedBox(height: 8),
          SecondaryButton(
            label: 'Болих',
            onPressed: () => Navigator.pop(context, false),
          ),
        ],
      ),
    );
  }
}
