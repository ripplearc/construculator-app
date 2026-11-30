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
          body: SheetHeader(title: '5/8" Type-X drywall', subtitle: price),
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
  });
}
