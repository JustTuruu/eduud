// API-ийн хариултуудын модель. Backend-ийн select талбаруудтай яг тааруулсан.

class UserProfile {
  final String id;
  final String phone;
  final String name;
  final String? avatarUrl;
  final String role;

  /// Санал илгээхэд ашиглагдах нийт эрх (төлбөртэй + урамшууллын).
  final int balance;

  /// Үүнээс бүртгүүлэхэд авсан урамшууллын эрх (худалдаж авах/шилжүүлэх боломжгүй).
  final int bonusTokens;

  /// Худалдан авалтын кредит (₮): дараагийн хожлын төлбөрөөс хасагдана.
  final int creditMnt;

  /// Зарцуулсан токены оноо (кредитээс ТУСДАА): «Шууд авах» хөнгөлөлтийн шатыг тогтооно.
  final int spentPoints;

  /// Одоо хүрсэн хөнгөлөлтийн шат (байхгүй бол null) ба дараагийн шат.
  final PointsTier? tier;
  final PointsTier? nextTier;

  UserProfile({
    required this.id,
    required this.phone,
    required this.name,
    this.avatarUrl,
    required this.role,
    required this.balance,
    this.bonusTokens = 0,
    this.creditMnt = 0,
    this.spentPoints = 0,
    this.tier,
    this.nextTier,
  });

  bool get isAdmin => role == 'admin';

  /// Нэг мөр: дараагийн шат «10% · 150 оноо»; дээд шатанд хүрсэн бол «20% · дээд».
  String get pointsHint => pointsHintText(tier, nextTier);

  factory UserProfile.fromJson(Map<String, dynamic> j) => UserProfile(
        id: j['id'] as String,
        phone: j['phone'] as String,
        name: j['name'] as String,
        avatarUrl: j['avatarUrl'] as String?,
        role: (j['role'] ?? 'user') as String,
        balance: (j['balance'] ?? 0) as int,
        bonusTokens: ((j['bonusTokens'] ?? 0) as num).toInt(),
        creditMnt: ((j['creditMnt'] ?? 0) as num).toInt(),
        spentPoints: ((j['spentPoints'] ?? 0) as num).toInt(),
        tier: PointsTier.tryParse(j['tier']),
        nextTier: PointsTier.tryParse(j['nextTier']),
      );
}

/// «Шууд авах» хөнгөлөлтийн шат: хувь ба шаардагдах оноо (дараагийн шатад remaining).
class PointsTier {
  final int pct;
  final int threshold;

  /// Дараагийн шатад хүрэхэд дутаж буй оноо (зөвхөн nextTier-д).
  final int? remaining;

  const PointsTier(
      {required this.pct, required this.threshold, this.remaining});

  static PointsTier? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final pct = raw['pct'];
    final th = raw['threshold'];
    if (pct is! num || th is! num) return null;
    final rem = raw['remaining'];
    return PointsTier(
      pct: pct.toInt(),
      threshold: th.toInt(),
      remaining: rem is num ? rem.toInt() : null,
    );
  }
}

/// Нэг мөр hint: дараагийн шат «10% · 150 оноо»; дээд шатанд хүрсэн бол «20% · дээд».
String pointsHintText(PointsTier? tier, PointsTier? next) {
  if (next != null) return '${next.pct}% · ${next.threshold} оноо';
  if (tier != null) return '${tier.pct}% · дээд';
  return '';
}

class Bidder {
  final String id;
  final String name;
  final String? avatarUrl;

  Bidder({required this.id, required this.name, this.avatarUrl});

  factory Bidder.fromJson(Map<String, dynamic> j) => Bidder(
        id: j['id'] as String,
        name: j['name'] as String,
        avatarUrl: j['avatarUrl'] as String?,
      );
}

/// Дуудлага худалдааны нэг шат (round): [startsAt, endsAt) ба тоолуурын урт.
class AuctionRound {
  final DateTime startsAt;
  final DateTime endsAt;
  final int durationSec;

  const AuctionRound({
    required this.startsAt,
    required this.endsAt,
    required this.durationSec,
  });

