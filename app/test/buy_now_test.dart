import 'package:eduud/core/models.dart';
import 'package:eduud/features/auction/buy_now_logic.dart';
import 'package:eduud/features/requests/request_logic.dart';
import 'package:flutter_test/flutter_test.dart';

BuyNowQuote quote(int points) {
  const tiers = [
    (5, 50, 32500),
    (10, 150, 97500),
    (15, 300, 100000),
    (20, 500, 200000)
  ];
  return BuyNowQuote.fromJson({
    'available': true,
    'price': 1000000,
    'spentPoints': points,
    'bestTier': points >= 500
        ? 20
        : points >= 300
            ? 15
            : points >= 150
                ? 10
                : points >= 50
                    ? 5
                    : null,
    'tiers': [
      for (final t in tiers)
        {
          'pct': t.$1,
          'threshold': t.$2,
          'discountMnt': t.$3,
          'payMnt': 1000000 - t.$3,
          'eligible': points >= t.$2,
        }
    ],
  });
}

void main() {
  group('tier selection', () {
    test('default is best eligible tier, null without points', () {
      expect(defaultTierPct(quote(160)), 10);
      expect(defaultTierPct(quote(10)), isNull);
      expect(defaultTierPct(quote(600)), 20);
    });

    test('toggle: ineligible ignored, lower allowed, same deselects', () {
      final q = quote(160);
      expect(toggleTier(q, 10, 20), 10); // оноо хүрэхгүй
      expect(toggleTier(q, 10, 5), 5); // доод шат сонгож болно
      expect(toggleTier(q, 5, 5), isNull); // дахин дарвал болино
      expect(toggleTier(q, null, 10), 10);
    });

    test('summary computes discount, pay and points', () {
      final s = summarize(quote(160), 10);
      expect(s.discountMnt, 97500);
      expect(s.payMnt, 902500);
      expect(s.pointsUsed, 150);
      expect(s.pointsLeft, 10);
    });

    test('summary without tier or with ineligible tier has no discount', () {
      final none = summarize(quote(160), null);
      expect(none.discountMnt, 0);
      expect(none.payMnt, 1000000);
      expect(none.pointsUsed, 0);
      final bad = summarize(quote(160), 20);
      expect(bad.discountMnt, 0);
      expect(bad.pointsLeft, 160);
    });

    test('body sends 0 for no discount', () {
      expect(buyNowBody(null), {'tierPct': 0});
      expect(buyNowBody(15), {'tierPct': 15});
    });
  });

  group('display helpers', () {
    test('points hint shows next tier or max', () {
      expect(pointsHintText(null, const PointsTier(pct: 5, threshold: 50)),
          '5% · 50 оноо');
      expect(
          pointsHintText(const PointsTier(pct: 10, threshold: 150),
              const PointsTier(pct: 15, threshold: 300)),
          '15% · 300 оноо');
      expect(pointsHintText(const PointsTier(pct: 20, threshold: 500), null),
          '20% · дээд');
      expect(pointsHintText(null, null), '');
    });

    test('owner terms text and seller payout hint', () {
      expect(buyNowText(null), isNull);
      expect(buyNowText(0), isNull);
      expect(buyNowText(500000), 'Шууд авах: 500,000₮');
      expect(sellerPayoutHint('500000'), contains('400,000₮'));
      expect(sellerPayoutHint(''), isNull);
    });

    test('unavailable text', () {
      expect(buyNowUnavailableText('OWN_AUCTION'), 'Таны бараа');
      expect(buyNowUnavailableText('NOT_SET'), 'Боломжгүй');
    });
  });

  group('model parsing', () {
    test('user profile points and tiers', () {
      final u = UserProfile.fromJson({
        'id': 'u',
        'phone': '1',
        'name': 'n',
        'balance': 3,
        'spentPoints': 160,
        'tier': {'pct': 10, 'threshold': 150},
        'nextTier': {'pct': 15, 'threshold': 300, 'remaining': 140},
      });
      expect(u.spentPoints, 160);
      expect(u.tier!.pct, 10);
      expect(u.nextTier!.remaining, 140);
      expect(u.pointsHint, '15% · 300 оноо');
      final old = UserProfile.fromJson(
          {'id': 'u', 'phone': '1', 'name': 'n', 'balance': 0});
      expect(old.spentPoints, 0);
      expect(old.tier, isNull);
    });

    test('auction detail buy now availability', () {
      Map<String, dynamic> j(String status, {int? price, String? seller}) => {
            'id': 'a',
            'title': 't',
            'currentPrice': 100,
            'increment': 5,
            'startsAt': '2026-12-01T00:00:00.000Z',
            'endsAt': '2026-12-02T00:00:00.000Z',
            'status': status,
            'buyNowPrice': price,
            'sellerId': seller,
          };
      expect(AuctionDetail.fromJson(j('scheduled', price: 500)).canBuyNow('me'),
          isTrue);
      expect(AuctionDetail.fromJson(j('live', price: 500)).canBuyNow('me'),
          isFalse);
      expect(AuctionDetail.fromJson(j('scheduled')).canBuyNow('me'), isFalse);
      expect(
          AuctionDetail.fromJson(j('scheduled', price: 500, seller: 'me'))
              .canBuyNow('me'),
          isFalse);
      expect(AuctionDetail.fromJson(j('scheduled', price: 500)).canBuyNow(null),
          isFalse);
    });

    test('order buy-now fields and owner buyNowPrice', () {
      final o = OrderItem.fromJson({
        'id': 'o',
        'auctionId': 'a',
        'finalPrice': 900,
        'payDeadline': '2026-12-02T00:00:00.000Z',
        'status': 'pending',
        'auction': {'title': 't', 'images': []},
        'buyNow': true,
        'discountMnt': 100,
        'pointsUsed': 150,
      });
      expect(o.buyNow, isTrue);
      expect(o.discountMnt, 100);
      expect(o.pointsUsed, 150);
      expect(OwnerAuction.fromJson({'id': 'a', 'buyNowPrice': 700}).buyNowPrice,
          700);
      expect(OwnerAuction.fromJson({'id': 'a'}).buyNowPrice, isNull);
    });
  });
}
