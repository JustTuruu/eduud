import 'package:eduud/core/models.dart';
import 'package:eduud/core/theme/app_theme.dart';
import 'package:eduud/features/auction/auction_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

List<BidItem> _bids(int n) => [
      for (var i = 0; i < n; i++)
        BidItem(
          id: 'b$i',
          price: 1000 + i,
          createdAt: DateTime(2020, 1, 2, 3, 4, 9),
          receivedAt: DateTime(2020, 1, 2, 3, 4, 5),
          user: Bidder(id: 'u$i', name: 'Хэрэглэгч $i'),
        ),
    ];

Widget _host(int n, {String? meId}) => MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: BidHistory(bids: _bids(n), meId: meId),
        ),
      ),
    );

void main() {
  testWidgets('30 санал 390px: өндөр хязгаарлагдаж, дотроо гүйлгэгдэнэ',
      (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(30));
    await tester.pumpAndSettle();

    final h = tester.getSize(find.byType(BidHistory)).height;
    expect(h, lessThanOrEqualTo(BidHistory.maxHeight));
    expect(
        find.text('01.02 03:04:05.000'), findsWidgets); // өнөөдөр биш → MM.dd
    expect(find.text('Хэрэглэгч 29'), findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(find.text('Хэрэглэгч 29'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('богино жагсаалтад хайрцаг агуулгаараа багтана', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(3));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(BidHistory)).height,
        lessThan(BidHistory.maxHeight / 2));
  });

  testWidgets('meId өгвөл өөрийн санал "Та" гэж тодорно', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(5, meId: 'u2'));
    await tester.pumpAndSettle();
    expect(find.text('Та'), findsOneWidget);
    expect(find.text('Хэрэглэгч 2'), findsNothing);
    expect(find.text('Хэрэглэгч 1'), findsOneWidget);
    final me = tester.widget<Text>(find.text('Та'));
    expect(me.style!.fontWeight, FontWeight.w600);
  });

  test('BidItem.fromJson: receivedAt байвал түүнийг, үгүй бол createdAt-г авна',
      () {
    final user = {'id': 'u', 'name': 'N'};
    final a = BidItem.fromJson({
      'id': 'b',
      'price': 1,
      'createdAt': '2026-11-18T10:00:02.000Z',
      'receivedAt': '2026-11-18T10:00:01.123Z',
      'user': user,
    });
    expect(a.receivedAt, DateTime.parse('2026-11-18T10:00:01.123Z'));
    expect(a.createdAt, DateTime.parse('2026-11-18T10:00:02.000Z'));
    final b = BidItem.fromJson({
      'id': 'b',
      'price': 1,
      'createdAt': '2026-11-18T10:00:02.000Z',
      'user': user,
    });
    expect(b.receivedAt, b.createdAt);
  });
}
