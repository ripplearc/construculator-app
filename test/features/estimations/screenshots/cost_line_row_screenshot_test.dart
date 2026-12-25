import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_line_row.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/screenshot/font_loader.dart';
import '../helpers/cost_line_test_items.dart';

void main() {
  const size = Size(412, 600);
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async => loadAppFontsAll());

  Future<void> pumpRows(WidgetTester tester, ThemeData theme) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            backgroundColor: context.colorTheme.pageBackground,
            body: Padding(
              padding: const EdgeInsets.all(CoreSpacing.space4),
              child: Column(
                spacing: CoreSpacing.space3,
                children: [
                  CostLineRow(item: materialLine(), isHighlighted: false),
                  CostLineRow(
                    item: laborLine(calculation: const {'laborRate': 48}),
                    isHighlighted: false,
                  ),
                  CostLineRow(item: equipmentLine(), isHighlighted: false),
                  CostLineRow(
                    item: equipmentLine(
                      method: EquipmentPricingMethod.job,
                      duration: null,
                      dailyRate: null,
                      jobAmount: const Money(amount: 400),
                      deliveryFee: null,
                      total: 400,
                    ),
                    isHighlighted: true,
                  ),
                  CostLineRow(
                    item: materialLine(
                      name:
                          'Type-X fire-rated gypsum board, 5/8" × 4′ × 12′, '
                          'moisture & mould resistant',
                      total: 104318.6,
                    ),
                    isHighlighted: false,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  screenshotThemeGroups('Cost line row Screenshot Tests', (theme, suffix) {
    testWidgets(
      'material, labor, day, job and long-name lines, one highlighted',
      (tester) async {
        await pumpRows(tester, theme);

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/cost_line_row/lines$suffix.png'),
        );
      },
    );

    for (final (scale, name) in [
      (1.0, 'sample_rate'),
      (2.0, 'sample_rate_200'),
    ]) {
      testWidgets('the Sample rate tag sits under the meta row, with its info '
          'icon only on a named line, at text size $scale', (tester) async {
        tester.view.physicalSize = const Size(412, 760);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        MaterialCostItem sampleLine(String id, String name) => materialLine(
          id: id,
          name: name,
          quantity: 3,
          unit: Unit.gallons,
          unitPrice: 52,
          total: 171.6,
          rateStatus: RateStatus.sampleRateUnverified,
        );
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: theme,
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MediaQuery.withClampedTextScaling(
              minScaleFactor: scale,
              maxScaleFactor: scale,
              child: Builder(
                builder: (context) => Scaffold(
                  backgroundColor: context.colorTheme.pageBackground,
                  body: Padding(
                    padding: const EdgeInsets.all(CoreSpacing.space4),
                    child: Column(
                      spacing: CoreSpacing.space3,
                      children: [
                        CostLineRow(
                          item: sampleLine('s1', 'Interior paint · ProClassic'),
                          isHighlighted: true,
                        ),
                        CostLineRow(
                          item: sampleLine('s2', 'Interior paint · ProClassic'),
                          isHighlighted: false,
                        ),
                        CostLineRow(
                          item: sampleLine('s3', ''),
                          isHighlighted: false,
                        ),
                        CostLineRow(item: materialLine(), isHighlighted: false),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/cost_line_row/$name$suffix.png'),
        );
      });
    }

    testWidgets('a 120 character name stays on one line ending in "…" at '
        'text size 2.0', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final longName = ('Type-X fire-rated gypsum board ' * 4).substring(
        0,
        120,
      );
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaQuery.withClampedTextScaling(
            minScaleFactor: 2,
            maxScaleFactor: 2,
            child: Builder(
              builder: (context) => Scaffold(
                backgroundColor: context.colorTheme.pageBackground,
                body: Padding(
                  padding: const EdgeInsets.all(CoreSpacing.space4),
                  child: Column(
                    spacing: CoreSpacing.space3,
                    children: [
                      CostLineRow(item: materialLine(), isHighlighted: false),
                      CostLineRow(
                        item: materialLine(name: longName, total: 104318.6),
                        isHighlighted: false,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/cost_line_row/long_name_2x$suffix.png'),
      );
    });

    testWidgets('a line not synced ends with a grey Not synced line, plain, '
        'highlighted and at text size 2.0', (tester) async {
      tester.view.physicalSize = const Size(412, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      Widget rows({required double textScale}) =>
          MediaQuery.withClampedTextScaling(
            minScaleFactor: textScale,
            maxScaleFactor: textScale,
            child: Column(
              spacing: CoreSpacing.space3,
              children: [
                CostLineRow(
                  item: materialLine(id: 'synced'),
                  isHighlighted: false,
                ),
                CostLineRow(
                  item: materialLine(id: 'plain'),
                  isHighlighted: false,
                  isNotSynced: true,
                ),
                CostLineRow(
                  item: laborLine(calculation: const {'laborRate': 48}),
                  isHighlighted: true,
                  isNotSynced: true,
                ),
              ],
            ),
          );
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              backgroundColor: context.colorTheme.pageBackground,
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(CoreSpacing.space4),
                child: Column(
                  spacing: CoreSpacing.space6,
                  children: [rows(textScale: 1), rows(textScale: 2)],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/cost_line_row/not_synced$suffix.png'),
      );
    });
  });
}
