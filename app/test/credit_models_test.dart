// Худалдан авалтын кредит, урамшууллын эрх: моделийн parse.
import 'package:flutter_test/flutter_test.dart';
import 'package:eduud/core/models.dart';

void main() {
  test('UserProfile: bonusTokens, creditMnt (байхгүй бол 0)', () {
    final u = UserProfile.fromJson({
      'id': 'u',
      'phone': '99',
      'name': 'Бат',
      'balance': 8,
      'bonusTokens': 3,
      'creditMnt': 1950,
    });
    expect(u.balance, 8);
    expect(u.bonusTokens, 3);
    expect(u.creditMnt, 1950);
    final old = UserProfile.fromJson(
        {'id': 'u', 'phone': '99', 'name': 'Бат', 'balance': 1});
    expect(old.bonusTokens, 0);
    expect(old.creditMnt, 0);
  });

  test('OrderItem: creditApplied, amountDue; хуучин захиалга хэвийн', () {
    OrderItem o(Map<String, dynamic> extra) => OrderItem.fromJson({
          'id': 'o',
          'auctionId': 'a',
          'finalPrice': 5000,
          'payDeadline': '2026-01-01T00:00:00Z',
          'status': 'pending',
          'auction': <String, dynamic>{},
          // Хуучин шагналын захиалгын талбарууд ирсэн ч алдахгүй
          'prizePlace': 2,
          'prizeTitle': 'AirPods',
          ...extra,
        });
    final withCredit = o({'creditApplied': 1300, 'amountDue': 3700});
    expect(withCredit.creditApplied, 1300);
    expect(withCredit.amountDue, 3700);
    final plain = o({});
    expect(plain.creditApplied, 0);
    expect(plain.amountDue, 5000);
    expect(plain.needsPayment, isTrue);
  });

  test('OrderItem: 0₮ захиалга төлбөр шаардахгүй', () {
    final o = OrderItem.fromJson({
      'id': 'o',
      'auctionId': 'a',
      'finalPrice': 0,
      'payDeadline': '2026-01-01T00:00:00Z',
      'status': 'pending',
      'auction': <String, dynamic>{},
    });
    expect(o.needsPayment, isFalse);
  });

  test('TopupInvoice: creditApplied', () {
    final i = TopupInvoice.fromJson({
      'paymentId': 'p',
      'invoiceId': 'i',
      'amountMnt': 3700,
      'creditApplied': 1300,
    });
    expect(i.creditApplied, 1300);
    expect(
        TopupInvoice.fromJson(
                {'paymentId': 'p', 'invoiceId': 'i', 'amountMnt': 100})
            .creditApplied,
        0);
  });

  test('MyCredit parse', () {
    final c = MyCredit.fromJson({'paidTokens': 3, 'creditMnt': 1950});
    expect(c.paidTokens, 3);
    expect(c.creditMnt, 1950);
  });
}
