import 'package:eduud/shared/responsive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('shouldShowPagerArrows: нарийн + мышьгүй бол нуугдана', () {
    expect(shouldShowPagerArrows(width: 390, mouse: false), isFalse);
  });

  test('shouldShowPagerArrows: өргөн бол харагдана', () {
    expect(
        shouldShowPagerArrows(width: Breakpoints.wide, mouse: false), isTrue);
    expect(shouldShowPagerArrows(width: 1440, mouse: false), isTrue);
  });

  test('shouldShowPagerArrows: мышь холбоотой бол нарийн дээр ч харагдана', () {
    expect(shouldShowPagerArrows(width: 390, mouse: true), isTrue);
  });

  testWidgets('WideCap: өргөн дэлгэц дээр 360 хүртэл, утсан дээр бүтэн',
      (tester) async {
    Future<double> widthAt(Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: WideCap(child: SizedBox(height: 48, width: 2000))),
      ));
      return tester.getSize(find.byType(SizedBox).last).width;
    }

    expect(await widthAt(const Size(1440, 900)), 360);
    expect(await widthAt(const Size(390, 844)), 390);
  });
}
