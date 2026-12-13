import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/presentation/bloc/cost_items_bloc/cost_items_bloc.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_sections_list.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_surface.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/screenshot/font_loader.dart';
import '../helpers/cost_line_test_items.dart';

void main() {
  const size = Size(412, 900);
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async => loadAppFontsAll());

  Future<void> pumpList(
    WidgetTester tester,
    ThemeData theme,
    CostItemsLoaded costs, {
    String? highlightedItemId,
    UnfinishedCostLine? unfinishedLine,
  }) async {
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
            backgroundColor: sheetSurface(context),
            body: CostSectionsList(
              costs: costs.withUnfinishedLine(unfinishedLine),
              highlightedItemId: highlightedItemId,
              onLineTap: (_) {},
              onUnfinishedLineTap: (_) {},
              onAddFirstCost: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  screenshotThemeGroups('Cost sections list Screenshot Tests', (theme, suffix) {
    testWidgets('an empty estimate shows examples and the first-cost button', (
      tester,
    ) async {
      await pumpList(
        tester,
        theme,
        const CostItemsLoaded(
          items: [],
          materialsSubtotal: 0,
          laborSubtotal: 0,
          equipmentSubtotal: 0,
        ),
      );

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/cost_sections_list/empty$suffix.png'),
      );
    });

    testWidgets('an unfinished line sits first in Materials, outside the '
        'subtotal', (tester) async {
      await pumpList(
        tester,
        theme,
        CostItemsLoaded(
          items: [materialLine(), laborLine(), equipmentLine()],
          materialsSubtotal: 211.34,
          laborSubtotal: 480,
          equipmentSubtotal: 665,
        ),
        unfinishedLine: unfinishedLine(),
      );

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/cost_sections_list/unfinished$suffix.png'),
      );
    });

    testWidgets('an unfinished line in an estimate with no saved line', (
      tester,
    ) async {
      await pumpList(
        tester,
        theme,
        const CostItemsLoaded(
          items: [],
          materialsSubtotal: 0,
          laborSubtotal: 0,
          equipmentSubtotal: 0,
        ),
        unfinishedLine: unfinishedLine(name: ''),
      );

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/cost_sections_list/unfinished_only$suffix.png',
        ),
      );
    });

    testWidgets('one line per section', (tester) async {
      await pumpList(
        tester,
        theme,
        CostItemsLoaded(
          items: [materialLine(), laborLine(), equipmentLine()],
          materialsSubtotal: 211.34,
          laborSubtotal: 480,
          equipmentSubtotal: 665,
        ),
      );

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/cost_sections_list/one_per_section$suffix.png',
        ),
      );
    });

    testWidgets('an empty section shows its placeholder between full ones', (
      tester,
    ) async {
      await pumpList(
        tester,
        theme,
        CostItemsLoaded(
          items: [materialLine(), equipmentLine()],
          materialsSubtotal: 211.34,
          laborSubtotal: 0,
          equipmentSubtotal: 665,
        ),
        highlightedItemId: 'q1',
      );

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/cost_sections_list/empty_labor_with_highlight$suffix.png',
        ),
      );
    });

    testWidgets('a long list with long names and six-figure amounts', (
      tester,
    ) async {
      await pumpList(
        tester,
        theme,
        CostItemsLoaded(
          items: [
            for (var i = 0; i < 4; i++)
              materialLine(
                id: 'm$i',
                name:
                    'Engineered hardwood flooring, wide plank, site finished '
                    'and sealed, lot $i',
                total: 123456.78,
                quantity: 1234.5,
              ),
            for (var i = 0; i < 3; i++)
              laborLine(
                id: 'l$i',
                name: 'Framing crew, shift $i',
                total: 98765.43,
              ),
            for (var i = 0; i < 4; i++)
              equipmentLine(
                id: 'q$i',
                name: 'Telescopic boom lift, 80 ft reach, unit $i',
                total: 345678.9,
              ),
          ],
          materialsSubtotal: 493827.12,
          laborSubtotal: 296296.29,
          equipmentSubtotal: 1382715.6,
        ),
      );

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/cost_sections_list/long_list$suffix.png'),
      );
    });

    for (final (name, count, overdue, textScale) in [
      ('one_not_synced', 1, false, 1.0),
      ('two_not_synced', 2, false, 1.0),
      ('not_synced_check_sign_in', 1, true, 1.0),
      ('not_synced_check_sign_in_2x', 2, true, 2.0),
    ]) {
      testWidgets('the sync line says $count not synced at the top, overdue: '
          '$overdue, text size $textScale', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpList(
          tester,
          theme,
          CostItemsLoaded(
            items: [
              materialLine(id: 'm1'),
              materialLine(id: 'm2'),
              laborLine(),
              equipmentLine(),
            ],
            materialsSubtotal: 422.68,
            laborSubtotal: 480,
            equipmentSubtotal: 665,
            notSyncedIds: {'m2', if (count > 1) 'q1'},
            isSyncOverdue: overdue,
          ),
        );

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/cost_sections_list/$name$suffix.png'),
        );
      });
    }
  });
}