  factory AuctionRound.fromJson(Map<String, dynamic> j) => AuctionRound(
        startsAt: DateTime.parse(j['startsAt'] as String),
        endsAt: DateTime.parse(j['endsAt'] as String),
        durationSec: ((j['durationSec'] ?? 0) as num).toInt(),
      );
}

/// `rounds` талбарыг аюулгүй задлана: null/буруу бол null.
List<AuctionRound>? parseRounds(dynamic raw) {
  if (raw is! List) return null;
  try {
    return raw
        .map((e) => AuctionRound.fromJson(e as Map<String, dynamic>))
        .toList();
  } catch (_) {
    return null;
  }
}

class AuctionSummary {
  final String id;
  final String title;
  final List<String> images;
  final int currentPrice;
  final int bidCount;
  final DateTime startsAt;
  final DateTime endsAt;
  final String status;
  final Bidder? lastBidder;

  /// Нэг санал бүрээр өсөх үнэ (жагсаалтад ирэхгүй байж болно).
  final int? increment;

  /// Шатуудын хуваарь (байхгүй бол null — хуучин soft-close дүрэм).
  final List<AuctionRound>? rounds;

  /// Нэг төлбөртэй саналын үнэлгээ (₮); хуучин дуудлагад null.
  final int? bidValueMnt;

  /// «Шууд авах» үнэ (₮); байхгүй бол null.
  final int? buyNowPrice;

  AuctionSummary({
    required this.id,
    required this.title,
    required this.images,
    required this.currentPrice,
    required this.bidCount,
    required this.startsAt,
    required this.endsAt,
    required this.status,
    this.lastBidder,
    this.increment,
    this.rounds,
    this.bidValueMnt,
    this.buyNowPrice,
  });

  factory AuctionSummary.fromJson(Map<String, dynamic> j) => AuctionSummary(
        id: j['id'] as String,
        title: j['title'] as String,
        images: (j['images'] as List? ?? const []).cast<String>(),
        currentPrice: j['currentPrice'] as int,
        bidCount: (j['bidCount'] ?? 0) as int,
        startsAt: DateTime.parse(j['startsAt'] as String),
        endsAt: DateTime.parse(j['endsAt'] as String),
        status: j['status'] as String,
        lastBidder: j['lastBidder'] == null
            ? null
            : Bidder.fromJson(j['lastBidder'] as Map<String, dynamic>),
        increment: j['increment'] as int?,
        rounds: parseRounds(j['rounds']),
        bidValueMnt: (j['bidValueMnt'] as num?)?.toInt(),
        buyNowPrice: (j['buyNowPrice'] as num?)?.toInt(),
      );

  /// Realtime event ирэхэд өөрчлөгдөх талбаруудыг л шинэчилнэ.
  AuctionSummary copyWith({
    int? currentPrice,
    int? bidCount,
    DateTime? endsAt,
    Bidder? lastBidder,
    String? status,
  }) =>
      AuctionSummary(
        id: id,
        title: title,
        images: images,
        currentPrice: currentPrice ?? this.currentPrice,
        bidCount: bidCount ?? this.bidCount,
        startsAt: startsAt,
        endsAt: endsAt ?? this.endsAt,
        status: status ?? this.status,
        lastBidder: lastBidder ?? this.lastBidder,
        increment: increment,
        rounds: rounds,
        bidValueMnt: bidValueMnt,
        buyNowPrice: buyNowPrice,
      );
}

class BidItem {
  final String id;
  final int price;
  final DateTime createdAt;

  /// API саналыг хүлээн авсан цаг (UI-д харуулах); хуучин өгөгдөлд createdAt.
  final DateTime receivedAt;
  final Bidder user;

  BidItem(
      {required this.id,
      required this.price,
      required this.createdAt,
      required this.receivedAt,
      required this.user});

  factory BidItem.fromJson(Map<String, dynamic> j) {
    final createdAt = DateTime.parse(j['createdAt'] as String);
    return BidItem(
      id: j['id'] as String,
      price: j['price'] as int,
      createdAt: createdAt,
      receivedAt: DateTime.tryParse('${j['receivedAt'] ?? ''}') ?? createdAt,
      user: Bidder.fromJson(j['user'] as Map<String, dynamic>),
    );
  }
}

