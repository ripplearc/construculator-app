import 'package:construculator/features/estimation/presentation/widgets/sheet_header.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

void main() {
  const price = r'$14.75 / sheet · your default';

  Future<void> pumpHeader(WidgetTester tester, {required double width}) async {
    tester.view.physicalSize = Size(width, 917);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: Column(
            children: [
              SheetHeader(title: '5/8" Type-X drywall', subtitle: price),
            ],
          ),
        ),
      ),
    );
  }

  RenderParagraph subtitleOf(WidgetTester tester) =>
      tester.renderObject(find.byKey(SheetHeader.subtitleKey));

  group('SheetHeader', () {
    testWidgets('at 2.0 text on a 320 dp phone the line under the title wraps '
        'instead of being cut', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpHeader(tester, width: 320);

      final subtitle = subtitleOf(tester);
      expect(subtitle.text.toPlainText(), price);
      expect(subtitle.didExceedMaxLines, isFalse);
      expect(
        subtitle.size.height,
        greaterThan(subtitle.getMinIntrinsicHeight(double.infinity)),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('puts the title 4 dp under the header top and ends the line '
        'under it 8 dp above the header bottom, as the storyboard header', (
      tester,
    ) async {
      await pumpHeader(tester, width: 412);

      final header = tester.getRect(find.byType(SheetHeader));
      final title = tester.getRect(find.text('5/8" Type-X drywall'));
      final subtitle = tester.getRect(find.byKey(SheetHeader.subtitleKey));
      expect(title.top - header.top, 4);
      expect(header.bottom - subtitle.bottom, 8);
    });

    testWidgets('draws the back arrow 12 dp from the left and 4 dp from the '
        'top, level with the title, with a 48 dp tap area', (tester) async {
      await pumpHeader(tester, width: 412);

      final header = tester.getRect(find.byType(SheetHeader));
      final arrow = tester.getRect(
        find.descendant(
          of: find.byKey(SheetHeader.backButtonKey),
          matching: find.byType(Icon),
        ),
      );
      final title = tester.getRect(find.text('5/8" Type-X drywall'));
      expect(arrow.topLeft - header.topLeft, const Offset(12, 4));
      expect(title.left - header.left, 48);
      expect(
        tester.getSize(find.byKey(SheetHeader.backButtonKey)),
        const Size(48, 48),
      );
    });
  });
}
