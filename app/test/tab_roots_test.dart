// Таб үндэс дэлгэцүүд: Нүүрийн хоосон хэсэг нуугдах, Явагдаж буй хоосон үеийн
// "Удахгүй эхлэх" хэсэг / "Дууссан дуудлагууд" товч, нэг хэлбэрийн гарчиг.
import 'package:eduud/core/models.dart';
import 'package:eduud/core/theme/app_theme.dart';
import 'package:eduud/features/auth/auth_controller.dart';
import 'package:eduud/features/home/auction_list_screen.dart';
import 'package:eduud/features/home/home_screen.dart';
import 'package:eduud/shared/tab_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _LoggedIn extends AuthController {
  @override
  Future<UserProfile?> build() async => UserProfile(
        id: 'u1',
        phone: '99000000',
        name: 'Тест',
        role: 'user',
        balance: 7,
      );
}

AuctionSummary _a(String id, String status, {Duration? startsIn}) =>
    AuctionSummary(
      id: id,
      title: 'Бараа $id',
      images: const [],
      currentPrice: 1000,
      bidCount: 1,
      startsAt: DateTime.now().add(startsIn ?? Duration.zero),
      endsAt: DateTime.now().add(const Duration(hours: 2)),
      status: status,
    );

Widget _wrap(Widget home, Map<String, List<AuctionSummary>> data) =>
    ProviderScope(
      overrides: [
        authProvider.overrideWith(_LoggedIn.new),
        auctionListProvider.overrideWith((ref, s) async => data[s] ?? []),
      ],
      child: MaterialApp.router(
        theme: AppTheme.dark,
        routerConfig: GoRouter(routes: [
          GoRoute(path: '/', builder: (_, __) => home),
          GoRoute(
              path: '/closed',
              builder: (_, __) => const Scaffold(body: Text('CLOSED PAGE'))),
        ]),
      ),
    );

Future<void> _phone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('Нүүр: хоосон "Удахгүй эхлэх" хэсэг бүхэлдээ нуугдана',
      (tester) async {
    await _phone(tester);
    await tester.pumpWidget(_wrap(const HomeScreen(), {
      'live': [_a('l1', 'live')],
      'ended': [_a('e1', 'ended')],
    }));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Удахгүй эхлэх'), findsNothing);
    expect(find.text('Удахгүй эхлэх дуудлага алга'), findsNothing);
    expect(find.text('Нүүр'), findsOneWidget);
    expect(find.byType(TabHeader), findsOneWidget);
  });

  testWidgets('Явагдаж буй (хоосон): удахгүй эхлэх хэсгийг үзүүлнэ',
      (tester) async {
    await _phone(tester);
    await tester.pumpWidget(
        _wrap(const AuctionListScreen(status: 'live', inTab: true), {
      'scheduled': [_a('s1', 'scheduled', startsIn: const Duration(hours: 3))],
    }));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Явагдаж буй дуудлага алга'), findsOneWidget);
    expect(find.text('Удахгүй эхлэх'), findsOneWidget);
    expect(find.text('Бараа s1'), findsOneWidget);
    expect(find.text('Дууссан дуудлагууд'), findsNothing);
    expect(find.byType(TabHeader), findsOneWidget);
  });

  testWidgets('Явагдаж буй (хоосон, удахгүй ч алга): Дууссан руу товч',
      (tester) async {
    await _phone(tester);
    await tester.pumpWidget(
        _wrap(const AuctionListScreen(status: 'live', inTab: true), {}));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Дууссан дуудлагууд'), findsOneWidget);
    await tester.tap(find.text('Дууссан дуудлагууд'));
    await tester.pumpAndSettle();
    expect(find.text('CLOSED PAGE'), findsOneWidget);
  });
}