class AuctionDetail {
  final String id;
  final String title;
  final String description;
  final List<String> images;
  final int currentPrice;
  final int increment;
  final int bidCount;
  final DateTime startsAt;
  final DateTime endsAt;
  final String status;
  final Bidder? lastBidder;
  final List<BidItem> bids;
  final int serverTime;
  // Soft-close тохиргоо: сүүлийн softCloseSec секундэд үнэ ирвэл endsAt-г
  // extendSec секундээр сунгана (hardCloseAt-аас хэтрэхгүй).
  final int softCloseSec;
  final int extendSec;
  final DateTime? hardCloseAt;

  /// Нэг саналд зарцуулах эрхийн тоо (хуучин дуудлагад 1).
  final int bidTokenCost;

  /// Шатуудын хуваарь (байхгүй бол null — хуучин soft-close дүрэм).
  final List<AuctionRound>? rounds;

  /// Барааны эзний id (хүсэлтээс үүссэн дуудлагад; хуучинд null).
  final String? sellerId;

  /// Нэг төлбөртэй саналын үнэлгээ (₮); хуучин дуудлагад null.
  final int? bidValueMnt;

  /// «Шууд авах» үнэ (₮); байхгүй бол null.
  final int? buyNowPrice;

  AuctionDetail({
    required this.id,
    required this.title,
    required this.description,
    required this.images,
    required this.currentPrice,
    required this.increment,
    required this.bidCount,
    required this.startsAt,
    required this.endsAt,
    required this.status,
    this.lastBidder,
    required this.bids,
    required this.serverTime,
    this.softCloseSec = 0,
    this.extendSec = 0,
    this.hardCloseAt,
    this.bidTokenCost = 1,
    this.rounds,
    this.sellerId,
    this.bidValueMnt,
    this.buyNowPrice,
  });

  /// Зарлагдсан, эхлээгүй, үнэ тавигдсан үед л шууд авч болно (эзэн биш хэрэглэгчид).
  bool canBuyNow(String? meId) =>
      status == 'scheduled' &&
      (buyNowPrice ?? 0) > 0 &&
      meId != null &&
      sellerId != meId;

  factory AuctionDetail.fromJson(Map<String, dynamic> j) => AuctionDetail(
        id: j['id'] as String,
        title: j['title'] as String,
        description: (j['description'] ?? '') as String,
        images: (j['images'] as List? ?? const []).cast<String>(),
        currentPrice: j['currentPrice'] as int,
        increment: j['increment'] as int,
        bidCount: (j['bidCount'] ?? 0) as int,
        startsAt: DateTime.parse(j['startsAt'] as String),
        endsAt: DateTime.parse(j['endsAt'] as String),
        status: j['status'] as String,
        lastBidder: j['lastBidder'] == null
            ? null
            : Bidder.fromJson(j['lastBidder'] as Map<String, dynamic>),
        bids: (j['bids'] as List? ?? const [])
            .map((b) => BidItem.fromJson(b as Map<String, dynamic>))
            .toList(),
        serverTime:
            (j['serverTime'] ?? DateTime.now().millisecondsSinceEpoch) as int,
        softCloseSec: (j['softCloseSec'] ?? 0) as int,
        extendSec: (j['extendSec'] ?? 0) as int,
        hardCloseAt: j['hardCloseAt'] == null
            ? null
            : DateTime.parse(j['hardCloseAt'] as String),
        bidTokenCost: ((j['bidTokenCost'] as num?)?.toInt() ?? 1).clamp(1, 100),
        rounds: parseRounds(j['rounds']),
        sellerId: j['sellerId'] as String?,
        bidValueMnt: (j['bidValueMnt'] as num?)?.toInt(),
        buyNowPrice: (j['buyNowPrice'] as num?)?.toInt(),
      );

