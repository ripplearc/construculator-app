import 'package:construculator/features/preview/presentation/widgets/preview_bottom_bar.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/screenshot/font_loader.dart';

void main() {
  const sheetKey = Key('markup_sheet_stand_in');

  setUpAll(loadAppFontsAll);

  Widget makeTestableWidget({
    VoidCallback? onContinue,
    Widget? markupSheet,
    double bottomInset = 0,
  }) => MaterialApp(
    theme: createTestTheme(),
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: MediaQuery(
      data: MediaQueryData(padding: EdgeInsets.only(bottom: bottomInset)),
      child: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: PreviewBottomBar(
            markupSheet: markupSheet,
            onContinue: onContinue ?? () {},
          ),
        ),
      ),
    ),
  );

  testWidgets('a tap on "Continue to send" calls back once', (tester) async {
    var taps = 0;
    await tester.pumpWidget(makeTestableWidget(onContinue: () => taps++));

    expect(
      find.text(AppLocalizationsEn().previewContinueToSend),
      findsOneWidget,
    );
    await tester.tap(find.byKey(PreviewBottomBar.continueKey));

    expect(taps, 1);
  });

  testWidgets('the Markup sheet sits above the button', (tester) async {
    await tester.pumpWidget(
      makeTestableWidget(
        markupSheet: const SizedBox(key: sheetKey, height: 40),
      ),
    );

    expect(
      tester.getRect(find.byKey(sheetKey)).bottom,
      lessThanOrEqualTo(
        tester.getRect(find.byKey(PreviewBottomBar.continueKey)).top,
      ),
    );
  });

  testWidgets('the button stays above the navigation bar of the phone', (
    tester,
  ) async {
    await tester.pumpWidget(makeTestableWidget(bottomInset: 48));

    final screenBottom = tester.getRect(find.byType(PreviewBottomBar)).bottom;
    expect(
      tester.getRect(find.byKey(PreviewBottomBar.continueKey)).bottom,
      lessThanOrEqualTo(screenBottom - 48),
    );
  });
}
