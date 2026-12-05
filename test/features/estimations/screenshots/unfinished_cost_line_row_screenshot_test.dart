import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_line_row.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_surface.dart';
import 'package:construculator/features/estimation/presentation/widgets/unfinished_cost_line_row.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/screenshot/font_loader.dart';
import '../helpers/cost_line_test_items.dart';

void main() {
  const size = Size(412, 700);
  const doubleTextSize = Size(412, 1100);
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async => loadAppFontsAll());

  Future<void> pumpRows(
    WidgetTester tester,
    ThemeData theme, {
    double textScale = 1,
    Size surface = size,
  }) async {
    tester.view.physicalSize = surface;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: Builder(
            builder: (context) => Scaffold(
              backgroundColor: sheetSurface(context),
              body: Padding(
                padding: const EdgeInsets.all(CoreSpacing.space4),
                child: Column(
                  spacing: CoreSpacing.space3,
                  children: [
                    UnfinishedCostLineRow(line: unfinishedLine(), onTap: () {}),
                    CostLineRow(
                      item: materialLine(
                        name: 'Flooring — floor area',
                        quantity: 410.67,
                        unit: Unit.squareFeet,
                        unitPrice: 2.5,
                        total: 1026.68,
                      ),
                      isHighlighted: false,
                    ),
                    UnfinishedCostLineRow(
                      line: unfinishedLine(costItemId: 'm1'),
                      onTap: () {},
                    ),
                    UnfinishedCostLineRow(
                      line: unfinishedLine(
                        name: '',
                        quantity: null,
                        unit: null,
                        rate: null,
                        wastePercent: null,
                      ),
                      onTap: () {},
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
  }

  screenshotThemeGroups('Unfinished cost line row Screenshot Tests', (
    theme,
    suffix,
  ) {
    testWidgets('a new line, a change and an empty line, dashed, beside a '
        'saved line', (tester) async {
      await pumpRows(tester, theme);

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/unfinished_cost_line_row/rows$suffix.png'),
      );
    });

    testWidgets('the rows wrap their text at text size 2.0', (tester) async {
      await pumpRows(tester, theme, textScale: 2, surface: doubleTextSize);

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/unfinished_cost_line_row/rows_2x$suffix.png',
        ),
      );
    });
  });
}
