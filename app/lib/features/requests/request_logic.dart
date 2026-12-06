// Хүсэлт, нөхцөл, олголтын цэвэр (UI-гүй) логик: тоо томьёо, текст, төлвийн
// харгалзаа. Backend-ийн RevenueRules-тэй ижил бүхэл тоон арифметик.
import 'package:intl/intl.dart';

import '../../core/models.dart';

/// Нэг төлбөртэй саналын үнэлгээ (₮) — backend BID_VALUE_MNT-тэй ижил.
const kBidValueMnt = 650;

final _grp = NumberFormat('#,###', 'en');

/// 1 250 000₮ хэлбэрээр (мянгатын таслалтай).
String mntText(num amount) => '${_grp.format(amount.round())}₮';

/// Нэг саналаас эзэнд ногдох дүн (₮) = s·v·N/100 (бутархай байж болно).
/// N = нэг саналд зарцуулах эрхийн тоо (анхдагч 1).
double perBidShareMnt(int sharePct, int bidValueMnt, {int tokensPerBid = 1}) =>
    sharePct * bidValueMnt * _tokens(tokensPerBid) / 100;

int _tokens(int n) => n < 1 ? 1 : n;

/// 260 эсвэл 214.5 — бүхэл бол цэг үгүй.
String perBidShareText(int sharePct, int bidValueMnt, {int tokensPerBid = 1}) {
  final v = perBidShareMnt(sharePct, bidValueMnt, tokensPerBid: tokensPerBid);
  return v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);
}

/// "40% × 650₮" (N = 1) эсвэл "40% × 650₮ × 3 эрх" (N > 1) — томьёоны зүүн тал.
String _shareTerms(int sharePct, int bidValueMnt, int tokensPerBid) {
  final n = _tokens(tokensPerBid);
  final base = '$sharePct% × ${mntText(bidValueMnt)}';
  return n > 1 ? '$base × $n эрх' : base;
}

/// "Санал бүрээс танд: 40% × 650₮ = 260₮"; N > 1 бол
/// "Санал бүрээс танд: 40% × 650₮ × 3 эрх = 780₮".
String bidShareFormula(int sharePct, int bidValueMnt, {int tokensPerBid = 1}) =>
    'Санал бүрээс танд: ${_shareTerms(sharePct, bidValueMnt, tokensPerBid)} = '
    '${perBidShareText(sharePct, bidValueMnt, tokensPerBid: tokensPerBid)}₮';

/// "Танд: 40% × 650₮ = 260₮/санал" — хэрэглэгчийн дэлгэцийн товч мөр;
/// N > 1 бол "Танд: 40% × 650₮ × 3 эрх = 780₮/санал".
String agreedShareText(int sharePct, int bidValueMnt, {int tokensPerBid = 1}) =>
    'Танд: ${_shareTerms(sharePct, bidValueMnt, tokensPerBid)} = '
    '${perBidShareText(sharePct, bidValueMnt, tokensPerBid: tokensPerBid)}₮/санал';

/// Зорилтот дүнд хүрэх саналын тоо: N* = ceil(target / (s·v·N/100 + алхам)).
/// Бүхэл тоон арифметик (backend breakEvenBids). Зорилт ≤ 0 бол 0;
/// нэг саналын дүн 0 бол null.
int? breakEvenBids({
  required int target,
  required int sharePct,
  required int incrementMnt,
  int bidValueMnt = kBidValueMnt,
  int tokensPerBid = 1,
}) {
  if (target <= 0) return 0;
  final perBidHundredths = sharePct * bidValueMnt * _tokens(tokensPerBid) +
      100 * (incrementMnt < 0 ? 0 : incrementMnt);
  if (perBidHundredths <= 0) return null;
  return (target * 100 + perBidHundredths - 1) ~/ perBidHundredths;
}

/// Эзний хүссэн үнэд хүрэх саналын тоог тайлбарласан мөр:
/// «Хүссэн дүнд: ≈ 2 500 санал».
/// Хүссэн үнэ байхгүй/0 эсвэл тооцох боломжгүй бол null.
String? desiredPriceText(AuctionRequest r, OwnerAuction a) {
  final price = r.startPrice ?? 0;
  if (price <= 0) return null;
  final n = breakEvenBids(
      target: price,
      sharePct: a.sellerSharePct,
      incrementMnt: a.increment,
      bidValueMnt: a.bidValueMnt,
      tokensPerBid: a.bidTokenCost);
  if (n == null || n <= 0) return null;
  return 'Хүссэн дүнд: ≈ ${_grp.format(n)} санал';
}

