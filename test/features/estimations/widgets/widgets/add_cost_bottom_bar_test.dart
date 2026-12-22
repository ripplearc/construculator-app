import 'package:construculator/features/estimation/presentation/widgets/add_cost_bottom_bar.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/estimation/domain/entities/estimate_charge_entity.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));
  var addTaps = 0;
  var previewTaps = 0;

  setUp(() {
    addTaps = 0;
    previewTaps = 0;
  });

  const noMarkup = EstimateCharge(costCents: 209702, markupCents: 0);
  const withMarkup = EstimateCharge(costCents: 365862, markupCents: 55096);

  Future<void> pumpBar(
    WidgetTester tester, {
    EstimateCharge? charge = noMarkup,
    bool previewEnabled = true,
    bool isEstimateEmpty = false,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: CoreTheme.light(),
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        bottomNavigationBar: AddCostBottomBar(
          charge: charge,
          isEstimateEmpty: isEstimateEmpty,
          onAddCost: () => addTaps++,
          onPreview: previewEnabled ? () => previewTaps++ : null,
        ),
      ),
    ),
  );

  testWidgets('shows the estimate total in dollars and cents', (tester) async {
    await pumpBar(
      tester,
      charge: const EstimateCharge(costCents: 49731109, markupCents: 0),
    );

    expect(
      tester.widget<Text>(find.byKey(AddCostBottomBar.totalKey)).data,
      r'$497,311.09',
    );
    expect(find.text(l10n.estimateTotalLabel), findsOneWidget);
  });

  testWidgets('shows a dash, not zero dollars, while the total is unknown', (
    tester,
  ) async {
    await pumpBar(tester, charge: null);

    expect(
      tester.widget<Text>(find.byKey(AddCostBottomBar.totalKey)).data,
      '-',
    );
  });

  testWidgets('opens the category list from + Add cost', (tester) async {
    await pumpBar(tester);

    await tester.tap(find.byKey(AddCostBottomBar.addCostButtonKey));

    expect(addTaps, 1);
  });

  testWidgets('keeps + Add cost tappable when Preview is disabled', (
    tester,
  ) async {
    await pumpBar(tester, previewEnabled: false);

    await tester.tap(find.byKey(AddCostBottomBar.addCostButtonKey));

    expect(addTaps, 1);
  });

  testWidgets('calls Preview when it is enabled', (tester) async {
    await pumpBar(tester);

    await tester.tap(find.byKey(AddCostBottomBar.previewButtonKey));

    expect(previewTaps, 1);
  });

  testWidgets('greys out Preview instead of hiding it when disabled', (
    tester,
  ) async {
    await pumpBar(tester, previewEnabled: false);

    expect(find.byKey(AddCostBottomBar.previewButtonKey), findsOneWidget);
    await tester.tap(find.byKey(AddCostBottomBar.previewButtonKey));
    expect(previewTaps, 0);
  });

  testWidgets('leaves out + Add cost while the estimate is empty', (
    tester,
  ) async {
    await pumpBar(
      tester,
      charge: const EstimateCharge(costCents: 0, markupCents: 0),
      isEstimateEmpty: true,
      previewEnabled: false,
    );

    expect(find.byKey(AddCostBottomBar.addCostButtonKey), findsNothing);
    expect(find.byKey(AddCostBottomBar.previewButtonKey), findsOneWidget);
    expect(find.text(l10n.estimateTotalLabel), findsOneWidget);
  });

  testWidgets('draws the greyed Preview 100 dp wide on an empty estimate', (
    tester,
  ) async {
    await pumpBar(
      tester,
      charge: const EstimateCharge(costCents: 0, markupCents: 0),
      isEstimateEmpty: true,
      previewEnabled: false,
    );

    expect(
      tester.getSize(find.byKey(AddCostBottomBar.previewButtonKey)).width,
      100,
    );
  });

  testWidgets('puts the Total label above the amount', (tester) async {
    await pumpBar(tester);

    expect(
      tester.getBottomLeft(find.text(l10n.estimateTotalLabel)).dy,
      lessThanOrEqualTo(
        tester.getTopLeft(find.byKey(AddCostBottomBar.totalKey)).dy,
      ),
    );
  });

  group('with a markup', () {
    testWidgets('shows the cost plus the markup as the Total', (tester) async {
      await pumpBar(tester, charge: withMarkup);

      expect(
        tester.widget<Text>(find.byKey(AddCostBottomBar.totalKey)).data,
        r'$4,209.58',
      );
      expect(find.text(l10n.estimateTotalLabel), findsOneWidget);
    });

    testWidgets('shows the cost and the markup in a small line', (
      tester,
    ) async {
      await pumpBar(tester, charge: withMarkup);

      expect(
        tester
            .widget<Text>(find.byKey(AddCostBottomBar.costAndMarkupNoteKey))
            .data,
        l10n.estimateCostAndMarkupNote(r'$3,658.62', r'$550.96'),
      );
    });

    testWidgets('puts the small line below the amount', (tester) async {
      await pumpBar(tester, charge: withMarkup);

      expect(
        tester.getTopLeft(find.byKey(AddCostBottomBar.costAndMarkupNoteKey)).dy,
        greaterThanOrEqualTo(
          tester.getBottomLeft(find.byKey(AddCostBottomBar.totalKey)).dy,
        ),
      );
    });

    testWidgets('keeps the amount the same size as without a markup', (
      tester,
    ) async {
      await pumpBar(tester, charge: noMarkup);
      final withoutNote = tester.widget<Text>(
        find.byKey(AddCostBottomBar.totalKey),
      );
      await pumpBar(tester, charge: withMarkup);
      final withNote = tester.widget<Text>(
        find.byKey(AddCostBottomBar.totalKey),
      );

      expect(withNote.style, withoutNote.style);
    });

    testWidgets(
      'shows the small line in the compact layout of an empty estimate too',
      (tester) async {
        await pumpBar(tester, charge: withMarkup, isEstimateEmpty: true);

        expect(
          find.byKey(AddCostBottomBar.costAndMarkupNoteKey),
          findsOneWidget,
        );
      },
    );
  });

  group('with no markup', () {
    testWidgets('shows no small line', (tester) async {
      await pumpBar(tester, charge: noMarkup);

      expect(find.byKey(AddCostBottomBar.costAndMarkupNoteKey), findsNothing);
    });

    testWidgets('shows no small line while the total is unknown', (
      tester,
    ) async {
      await pumpBar(tester, charge: null);

      expect(find.byKey(AddCostBottomBar.costAndMarkupNoteKey), findsNothing);
    });
  });

  testWidgets('leaves 12 dp between + Add cost and Preview', (tester) async {
    await pumpBar(tester);

    expect(
      tester.getTopLeft(find.byKey(AddCostBottomBar.previewButtonKey)).dx -
          tester.getTopRight(find.byKey(AddCostBottomBar.addCostButtonKey)).dx,
      CoreSpacing.space3,
    );
  });
  testWidgets('stacks + Add cost over Preview at text size 2.0 so no label '
      'is cut off', (tester) async {
    tester.view.physicalSize = const Size(412, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: 2,
          maxScaleFactor: 2,
          child: Scaffold(
            bottomNavigationBar: AddCostBottomBar(
              charge: noMarkup,
              isEstimateEmpty: false,
              onAddCost: () => addTaps++,
              onPreview: () => previewTaps++,
            ),
          ),
        ),
      ),
    );

    for (final label in [l10n.addCostButton, l10n.previewButton]) {
      expect(
        tester
            .renderObject<RenderParagraph>(find.text(label))
            .didExceedMaxLines,
        isFalse,
      );
    }
    final add = tester.getRect(find.byKey(AddCostBottomBar.addCostButtonKey));
    final preview = tester.getRect(
      find.byKey(AddCostBottomBar.previewButtonKey),
    );
    expect(preview.top - add.bottom, CoreSpacing.space3);
    expect(preview.width, add.width);
    await tester.tap(find.byKey(AddCostBottomBar.previewButtonKey));
    expect(previewTaps, 1);
  });
}