  AuctionDetail copyWith({
    int? currentPrice,
    int? bidCount,
    DateTime? endsAt,
    String? status,
    Bidder? lastBidder,
    List<BidItem>? bids,
  }) =>
      AuctionDetail(
        id: id,
        title: title,
        description: description,
        images: images,
        currentPrice: currentPrice ?? this.currentPrice,
        increment: increment,
        bidCount: bidCount ?? this.bidCount,
        startsAt: startsAt,
        endsAt: endsAt ?? this.endsAt,
        status: status ?? this.status,
        lastBidder: lastBidder ?? this.lastBidder,
        bids: bids ?? this.bids,
        serverTime: serverTime,
        softCloseSec: softCloseSec,
        extendSec: extendSec,
        hardCloseAt: hardCloseAt,
        bidTokenCost: bidTokenCost,
        rounds: rounds,
        sellerId: sellerId,
        bidValueMnt: bidValueMnt,
        buyNowPrice: buyNowPrice,
      );
}

/// Хожигдсон дуудлагад зарцуулсан төлбөртэй эрх ба үүнээс олсон кредит (₮).
class MyCredit {
  final int paidTokens;
  final int creditMnt;

  const MyCredit({required this.paidTokens, required this.creditMnt});

  factory MyCredit.fromJson(Map<String, dynamic> j) => MyCredit(
        paidTokens: ((j['paidTokens'] ?? 0) as num).toInt(),
        creditMnt: ((j['creditMnt'] ?? 0) as num).toInt(),
      );
}

class TokenPackage {
  final String id;
  final int tokens;
  final int priceMnt;

  TokenPackage(
      {required this.id, required this.tokens, required this.priceMnt});

  factory TokenPackage.fromJson(Map<String, dynamic> j) => TokenPackage(
        id: j['id'] as String,
        tokens: j['tokens'] as int,
        priceMnt: j['priceMnt'] as int,
      );
}

class WalletTx {
  final String id;
  final int amount;
  final String type;
  final String? note;
  final DateTime createdAt;

  WalletTx({
    required this.id,
    required this.amount,
    required this.type,
    this.note,
    required this.createdAt,
  });

  factory WalletTx.fromJson(Map<String, dynamic> j) => WalletTx(
        id: j['id'] as String,
        amount: j['amount'] as int,
        type: j['type'] as String,
        note: j['note'] as String?,
        createdAt: DateTime.parse(j['createdAt'] as String),
      );
}

class TopupInvoice {
  final String paymentId;
  final String invoiceId;
  final int amountMnt;

  /// Захиалгын төлбөрөөс хасагдсан худалдан авалтын кредит (₮); цэнэглэлтэд 0.
  final int creditApplied;
  final String? qrText;
  final String? qrImageUrl;
  final String? deeplink;

  TopupInvoice({
    required this.paymentId,
    required this.invoiceId,
    required this.amountMnt,
    this.creditApplied = 0,
    this.qrText,
    this.qrImageUrl,
    this.deeplink,
  });

  factory TopupInvoice.fromJson(Map<String, dynamic> j) => TopupInvoice(
        paymentId: j['paymentId'] as String,
        invoiceId: j['invoiceId'] as String,
        amountMnt: j['amountMnt'] as int,
        creditApplied: ((j['creditApplied'] ?? 0) as num).toInt(),
        qrText: j['qrText'] as String?,
        qrImageUrl: j['qrImageUrl'] as String?,
        deeplink: j['deeplink'] as String?,
      );
}

/// Санал хүсэлт. `id` нь backend-ийн enum утга — сервер лүү яг ийм байдлаар
/// илгээгдэнэ, `label` нь зөвхөн дэлгэцийн текст.
class FeedbackOption {
  const FeedbackOption(this.id, this.label);

  final String id;
  final String label;
}

abstract class FeedbackMeta {
  static const types = [
    FeedbackOption('bug', 'Алдаа'),
    FeedbackOption('idea', 'Санаа'),
    FeedbackOption('improvement', 'Сайжруулах зүйл'),
    FeedbackOption('complaint', 'Гомдол'),
    FeedbackOption('suggestion', 'Санал'),
    FeedbackOption('praise', 'Талархал'),
    FeedbackOption('other', 'Бусад'),
  ];