/// "500 санал → ~131 000₮" (ангиллын дундаж бол угтвартай).
String estimateText(PayoutEstimate e) {
  final base = '${_grp.format(e.bids)} санал → ~${mntText(e.payoutMnt)}';
  return e.isCategoryAverage ? 'Ангиллын дундаж: $base' : base;
}

/// Олголтын задаргаа (нэг мөр = шошго + дүн).
class PayoutLine {
  final String label;
  final int amountMnt;
  final bool total;
  const PayoutLine(this.label, this.amountMnt, {this.total = false});
}

/// Тооцооны мөрүүд: саналын хувь, эцсийн үнэ, баталгааны нөхөлт, нийт.
/// Баталгааны нөхөлт 0 бол мөрийг оруулахгүй.
List<PayoutLine> payoutBreakdown(OwnerSettlement s) => [
      PayoutLine('Саналын хувь', s.bidShareMnt),
      PayoutLine('Эцсийн үнэ', s.finalPriceCollectedMnt),
      if (s.guaranteeTopupMnt > 0) PayoutLine('Нөхөлт', s.guaranteeTopupMnt),
      PayoutLine('Нийт олгох', s.payoutMnt, total: true),
    ];

/// Тооцооны төлөв → монгол тайлбар.
String settlementStatusLabel(String s) => switch (s) {
      'awaiting_buyer' => 'Ялагчийг хүлээж байна',
      'ready' => 'Шилжүүлэхэд бэлэн',
      'paid' => 'Шилжүүлсэн',
      _ => s,
    };

/// Админы тооцооны төлөв → богино шошго.
String settlementAdminLabel(String s) => switch (s) {
      'awaiting_buyer' => 'Ялагчийг хүлээж буй',
      'ready' => 'Олгоход бэлэн',
      'paid' => 'Олгосон',
      _ => s,
    };

/// Төлвийн өнгөний утга — UI өөрийн өнгөөр харгалзуулна.
enum StatusTone { success, danger, warn, info, muted }

StatusTone requestTone(String status) => switch (status) {
      'approved' || 'confirmed' => StatusTone.success,
      'rejected' || 'declined' => StatusTone.danger,
      'pending' ||
      'info_requested' ||
      'awaiting_confirmation' =>
        StatusTone.warn,
      'reviewing' => StatusTone.info,
      _ => StatusTone.muted,
    };

StatusTone settlementTone(String status) => switch (status) {
      'paid' => StatusTone.success,
      'ready' => StatusTone.info,
      'awaiting_buyer' => StatusTone.warn,
      _ => StatusTone.muted,
    };

/// Хүсэлтийн картын badge-ийн шошго. Дуудлагатай (зөвшөөрсөн) хүсэлтэд
/// дуудлага/тооцооны төлвөөс гаргана; үгүй бол хүсэлтийн төлвийн шошго.
String requestBadgeLabel(AuctionRequest r) {
  final b = _auctionBadge(r);
  return b?.$1 ?? AuctionRequest.statusLabel(r.status);
}

/// Badge-ийн өнгө (шошготой нийцнэ).
StatusTone requestBadgeTone(AuctionRequest r) =>
    _auctionBadge(r)?.$2 ?? requestTone(r.status);

(String, StatusTone)? _auctionBadge(AuctionRequest r) {
  if (r.status == 'declined' ||
      r.status == 'rejected' ||
      r.status == 'cancelled') {
    return null;
  }
  final a = r.auction;
  if (a == null) return null;
  if (a.status == 'cancelled') return ('Цуцлагдсан', StatusTone.danger);
  final st = a.settlement?.status;
  switch (st) {
    case 'paid':
      return ('Олгосон', StatusTone.success);
    case 'ready':
      return ('Олгоход бэлэн', StatusTone.info);
    case 'awaiting_buyer':
      return ('Төлбөр хүлээж буй', StatusTone.warn);
  }
  return switch (a.status) {
    'scheduled' => ('Зарлагдсан', StatusTone.info),
    'live' => ('Явагдаж буй', StatusTone.success),
    _ => null,
  };
}

