import 'package:construculator/features/estimation/presentation/widgets/sheet_search_field.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

void main() {
  const fieldKey = Key('your_rates_search_field');

  Future<void> pumpField(WidgetTester tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(CoreSpacing.space4),
            child: SheetSearchField(
              controller: controller,
              hintText: 'Search',
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
  }

  Iterable<BoxBorder> boxBordersIn(WidgetTester tester) => tester
      .widgetList<DecoratedBox>(
        find.descendant(
          of: find.byKey(fieldKey),
          matching: find.byType(DecoratedBox),
        ),
      )
      .map((box) => box.decoration)
      .whereType<BoxDecoration>()
      .map((decoration) => decoration.border)
      .whereType<BoxBorder>();

  testWidgets('draws the CoreUI Sheet search box', (tester) async {
    await pumpField(tester);

    final searchBox = tester.widget<CoreSearchBox>(
      find.descendant(
        of: find.byKey(fieldKey),
        matching: find.byType(CoreSearchBox),
      ),
    );
    expect(searchBox.type, CoreSearchBoxType.sheet);
  });

  testWidgets('draws one border: the search box outline, no box around it', (
    tester,
  ) async {
    await pumpField(tester);

    expect(boxBordersIn(tester), isEmpty);
    expect(
      tester.getSize(find.byKey(fieldKey)),
      tester.getSize(find.byType(CoreSearchBox)),
    );
  });

  testWidgets('outlines the box in lineMid with 12 dp corners', (tester) async {
    await pumpField(tester);

    final decorator = tester.widget<InputDecorator>(
      find.descendant(
        of: find.byKey(fieldKey),
        matching: find.byType(InputDecorator),
      ),
    );
    expect(
      decorator.decoration.enabledBorder,
      isA<OutlineInputBorder>()
          .having(
            (border) => border.borderSide.color,
            'color',
            CoreTheme.light().coreColors.lineMid,
          )
          .having(
            (border) => border.borderRadius,
            'corners',
            BorderRadius.circular(CoreSpacing.space3),
          ),
    );
  });

  testWidgets(
    'SheetGroupHeading shows its text in upper case in the body text colour',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: CoreTheme.light(),
          home: const Scaffold(body: SheetGroupHeading('Your rates')),
        ),
      );

      final heading = tester.widget<Text>(find.text('YOUR RATES'));
      final context = tester.element(find.byType(SheetGroupHeading));
      expect(
        heading.style,
        context.textTheme.bodySmallSemiBold.copyWith(
          color: context.colorTheme.textBody,
        ),
      );
    },
  );
}
