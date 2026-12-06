// Хүсэлт, нөхцөл, олголтын цэвэр логик ба шинэ моделиудын задлалт.
import 'package:eduud/core/models.dart';
import 'package:eduud/features/admin/admin_api.dart';
import 'package:eduud/features/requests/request_logic.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _reqJson(String status, {Map<String, dynamic>? auction}) =>
    {
      'id': 'r1',
      'title': 'iPhone',
      'description': '',
      'status': status,
      'createdAt': '2026-11-01T00:00:00Z',
      if (auction != null) 'auction': auction,
    };

void main() {
  group('tokensPerBid (N = 3)', () {
    test('formula, share text and break-even', () {
      expect(perBidShareText(40, 650, tokensPerBid: 3), '780');
      expect(bidShareFormula(40, 650, tokensPerBid: 3),
          'Санал бүрээс танд: 40% × 650₮ × 3 эрх = 780₮');
      expect(agreedShareText(40, 650, tokensPerBid: 3),
          'Танд: 40% × 650₮ × 3 эрх = 780₮/санал');
      // N = 1 өөрчлөгдөөгүй
      expect(agreedShareText(40, 650, tokensPerBid: 1),
          'Танд: 40% × 650₮ = 260₮/санал');
      // 782 000 / (780 + 2) = 1000 яг
      expect(
          breakEvenBids(
              target: 782000, sharePct: 40, incrementMnt: 2, tokensPerBid: 3),
          1000);
      expect(
          breakEvenBids(
              target: 782001, sharePct: 40, incrementMnt: 2, tokensPerBid: 3),
          1001);
    });
  });

  group('breakEvenBids', () {
    test('ceil(target / (s*v/100 + алхам))', () {
      // 40% * 650 = 260 + 2 = 262; 700000 / 262 = 2671.8 -> 2672
      expect(
          breakEvenBids(target: 700000, sharePct: 40, incrementMnt: 2), 2672);
      // яг хуваагдвал нэмэхгүй: 262 * 100 = 26200
      expect(breakEvenBids(target: 26200, sharePct: 40, incrementMnt: 2), 100);
    });
    test('зорилт 0 бол 0, хуваагч 0 бол null', () {
      expect(breakEvenBids(target: 0, sharePct: 40, incrementMnt: 2), 0);
      expect(
          breakEvenBids(
              target: 100, sharePct: 0, incrementMnt: 0, bidValueMnt: 650),
          isNull);
    });
  });

  group('текст', () {
    test('нэг саналын хувь', () {
      expect(bidShareFormula(40, 650), 'Санал бүрээс танд: 40% × 650₮ = 260₮');
      expect(perBidShareText(33, 650), '214.5');
    });
    test('таамаглал', () {
      const e = PayoutEstimate(
          kind: 'fixed', bids: 500, finalPriceMnt: 1000, payoutMnt: 131000);
      expect(estimateText(e), '500 санал → ~131,000₮');
      const c = PayoutEstimate(
          kind: 'categoryAverage',
          bids: 1200,
          finalPriceMnt: 0,
          payoutMnt: 312000);
      expect(estimateText(c), startsWith('Ангиллын дундаж'));
    });
    test('ил тод байдлын мөр', () {
      expect(bidSpendText(100), '100 санал');
      expect(bidSpendText(0), isNull);
    });
    test('хугацаа', () {
      final now = DateTime(2026, 11, 30, 12);
      expect(deadlineText(now.add(const Duration(hours: 49)), now),
          '2 өдөр 1 цаг');
      expect(
          deadlineText(now.add(const Duration(minutes: 45)), now), '45 минут');
      expect(deadlineText(now.subtract(const Duration(minutes: 1)), now),
          'Хугацаа дууссан');
    });
  });

  group('төлөв', () {
    test('шошго ба өнгө', () {
      expect(AuctionRequest.statusLabel('awaiting_confirmation'),
          'Нөхцөл хүлээж байна');
      expect(AuctionRequest.statusLabel('confirmed'), 'Зөвшөөрсөн');
      expect(AuctionRequest.statusLabel('declined'), 'Та татгалзсан');
      expect(requestTone('declined'), StatusTone.danger);
      expect(requestTone('awaiting_confirmation'), StatusTone.warn);
      expect(settlementTone('paid'), StatusTone.success);
      expect(settlementStatusLabel('awaiting_buyer'), 'Ялагчийг хүлээж байна');
      expect(settlementStatusLabel('ready'), 'Шилжүүлэхэд бэлэн');
    });
    test('stepper-ийн алхам', () {
      int? step(String s, [Map<String, dynamic>? a]) =>
          requestStep(AuctionRequest.fromJson(_reqJson(s, auction: a)));
      expect(step('pending'), 1);
      expect(step('awaiting_confirmation'), 2);
      expect(step('rejected'), isNull);
      expect(step('confirmed'), 3);
      expect(step('confirmed', {'id': 'a', 'status': 'live'}), 3);
      expect(
          step('confirmed', {
            'id': 'a',
            'status': 'ended',
            'settlement': {'payoutMnt': 1, 'status': 'ready'},
          }),
          4);
      expect(
          step('confirmed', {
            'id': 'a',
            'status': 'settled',
            'settlement': {'payoutMnt': 1, 'status': 'paid'},
          }),
          5);
    });
  });

  group('моделийн задлалт', () {
    test('хуучин хүсэлт (шинэ талбаргүй)', () {
      final r = AuctionRequest.fromJson(_reqJson('pending'));
      expect(r.auction, isNull);
      expect(r.ownerNote, isNull);
      expect(r.confirmDeadline, isNull);
    });
    test('дуудлага, таамаглал, тооцоо', () {
      final r = AuctionRequest.fromJson(_reqJson('confirmed', auction: {
        'id': 'a1',
        'status': 'ended',
        'startPrice': 1000,
        'increment': 2,
        'sellerSharePct': 40,
        'guaranteeMnt': 0,
        'bidValueMnt': 650,
        'bidCount': 10,
        'currentPrice': 1020,
        'estimates': [
          {
            'kind': 'fixed',
            'bids': 500,
            'finalPriceMnt': 1000,
            'payoutMnt': 131000
          }
        ],
        'currentPayoutMnt': 2600,
        'settlement': {
          'payoutMnt': 3600,
          'status': 'paid',
          'paidAt': '2026-11-30T10:00:00Z',
          'payoutNote': 'банк',
          'bidShareMnt': 2600,
          'guaranteeTopupMnt': 0,
          'finalPriceCollectedMnt': 1000,
          'totalBids': 10,
        },
      }));
      final a = r.auction!;
      expect(a.estimates.single.payoutMnt, 131000);
      expect(a.settlement!.paidAt, isNotNull);
      final lines = payoutBreakdown(a.settlement!);
      // баталгааны нөхөлт 0 бол мөр гарахгүй
      expect(lines.map((l) => l.amountMnt), [2600, 1000, 3600]);
      expect(lines.last.total, isTrue);
    });
    test('AuctionDetail sellerId, bidValueMnt', () {
      final d = AuctionDetail.fromJson({
        'id': 'a',
        'title': 't',
        'currentPrice': 1,
        'increment': 1,
        'startsAt': '2026-11-30T00:00:00Z',
        'endsAt': '2026-11-30T01:00:00Z',
        'status': 'live',
        'sellerId': 'u9',
        'bidValueMnt': 650,
      });
      expect(d.sellerId, 'u9');
      expect(d.bidValueMnt, 650);
    });
    test('AdminStats settlements', () {
      final s = AdminStats.fromJson({
        'settlements': {
          'sellerPayoutsMnt': 100,
          'sellerPaidMnt': 40,
          'sellerReadyMnt': 60,
          'platformNetMnt': 77,
          'creditLiabilityMnt': 5,
        },
        'requests': {'awaitingConfirmation': 3},
      });
      expect(s.platformNetMnt, 77);
      expect(s.sellerReadyMnt, 60);
      expect(s.reqAwaitingConfirmation, 3);
      expect(AdminStats.fromJson({}).platformNetMnt, 0);
    });
  });

  group('requestBadgeLabel / desiredPriceText', () {
    AuctionRequest req(String status,
            {String? auctionStatus, String? settle, int? price = 1000000}) =>
        AuctionRequest(
          id: 'r',
          title: 't',
          description: 'd',
          status: status,
          startPrice: price,
          createdAt: DateTime(2026, 11, 1),
          auction: auctionStatus == null
              ? null
              : OwnerAuction(
                  id: 'a',
                  status: auctionStatus,
                  increment: 100,
                  sellerSharePct: 40,
                  settlement: settle == null
                      ? null
                      : OwnerSettlement(payoutMnt: 1, status: settle),
                ),
        );

    test('дуудлагагүй бол хүсэлтийн төлвийн шошго', () {
      expect(requestBadgeLabel(req('confirmed')),
          AuctionRequest.statusLabel('confirmed'));
      expect(requestBadgeLabel(req('pending')),
          AuctionRequest.statusLabel('pending'));
    });

    test('дуудлага/тооцооны төлвөөс гарна', () {
      expect(requestBadgeLabel(req('confirmed', auctionStatus: 'scheduled')),
          'Зарлагдсан');
      expect(requestBadgeLabel(req('confirmed', auctionStatus: 'live')),
          'Явагдаж буй');
      expect(
          requestBadgeLabel(req('confirmed',
              auctionStatus: 'ended', settle: 'awaiting_buyer')),
          'Төлбөр хүлээж буй');
      expect(
          requestBadgeLabel(
              req('confirmed', auctionStatus: 'ended', settle: 'ready')),
          'Олгоход бэлэн');
      expect(
          requestBadgeLabel(
              req('confirmed', auctionStatus: 'settled', settle: 'paid')),
          'Олгосон');
      expect(requestBadgeLabel(req('confirmed', auctionStatus: 'cancelled')),
          'Цуцлагдсан');
      expect(requestBadgeTone(req('confirmed', auctionStatus: 'live')),
          StatusTone.success);
    });

    test('дуудлага байсан ч татгалзсан/цуцалсан хүсэлт хэвээр', () {
      expect(requestBadgeLabel(req('declined', auctionStatus: 'cancelled')),
          AuctionRequest.statusLabel('declined'));
      // Тооцоогүй ended → хүсэлтийн төлөв
      expect(requestBadgeLabel(req('confirmed', auctionStatus: 'ended')),
          AuctionRequest.statusLabel('confirmed'));
    });

    test('stepper badge-тэй нийцнэ', () {
      expect(requestStep(req('confirmed', auctionStatus: 'live')), 3);
      expect(
          requestStep(req('confirmed',
              auctionStatus: 'ended', settle: 'awaiting_buyer')),
          4);
      expect(
          requestStep(
              req('confirmed', auctionStatus: 'settled', settle: 'paid')),
          5);
      expect(requestStep(req('confirmed', auctionStatus: 'cancelled')), isNull);
    });

    test('хүссэн үнэд хүрэх саналын тоо', () {
      // 1 000 000 / (40·650/100 + 100) = 1 000 000 / 360 → 2778
      final r = req('awaiting_confirmation', auctionStatus: 'draft');
      expect(desiredPriceText(r, r.auction!), 'Хүссэн дүнд: ≈ 2,778 санал');
      final none =
          req('awaiting_confirmation', auctionStatus: 'draft', price: 0);
      expect(desiredPriceText(none, none.auction!), isNull);
      expect(agreedShareText(40, 650), 'Танд: 40% × 650₮ = 260₮/санал');
    });
  });
}