  static const categories = [
    FeedbackOption('design', 'Дүр төр'),
    FeedbackOption('ux', 'Ашиглахад ойлгомжтой эсэх'),
    FeedbackOption('performance', 'Ажиллах хурд'),
    FeedbackOption('reliability', 'Алдаа саатал'),
    FeedbackOption('usability', 'Хэрэглэхэд хялбар'),
    FeedbackOption('content', 'Мэдээлэл'),
    FeedbackOption('billing', 'Төлбөр'),
    FeedbackOption('general', 'Ерөнхий'),
  ];

  static const statuses = {
    'open': 'Хүлээгдэж байна',
    'reviewing': 'Хянагдаж байна',
    'resolved': 'Шийдвэрлэгдсэн',
    'closed': 'Дууссан',
  };

  static String typeLabel(String id) => types
      .firstWhere((t) => t.id == id,
          orElse: () => const FeedbackOption('', '—'))
      .label;

  static String categoryLabel(String id) => categories
      .firstWhere((c) => c.id == id,
          orElse: () => const FeedbackOption('', '—'))
      .label;

  static String statusLabel(String id) => statuses[id] ?? id;
}

class FeedbackItem {
  final String id;
  final String type;
  final String category;
  final String message;
  final String status;
  final String? adminNote;
  final DateTime createdAt;

  FeedbackItem({
    required this.id,
    required this.type,
    required this.category,
    required this.message,
    required this.status,
    this.adminNote,
    required this.createdAt,
  });

  factory FeedbackItem.fromJson(Map<String, dynamic> j) => FeedbackItem(
        id: j['id'] as String,
        type: j['type'] as String,
        category: j['category'] as String,
        message: j['message'] as String,
        status: (j['status'] ?? 'open') as String,
        adminNote: j['adminNote'] as String?,
        createdAt: DateTime.parse(j['createdAt'] as String),
      );
}

class OrderItem {
  final String id;
  final String auctionId;
  final int finalPrice;
  final DateTime payDeadline;
  final String status;
  final String auctionTitle;
  final List<String> auctionImages;

  /// Захиалгад хасагдсан худалдан авалтын кредит (₮) ба төлөх дүн.
  final int creditApplied;
  final int amountDue;

  /// «Шууд авсан» захиалга: хөнгөлөлт (₮) ба зарцуулсан оноо.
  final bool buyNow;
  final int discountMnt;
  final int pointsUsed;

  OrderItem({
    required this.id,
    required this.auctionId,
    required this.finalPrice,
    required this.payDeadline,
    required this.status,
    required this.auctionTitle,
    required this.auctionImages,
    this.creditApplied = 0,
    int? amountDue,
    this.buyNow = false,
    this.discountMnt = 0,
    this.pointsUsed = 0,
  }) : amountDue = amountDue ?? finalPrice - creditApplied;

  /// 0₮ (хуучин) захиалга төлбөр шаардахгүй.
  bool get needsPayment => status == 'pending' && finalPrice > 0;

  factory OrderItem.fromJson(Map<String, dynamic> j) {
    final auction = (j['auction'] ?? const {}) as Map<String, dynamic>;
    return OrderItem(
      id: j['id'] as String,
      auctionId: j['auctionId'] as String,
      finalPrice: j['finalPrice'] as int,
      payDeadline: DateTime.parse(j['payDeadline'] as String),
      status: j['status'] as String,
      auctionTitle: (auction['title'] ?? '') as String,
      auctionImages: (auction['images'] as List? ?? const []).cast<String>(),
      creditApplied: ((j['creditApplied'] ?? 0) as num).toInt(),
      amountDue: (j['amountDue'] as num?)?.toInt(),
      buyNow: j['buyNow'] == true,
      discountMnt: _num(j['discountMnt']),
      pointsUsed: _num(j['pointsUsed']),
    );
  }
}

/// Эзэнд харуулах таамаглалт дүн: N санал ирвэл эцсийн үнэ, олгох дүн.
class PayoutEstimate {
  final String kind; // fixed | categoryAverage
  final int bids;
  final int finalPriceMnt;
  final int payoutMnt;

