import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/presentation/bloc/cost_items_bloc/cost_items_bloc.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_sections_list.dart';
import 'package:construculator/features/estimation/presentation/widgets/unfinished_cost_line_row.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/a11y/a11y_guidelines.dart';
import '../../helpers/cost_line_test_items.dart';

void main() {
  Widget Function(ThemeData) makeWidget(
    CostItemsLoaded costs, {
    UnfinishedCostLine? unfinishedLine,
    String? highlightedItemId,
  }) =>
      (theme) => MaterialApp(
        theme: theme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CostSectionsList(
            costs: costs.withUnfinishedLine(unfinishedLine),
            highlightedItemId: highlightedItemId,
            onLineTap: (_) {},
            onUnfinishedLineTap: (_) {},
            onAddFirstCost: () {},
          ),
        ),
      );

  group('CostSectionsList – accessibility', () {
    testWidgets('a11y: a cost line meets tap target and label guidelines in '
        'both themes', (tester) async {
      await setupA11yTest(tester);

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        makeWidget(
          CostItemsLoaded(
            items: [materialLine(), laborLine(), equipmentLine()],
            materialsSubtotal: 211.34,
            laborSubtotal: 480,
            equipmentSubtotal: 665,
          ),
        ),
        find.byKey(const Key('cost_line_q1')),
      );
    });

    testWidgets('a11y: the unfinished line meets tap target and label '
        'guidelines in both themes', (tester) async {
      await setupA11yTest(tester);

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        makeWidget(
          CostItemsLoaded(
            items: [materialLine()],
            materialsSubtotal: 211.34,
            laborSubtotal: 0,
            equipmentSubtotal: 0,
          ),
          unfinishedLine: unfinishedLine(),
        ),
        find.byKey(UnfinishedCostLineRow.rowKey),
      );
    });

    testWidgets('a11y: the Sample rate tag and its info button are labeled '
        'and readable in both themes', (tester) async {
      await setupA11yTest(tester);

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        makeWidget(
          CostItemsLoaded(
            items: [
              materialLine(
                id: 's1',
                name: 'Interior paint',
                rateStatus: RateStatus.sampleRateUnverified,
              ),
            ],
            materialsSubtotal: 211.34,
            laborSubtotal: 0,
            equipmentSubtotal: 0,
          ),
        ),
        find.bySemanticsLabel('Sample rate info'),
        // TODO: [CA-1586] check the tap target size once coreui gives the badge info icon 48 dp. https://ripplearc.youtrack.cloud/issue/CA-1586
        checkTapTargetSize: false,
      );
    });

    testWidgets('a11y: the first-cost button of an empty estimate meets tap '
        'target and label guidelines in both themes', (tester) async {
      await setupA11yTest(tester);

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        makeWidget(
          const CostItemsLoaded(
            items: [],
            materialsSubtotal: 0,
            laborSubtotal: 0,
            equipmentSubtotal: 0,
          ),
        ),
        find.byKey(CostSectionsList.addFirstCostButtonKey),
      );
    });

    testWidgets('a11y: the Not synced line of a highlighted line meets text '
        'contrast in both themes', (tester) async {
      await setupA11yTest(tester);

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        makeWidget(
          CostItemsLoaded(
            items: [materialLine(), laborLine()],
            materialsSubtotal: 211.34,
            laborSubtotal: 480,
            equipmentSubtotal: 0,
            notSyncedIds: const {'m1', 'l1'},
          ),
          highlightedItemId: 'm1',
        ),
        find.byKey(const Key('cost_line_not_synced_m1')),
      );
    });

    for (final overdue in [false, true]) {
      testWidgets('a11y: the sync line (overdue: $overdue) meets text contrast '
          'in both themes', (tester) async {
        await setupA11yTest(tester);

        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          makeWidget(
            CostItemsLoaded(
              items: [materialLine(), laborLine()],
              materialsSubtotal: 211.34,
              laborSubtotal: 480,
              equipmentSubtotal: 0,
              notSyncedIds: const {'m1', 'l1'},
              isSyncOverdue: overdue,
            ),
          ),
          find.byKey(CostSectionsList.syncNoteKey),
        );
      });
    }
  });
}
