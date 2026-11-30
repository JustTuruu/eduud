// Хүсэлт, нөхцөл, олголтын цэвэр (UI-гүй) логик: тоо томьёо, текст, төлвийн
// харгалзаа. Backend-ийн RevenueRules-тэй ижил бүхэл тоон арифметик.
import 'package:intl/intl.dart';

import '../../core/models.dart';

/// Нэг төлбөртэй саналын үнэлгээ (₮) — backend BID_VALUE_MNT-тэй ижил.
const kBidValueMnt = 650;

final _grp = NumberFormat('#,###', 'en');

/// 1 250 000₮ хэлбэрээр (мянгатын таслалтай).
String mntText(num amount) => '${_grp.format(amount.round())}₮';

/// Нэг саналаас эзэнд ногдох дүн (₮) = s·v/100 (бутархай байж болно).
double perBidShareMnt(int sharePct, int bidValueMnt) =>
    sharePct * bidValueMnt / 100;

/// 260 эсвэл 214.5 — бүхэл бол цэг үгүй.
String perBidShareText(int sharePct, int bidValueMnt) {
  final v = perBidShareMnt(sharePct, bidValueMnt);
  return v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);
}

/// "Санал бүрээс танд: 40% × 650₮ = 260₮".
String bidShareFormula(int sharePct, int bidValueMnt) =>
    'Санал бүрээс танд: $sharePct% × ${mntText(bidValueMnt)} = '
    '${perBidShareText(sharePct, bidValueMnt)}₮';

/// "Санал бүрээс танд 40% × 650₮ = 260₮" (нөхцөл зөвшөөрсний дараах товч мөр).
String agreedShareText(int sharePct, int bidValueMnt) =>
    'Санал бүрээс танд $sharePct% × ${mntText(bidValueMnt)} = '
    '${perBidShareText(sharePct, bidValueMnt)}₮';

/// Зорилтот дүнд хүрэх саналын тоо: N* = ceil(target / (s·v/100 + алхам)).
/// Бүхэл тоон арифметик (backend breakEvenBids). Зорилт ≤ 0 бол 0;
/// нэг саналын дүн 0 бол null.
int? breakEvenBids({
  required int target,
  required int sharePct,
  required int incrementMnt,
  int bidValueMnt = kBidValueMnt,
}) {
  if (target <= 0) return 0;
  final perBidHundredths =
      sharePct * bidValueMnt + 100 * (incrementMnt < 0 ? 0 : incrementMnt);
  if (perBidHundredths <= 0) return null;
  return (target * 100 + perBidHundredths - 1) ~/ perBidHundredths;
}

/// Эзний хүссэн үнэд хүрэх саналын тоог тайлбарласан мөр:
/// «Таны хүссэн 1 000 000₮-д хүрэхэд ≈ 2 500 санал хэрэгтэй».
/// Хүссэн үнэ байхгүй/0 эсвэл тооцох боломжгүй бол null.
String? desiredPriceText(AuctionRequest r, OwnerAuction a) {
  final price = r.startPrice ?? 0;
  if (price <= 0) return null;
  final n = breakEvenBids(
      target: price,
      sharePct: a.sellerSharePct,
      incrementMnt: a.increment,
      bidValueMnt: a.bidValueMnt);
  if (n == null || n <= 0) return null;
  return 'Таны хүссэн ${mntText(price)}-д хүрэхэд ≈ ${_grp.format(n)} санал хэрэгтэй';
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
      PayoutLine(
          'Саналын хувь (${_grp.format(s.totalBids)} санал)', s.bidShareMnt),
      PayoutLine('Ялагчийн төлсөн эцсийн үнэ', s.finalPriceCollectedMnt),
      if (s.guaranteeTopupMnt > 0)
        PayoutLine('Баталгааны нөхөлт', s.guaranteeTopupMnt),
      PayoutLine('Нийт олгох дүн', s.payoutMnt, total: true),
    ];

/// Тооцооны төлөв → монгол тайлбар.
String settlementStatusLabel(String s) => switch (s) {
      'awaiting_buyer' => 'Ялагчийн төлбөрийг хүлээж байна',
      'ready' => 'Танд шилжүүлэхэд бэлэн',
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
      return ('Ялагчийн төлбөр хүлээж буй', StatusTone.warn);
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
      return 'Ноорог хадгалагдсан — засаад илгээнэ үү.';
    case 'pending':
      return 'Хүсэлт хүлээн авлаа. Зохион байгуулагч удахгүй хянана.';
    case 'reviewing':
      return 'Зохион байгуулагч хянаж байна.';
    case 'info_requested':
      return 'Нэмэлт мэдээлэл шаардлагатай — засаад дахин илгээнэ үү.';
    case 'approved':
      return (r.ownerNote ?? '').trim().isNotEmpty
          ? 'Таны засварын хүсэлтийг зохион байгуулагч хянаж, нөхцөлийг шинэчилнэ.'
          : 'Зөвшөөрөгдлөө. Зохион байгуулагч нөхцөлөө тань илгээнэ.';
    case 'awaiting_confirmation':
      return 'Нөхцөлийг хянаж, шийдвэрээ өгнө үү.';
    case 'confirmed':
      if (a != null && a.settlement != null) {
        return settlementStatusLabel(a.settlement!.status);
      }
      if (a != null && a.status == 'live') return 'Дуудлага явагдаж байна.';
      if (a != null && a.status == 'scheduled') {
        return 'Нөхцөл зөвшөөрөгдсөн. Дуудлага удахгүй зарлагдана.';
      }
      if (a != null && (a.status == 'ended' || a.status == 'settled')) {
        return 'Дуудлага дууссан. Тооцоо хийгдэж байна.';
      }
      return 'Та нөхцөлийг зөвшөөрсөн. Зохион байгуулагч дуудлагыг нийтэлнэ.';
    case 'declined':
      return 'Та нөхцөлөөс татгалзсан тул дуудлага цуцлагдсан.';
    case 'rejected':
      return 'Уучлаарай, энэ удаа хүсэлт татгалзагдлаа.';
    case 'cancelled':
      return 'Та энэ хүсэлтийг цуцалсан.';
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

/// Ил тод байдлын мөр: "Нийт N санал · оролцогчид нийт ≈ X₮ зарцуулсан".
/// Нэг саналын үнэлгээ мэдэгдэхгүй (хуучин дуудлага) бол null.
String? bidSpendText(int bidCount, int? bidValueMnt) {
  if (bidValueMnt == null || bidCount <= 0) return null;
  return 'Нийт ${_grp.format(bidCount)} санал · оролцогчид нийт '
      '≈ ${mntText(bidCount * bidValueMnt)} зарцуулсан';
}