  const PayoutEstimate({
    required this.kind,
    required this.bids,
    required this.finalPriceMnt,
    required this.payoutMnt,
  });

  bool get isCategoryAverage => kind == 'categoryAverage';

  factory PayoutEstimate.fromJson(Map<String, dynamic> j) => PayoutEstimate(
        kind: (j['kind'] ?? 'fixed').toString(),
        bids: _num(j['bids']),
        finalPriceMnt: _num(j['finalPriceMnt']),
        payoutMnt: _num(j['payoutMnt']),
      );
}

/// Дуудлага дууссаны дараах эзний тооцоо.
class OwnerSettlement {
  final int payoutMnt;

  /// awaiting_buyer | ready | paid
  final String status;
  final DateTime? paidAt;
  final String? payoutNote;
  final int bidShareMnt;
  final int guaranteeTopupMnt;
  final int finalPriceCollectedMnt;
  final int totalBids;

  const OwnerSettlement({
    required this.payoutMnt,
    required this.status,
    this.paidAt,
    this.payoutNote,
    this.bidShareMnt = 0,
    this.guaranteeTopupMnt = 0,
    this.finalPriceCollectedMnt = 0,
    this.totalBids = 0,
  });

  factory OwnerSettlement.fromJson(Map<String, dynamic> j) => OwnerSettlement(
        payoutMnt: _num(j['payoutMnt']),
        status: (j['status'] ?? 'awaiting_buyer').toString(),
        paidAt: _date(j['paidAt']),
        payoutNote: j['payoutNote'] as String?,
        bidShareMnt: _num(j['bidShareMnt']),
        guaranteeTopupMnt: _num(j['guaranteeTopupMnt']),
        finalPriceCollectedMnt: _num(j['finalPriceCollectedMnt']),
        totalBids: _num(j['totalBids']),
      );
}

/// Хүсэлтээс үүссэн дуудлага (эзний харах хэсэг).
class OwnerAuction {
  final String id;
  final String status;
  final String title;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final DateTime? hardCloseAt;
  final int startPrice;
  final int increment;
  final int sellerSharePct;
  final int guaranteeMnt;

  /// «Шууд авах» үнэ (нөхцөлийн нэг хэсэг); байхгүй бол null.
  final int? buyNowPrice;
  final int bidValueMnt;

  /// Нэг саналд зарцуулах эрхийн тоо (N).
  final int bidTokenCost;
  final int bidCount;
  final int currentPrice;
  final List<PayoutEstimate> estimates;
  final int currentPayoutMnt;
  final OwnerSettlement? settlement;

  const OwnerAuction({
    required this.id,
    required this.status,
    this.title = '',
    this.startsAt,
    this.endsAt,
    this.hardCloseAt,
    this.startPrice = 0,
    this.increment = 0,
    this.sellerSharePct = 40,
    this.guaranteeMnt = 0,
    this.buyNowPrice,
    this.bidValueMnt = 650,
    this.bidTokenCost = 1,
    this.bidCount = 0,
    this.currentPrice = 0,
    this.estimates = const [],
    this.currentPayoutMnt = 0,
    this.settlement,
  });

  bool get isActive => status == 'scheduled' || status == 'live';

  factory OwnerAuction.fromJson(Map<String, dynamic> j) => OwnerAuction(
        id: (j['id'] ?? '').toString(),
        status: (j['status'] ?? 'draft').toString(),
        title: (j['title'] ?? '').toString(),
        startsAt: _date(j['startsAt']),
        endsAt: _date(j['endsAt']),
        hardCloseAt: _date(j['hardCloseAt']),
        startPrice: _num(j['startPrice']),
        increment: _num(j['increment']),
        sellerSharePct:
            j['sellerSharePct'] == null ? 40 : _num(j['sellerSharePct']),
        guaranteeMnt: _num(j['guaranteeMnt']),
        buyNowPrice: j['buyNowPrice'] == null ? null : _num(j['buyNowPrice']),
        bidValueMnt: j['bidValueMnt'] == null ? 650 : _num(j['bidValueMnt']),
        bidTokenCost: j['bidTokenCost'] == null ? 1 : _num(j['bidTokenCost']),
        bidCount: _num(j['bidCount']),
        currentPrice: _num(j['currentPrice']),
        estimates: [
          for (final e in (j['estimates'] as List? ?? const []))
            if (e is Map) PayoutEstimate.fromJson(Map<String, dynamic>.from(e)),
        ],
        currentPayoutMnt: _num(j['currentPayoutMnt']),
        settlement: j['settlement'] is Map
            ? OwnerSettlement.fromJson(
                Map<String, dynamic>.from(j['settlement'] as Map))
            : null,
      );
}

