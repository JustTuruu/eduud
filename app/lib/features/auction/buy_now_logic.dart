// «Шууд авах»-ын цэвэр логик (UI-аас хараат бус): шат сонголт, дүн, тайлбар.

/// Хөнгөлөлтийн нэг шат: backend-ийн `GET /auctions/{id}/buy-now` дахь `tiers[]`.
class BuyNowTier {
  final int pct;
  final int threshold;
  final int discountMnt;
  final int payMnt;
  final bool eligible;

  const BuyNowTier({
    required this.pct,
    required this.threshold,
    required this.discountMnt,
    required this.payMnt,
    required this.eligible,
  });

  factory BuyNowTier.fromJson(Map<String, dynamic> j) => BuyNowTier(
        pct: _int(j['pct']),
        threshold: _int(j['threshold']),
        discountMnt: _int(j['discountMnt']),
        payMnt: _int(j['payMnt']),
        eligible: j['eligible'] == true,
      );
}

/// Шууд авах боломж + шат бүрийн тооцоо + хэрэглэгчийн оноо.
class BuyNowQuote {
  final bool available;

  /// Боломжгүй бол шалтгаан (NOT_SET | NOT_SCHEDULED | STARTED | OWN_AUCTION).
  final String? reason;
  final int? price;
  final int spentPoints;

  /// Хамгийн сайн авч болох шатны хувь (байхгүй бол null).
  final int? bestTier;
  final List<BuyNowTier> tiers;

  const BuyNowQuote({
    required this.available,
    this.reason,
    this.price,
    this.spentPoints = 0,
    this.bestTier,
    this.tiers = const [],
  });

  factory BuyNowQuote.fromJson(Map<String, dynamic> j) => BuyNowQuote(
        available: j['available'] == true,
        reason: j['reason'] as String?,
        price: (j['price'] as num?)?.toInt(),
        spentPoints: _int(j['spentPoints']),
        bestTier: (j['bestTier'] as num?)?.toInt(),
        tiers: [
          for (final t in (j['tiers'] as List? ?? const []))
            if (t is Map) BuyNowTier.fromJson(Map<String, dynamic>.from(t)),
        ],
      );
}

/// Сонгосон шатаар гарах дүн: хөнгөлөлт, төлөх, зарцуулах/үлдэх оноо.
class BuyNowSummary {
  final int price;
  final int discountMnt;
  final int payMnt;
  final int pointsUsed;
  final int pointsLeft;

  const BuyNowSummary({
    required this.price,
    required this.discountMnt,
    required this.payMnt,
    required this.pointsUsed,
    required this.pointsLeft,
  });
}

/// Анхны сонголт: хамгийн сайн шат (байхгүй бол null = хөнгөлөлтгүй).
int? defaultTierPct(BuyNowQuote q) {
  final best = q.bestTier;
  if (best == null) return null;
  final ok = q.tiers.any((t) => t.pct == best && t.eligible);
  return ok ? best : null;
}

/// Чип дарахад: оноо хүрэхгүй шат идэвхгүй (өөрчлөхгүй), сонгосон шатыг дахин дарвал болино.
int? toggleTier(BuyNowQuote q, int? current, int pct) {
  final t = q.tiers.where((e) => e.pct == pct);
  if (t.isEmpty || !t.first.eligible) return current;
  return current == pct ? null : pct;
}

/// Сонгосон хувиар тооцоо; тохирох шат байхгүй/оноо хүрэхгүй бол хөнгөлөлтгүй.
BuyNowSummary summarize(BuyNowQuote q, int? pct) {
  final price = q.price ?? 0;
  BuyNowTier? tier;
  if (pct != null) {
    for (final t in q.tiers) {
      if (t.pct == pct && t.eligible) tier = t;
    }
  }
  final discount = tier?.discountMnt ?? 0;
  final used = tier?.threshold ?? 0;
  final left = q.spentPoints - used;
  return BuyNowSummary(
    price: price,
    discountMnt: discount,
    payMnt: price - discount,
    pointsUsed: used,
    pointsLeft: left < 0 ? 0 : left,
  );
}

/// POST /auctions/{id}/buy-now body: tierPct = 0 нь хөнгөлөлтгүй (байхгүй бол сервер хамгийн сайн шатыг сонгоно).
Map<String, dynamic> buyNowBody(int? pct) => {'tierPct': pct ?? 0};

/// Боломжгүй шалтгааны богино текст.
String buyNowUnavailableText(String? reason) => switch (reason) {
      'OWN_AUCTION' => 'Таны бараа',
      'STARTED' || 'NOT_SCHEDULED' => 'Эхэлсэн',
      _ => 'Боломжгүй',
    };

int _int(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
