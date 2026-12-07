import 'package:eduud/core/theme/app_theme.dart';
import 'package:eduud/features/auction/consent_sheet.dart';
import 'package:eduud/features/auction/image_peek.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('popup: эрхийн тоо мэдэгдэж байвал бодит тоог харуулна',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: ConsentSheet(bidTokenCost: 3)),
    ));
    expect(find.textContaining('Санал бүр 3 эрх зарцуулна'), findsOneWidget);
  });

  testWidgets('popup: "Оролцох" зөвшөөрөл тэмдэглэтэл идэвхгүй',
      (tester) async {
    bool? result;
    var done = false;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await showPeekDialog<bool>(
                context,
                builder: (_) => const ConsentSheet(),
              );
              done = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Оролцохын өмнө'), findsOneWidget);
    expect(find.textContaining('Санал бүр дуудлагад заасан тооны эрх'),
        findsOneWidget);
    expect(find.textContaining('+1…+5₮'), findsOneWidget);
    // Идэвхгүй үед товч дарагдахгүй
    await tester.tap(find.text('Оролцох'));
    await tester.pumpAndSettle();
    expect(find.text('Оролцохын өмнө'), findsOneWidget);
    expect(done, isFalse);

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Оролцох'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
    expect(find.text('Оролцохын өмнө'), findsNothing);
  });

  testWidgets('popup: × дарвал false, жижиг дэлгэц дээр overflow-гүй',
      (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    bool? result;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await showPeekDialog<bool>(
                context,
                builder: (_) => const ConsentSheet(),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Болих'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });
}