int _num(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;

DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse('$v');

/// Дуудлага худалдаа зохион байгуулах хүсэлт (UC-05).
class AuctionRequest {
  final String id;
  final String title;
  final String description;
  final String? category;
  final int? startPrice;

  /// Эзний санал болгосон «шууд авах» үнэ (заавал биш).
  final int? buyNowPrice;
  final String? preferredDate;
  final String? otherInfo;
  final String status;
  final String? adminNote;
  final DateTime createdAt;
  final DateTime? updatedAt;

  /// Нөхцөлийг зөвшөөрөх эцсийн хугацаа (awaiting_confirmation үед).
  final DateTime? confirmDeadline;

  /// Эзний засвар хүссэн / татгалзсан тэмдэглэл.
  final String? ownerNote;

  /// Хүсэлтээс үүссэн дуудлага (байхгүй бол null).
  final OwnerAuction? auction;

  AuctionRequest({
    required this.id,
    required this.title,
    required this.description,
    this.category,
    this.startPrice,
    this.buyNowPrice,
    this.preferredDate,
    this.otherInfo,
    required this.status,
    this.adminNote,
    required this.createdAt,
    this.updatedAt,
    this.confirmDeadline,
    this.ownerNote,
    this.auction,
  });

  /// Төлөв → монгол шошго.
  static const statusLabels = {
    'draft': 'Ноорог',
    'pending': 'Хүлээгдэж байна',
    'reviewing': 'Хянагдаж байна',
    'info_requested': 'Мэдээлэл дутуу',
    'approved': 'Зөвшөөрөгдсөн',
    'rejected': 'Татгалзсан',
    'cancelled': 'Цуцлагдсан',
    'awaiting_confirmation': 'Нөхцөл хүлээж байна',
    'confirmed': 'Зөвшөөрсөн',
    'declined': 'Та татгалзсан',
  };

  static String statusLabel(String s) => statusLabels[s] ?? s;

  /// Хэрэглэгч цуцалж болох төлвүүд.
  bool get canCancel =>
      status == 'draft' || status == 'pending' || status == 'info_requested';

  /// Хэрэглэгч засаж болох төлвүүд (backend: draft, info_requested).
  bool get canEdit => status == 'draft' || status == 'info_requested';

  /// Эзэн нөхцөлийг шийдэх ёстой эсэх.
  bool get awaitingTerms => status == 'awaiting_confirmation';

  factory AuctionRequest.fromJson(Map<String, dynamic> j) => AuctionRequest(
        id: j['id'] as String,
        title: j['title'] as String,
        description: (j['description'] ?? '') as String,
        category: j['category'] as String?,
        startPrice: (j['startPrice'] as num?)?.toInt(),
        buyNowPrice: (j['buyNowPrice'] as num?)?.toInt(),
        preferredDate: j['preferredDate'] as String?,
        otherInfo: j['otherInfo'] as String?,
        status: (j['status'] ?? 'pending') as String,
        adminNote: j['adminNote'] as String?,
        createdAt: DateTime.parse(j['createdAt'] as String),
        updatedAt: j['updatedAt'] == null
            ? null
            : DateTime.parse(j['updatedAt'] as String),
        confirmDeadline: _date(j['confirmDeadline']),
        ownerNote: j['ownerNote'] as String?,
        auction: j['auction'] is Map
            ? OwnerAuction.fromJson(
                Map<String, dynamic>.from(j['auction'] as Map))
            : null,
      );
}
