import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/presentation/widgets/tap_zone.dart';
import 'package:construculator/features/estimation/presentation/widgets/unit_pill.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

void main() {
  Unit? picked;

  setUp(() => picked = null);

  Finder pillSemantics() => find.descendant(
    of: find.byKey(const Key('unit_pill')),
    matching: find.byType(GestureDetector),
  );

  Future<void> pumpPill(
    WidgetTester tester, {
    Unit? unit,
    bool isEnabled = true,
    double textScale = 1.0,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: TapZoneScope(
            child: Center(
              child: UnitPill(
                key: const Key('unit_pill'),
                unit: unit,
                onUnitSelected: (value) => picked = value,
                isEnabled: isEnabled,
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('shows a placeholder while no unit is picked', (tester) async {
    await pumpPill(tester);

    expect(find.text('Unit'), findsOneWidget);
  });

  testWidgets('shows the symbol of the picked unit', (tester) async {
    await pumpPill(tester, unit: Unit.gallons);

    expect(find.text('gal'), findsOneWidget);
    expect(find.text('Unit'), findsNothing);
  });

  testWidgets('opens the imperial unit list when tapped', (tester) async {
    await pumpPill(tester);

    await tester.tap(find.byKey(const Key('unit_pill')));
    await tester.pumpAndSettle();

    expect(find.text('Select unit'), findsOneWidget);
    expect(find.byKey(const Key('unit_option_feet')), findsOneWidget);
    expect(find.byKey(const Key('unit_option_liters')), findsNothing);
  });

  testWidgets('reports the unit chosen from the list and closes it', (
    tester,
  ) async {
    await pumpPill(tester);

    await tester.tap(find.byKey(const Key('unit_pill')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('unit_option_bags')));
    await tester.tap(find.byKey(const Key('unit_option_bags')));
    await tester.pumpAndSettle();

    expect(picked, Unit.bags);
    expect(find.text('Select unit'), findsNothing);
  });

  testWidgets('reports nothing when the list is dismissed', (tester) async {
    await pumpPill(tester);

    await tester.tap(find.byKey(const Key('unit_pill')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(picked, isNull);
    expect(find.text('Select unit'), findsNothing);
  });

  testWidgets('describes itself to a screen reader', (tester) async {
    await pumpPill(tester, unit: Unit.gallons);

    expect(
      tester.getSemantics(pillSemantics()).label,
      'Unit: Gallon — paint, adhesive. Tap to change',
    );
  });

  testWidgets('does not open the list while disabled', (tester) async {
    await pumpPill(tester, isEnabled: false);

    await tester.tap(find.byKey(const Key('unit_pill')));
    await tester.pumpAndSettle();

    expect(find.text('Select unit'), findsNothing);
    expect(picked, isNull);
  });

  testWidgets('in a tap zone scope, opens the list from a tap 20 dp below '
      'its centre', (tester) async {
    await pumpPill(tester);
    final centre = tester.getCenter(find.byKey(const Key('unit_pill')));

    await tester.tapAt(centre + const Offset(0, 20));
    await tester.pumpAndSettle();

    expect(find.text('Select unit'), findsOneWidget);
  });

  testWidgets('in a tap zone scope, still opens no list from a tap 20 dp '
      'below its centre while disabled', (tester) async {
    await pumpPill(tester, isEnabled: false);
    final centre = tester.getCenter(find.byKey(const Key('unit_pill')));

    await tester.tapAt(centre + const Offset(0, 20));
    await tester.pumpAndSettle();

    expect(find.text('Select unit'), findsNothing);
  });

  testWidgets('is drawn 32 dp tall and reports a 48 dp tap area', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpPill(tester, unit: Unit.liters);

    expect(tester.getSize(find.byKey(const Key('unit_pill'))).height, 32);
    expect(tester.getSemantics(pillSemantics()).rect.height, 48);
    handle.dispose();
  });

  for (final textScale in [0.85, 1.0, 1.5, 2.0, 3.0]) {
    testWidgets('at text size $textScale shows the whole unit symbol inside '
        'a pill at least 32 tall, with a tap area at least as tall as the '
        'pill and 48', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpPill(tester, unit: Unit.sheets, textScale: textScale);

      final symbol = find.text(
        lookupAppLocalizations(const Locale('en')).unitSymbolSheets,
      );
      final paragraph = tester.renderObject<RenderParagraph>(symbol);
      final oneLine = TextPainter(
        text: paragraph.text,
        textDirection: TextDirection.ltr,
        textScaler: paragraph.textScaler,
        maxLines: 1,
      )..layout();
      addTearDown(oneLine.dispose);
      final pill = tester.getRect(find.byKey(const Key('unit_pill')));
      final tapArea = tester.getSemantics(pillSemantics()).rect;

      expect(paragraph.size.height, oneLine.height);
      expect(tester.getRect(symbol).top, greaterThan(pill.top));
      expect(tester.getRect(symbol).bottom, lessThan(pill.bottom));
      expect(tapArea.height, greaterThanOrEqualTo(48));
      expect(tapArea.height, greaterThanOrEqualTo(pill.height));
      expect(pill.height, greaterThanOrEqualTo(32));
      if (textScale == 1.0) expect(pill.height, 32);
      handle.dispose();
    });
  }

  testWidgets('ticks only the unit that is picked', (tester) async {
    await pumpPill(tester, unit: Unit.gallons);

    await tester.tap(find.byKey(const Key('unit_pill')));
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(find.byKey(const Key('unit_option_gallons'))),
      isSemantics(isChecked: true),
    );
    expect(
      tester.getSemantics(find.byKey(const Key('unit_option_bags'))),
      isSemantics(isChecked: false),
    );
  });

  testWidgets('does not offer Hours or Days for a material', (tester) async {
    await pumpPill(tester);

    await tester.tap(find.byKey(const Key('unit_pill')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('unit_option_hours')), findsNothing);
    expect(find.byKey(const Key('unit_option_days')), findsNothing);
  });

  testWidgets('tells a screen reader it is off and gives it no tap action', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpPill(tester, unit: Unit.liters, isEnabled: false);

    final data = tester.getSemantics(pillSemantics()).getSemanticsData();

    expect(data.flagsCollection.isEnabled.toBoolOrNull(), isFalse);
    expect(data.hasAction(SemanticsAction.tap), isFalse);
    handle.dispose();
  });
}