/// Хүсэлтийн төлвийг энгийн хэлээр тайлбарлана.
String requestHint(AuctionRequest r) {
  final a = r.auction;
  switch (r.status) {
    case 'draft':
      return 'Ноорог — илгээгээгүй';
    case 'pending':
      return 'Хүлээн авлаа';
    case 'reviewing':
      return 'Хянаж байна';
    case 'info_requested':
      return 'Мэдээлэл нэмж илгээнэ үү';
    case 'approved':
      return (r.ownerNote ?? '').trim().isNotEmpty
          ? 'Засвар хянагдаж байна'
          : 'Нөхцөл удахгүй ирнэ';
    case 'awaiting_confirmation':
      return 'Нөхцөлөө шийднэ үү';
    case 'confirmed':
      if (a != null && a.settlement != null) {
        return settlementStatusLabel(a.settlement!.status);
      }
      if (a != null && a.status == 'live') return 'Дуудлага явагдаж байна';
      if (a != null && a.status == 'scheduled') return 'Удахгүй зарлагдана';
      if (a != null && (a.status == 'ended' || a.status == 'settled')) {
        return 'Тооцоо хийгдэж байна';
      }
      return 'Удахгүй нийтлэгдэнэ';
    case 'declined':
      return 'Та татгалзсан';
    case 'rejected':
      return 'Татгалзагдсан';
    case 'cancelled':
      return 'Цуцалсан';
    default:
      return '';
  }
}

/// Үйл явцын алхмын индекс (0..4); 5 = бүгд дууссан. Идэвхгүй (татгалзсан,
/// цуцалсан) хүсэлтэд null.
///   0 Хүсэлт илгээх · 1 Хянагдах · 2 Нөхцөл зөвшөөрөх · 3 Зарлагдах · 4 Төлбөр авах
int? requestStep(AuctionRequest r) {
  final a = r.auction;
  switch (r.status) {
    case 'rejected':
    case 'cancelled':
    case 'declined':
      return null;
    case 'draft':
      return 0;
    case 'pending':
    case 'reviewing':
    case 'info_requested':
      return 1;
    case 'approved':
    case 'awaiting_confirmation':
      return 2;
    case 'confirmed':
      if (a != null && a.status == 'cancelled') return null;
      final st = a?.settlement;
      if (st != null) return st.status == 'paid' ? 5 : 4;
      if (a != null && (a.status == 'ended' || a.status == 'settled')) {
        return 4;
      }
      return 3;
    default:
      return 0;
  }
}

/// Бүх хүсэлтээс хамгийн ахисан идэвхтэй алхам (stepper-т). Байхгүй бол null.
int? overallStep(List<AuctionRequest> list) {
  int? best;
  for (final r in list) {
    final s = requestStep(r);
    if (s != null && (best == null || s > best)) best = s;
  }
  return best;
}

/// Нөхцөл зөвшөөрөх хугацаанд үлдсэн хугацаа: "1 өдөр 3 цаг", "45 минут",
/// дууссан бол "Хугацаа дууссан".
String deadlineText(DateTime deadline, DateTime now) {
  final d = deadline.difference(now);
  if (d.inMinutes <= 0) return 'Хугацаа дууссан';
  if (d.inHours < 1) return '${d.inMinutes} минут';
  if (d.inHours < 24) {
    final m = d.inMinutes - d.inHours * 60;
    return m == 0 ? '${d.inHours} цаг' : '${d.inHours} цаг $m минут';
  }
  final h = d.inHours - d.inDays * 24;
  return h == 0 ? '${d.inDays} өдөр' : '${d.inDays} өдөр $h цаг';
}

/// Ил тод байдлын мөр: "N санал" (нийт зарцуулсан мөнгийг харуулахгүй).
/// Санал байхгүй бол null.
String? bidSpendText(int bidCount) {
  if (bidCount <= 0) return null;
  return '${_grp.format(bidCount)} санал';
}

/// Эзэнд харуулах «Шууд авах: X₮» мөр (үнэ тавигдаагүй бол null).
String? buyNowText(int? price) =>
    price == null || price <= 0 ? null : 'Шууд авах: ${mntText(price)}';

/// Админы маягтад: шууд авах үнээс эзэнд олгох дүн (×0.8). Буруу/хоосон бол null.
String? sellerPayoutHint(String digits) {
  final p = int.tryParse(digits.trim());
  if (p == null || p <= 0) return null;
  return 'Эзэнд ${mntText(p * 80 ~/ 100)} (×0.8)';
}
