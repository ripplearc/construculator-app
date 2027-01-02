import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/presentation/bloc/cost_items_bloc/cost_items_bloc.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_sections_list.dart';
import 'package:construculator/features/estimation/presentation/widgets/unfinished_cost_line_row.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/cost_line_test_items.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));
  var firstCostTaps = 0;
  final tappedLines = <String>[];
  final tappedUnfinishedLines = <UnfinishedCostLine>[];

  setUp(() {
    firstCostTaps = 0;
    tappedLines.clear();
    tappedUnfinishedLines.clear();
  });

  CostItemsLoaded loaded(List<CostItem> items) => CostItemsLoaded(
    items: items,
    materialsSubtotal: 100,
    laborSubtotal: 200,
    equipmentSubtotal: 300,
  );

  Widget app(
    CostItemsLoaded costs, {
    String? highlightedItemId,
    UnfinishedCostLine? unfinishedLine,
  }) => MaterialApp(
    theme: CoreTheme.light(),
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: CostSectionsList(
        costs: costs.withUnfinishedLine(unfinishedLine),
        highlightedItemId: highlightedItemId,
        onLineTap: (line) => tappedLines.add(line.id),
        onUnfinishedLineTap: tappedUnfinishedLines.add,
        onAddFirstCost: () => firstCostTaps++,
      ),
    ),
  );

  double top(WidgetTester tester, String key) =>
      tester.getTopLeft(find.byKey(Key(key))).dy;

  testWidgets('shows the three sections in a fixed order with subtotals', (
    tester,
  ) async {
    await tester.pumpWidget(app(loaded([equipmentLine(), materialLine()])));

    expect(
      top(tester, 'cost_section_header_material'),
      lessThan(top(tester, 'cost_section_header_labor')),
    );
    expect(
      top(tester, 'cost_section_header_labor'),
      lessThan(top(tester, 'cost_section_header_equipment')),
    );
    for (final entry in {
      'material': r'$100.00',
      'labor': r'$200.00',
      'equipment': r'$300.00',
    }.entries) {
      expect(
        tester
            .widget<Text>(find.byKey(Key('cost_section_subtotal_${entry.key}')))
            .data,
        entry.value,
      );
    }
  });

  testWidgets('puts each line in its own section', (tester) async {
    await tester.pumpWidget(
      app(loaded([equipmentLine(id: 'q1'), materialLine(id: 'm1')])),
    );

    expect(
      top(tester, 'cost_line_m1'),
      lessThan(top(tester, 'cost_section_header_labor')),
    );
    expect(
      top(tester, 'cost_line_q1'),
      greaterThan(top(tester, 'cost_section_header_equipment')),
    );
  });

  testWidgets('puts a labor line under the Labor header', (tester) async {
    await tester.pumpWidget(
      app(loaded([laborLine(id: 'l1'), equipmentLine(id: 'q1')])),
    );

    expect(
      top(tester, 'cost_line_l1'),
      greaterThan(top(tester, 'cost_section_header_labor')),
    );
    expect(
      top(tester, 'cost_line_l1'),
      lessThan(top(tester, 'cost_section_header_equipment')),
    );
  });

  testWidgets('scrolls the section headers away with the list', (tester) async {
    await tester.pumpWidget(
      app(
        loaded([
          materialLine(id: 'm1'),
          for (var i = 0; i < 30; i++) equipmentLine(id: 'q$i'),
        ]),
      ),
    );
    final before = top(tester, 'cost_section_header_material');

    await tester.drag(
      find.byKey(const Key('cost_sections_list')),
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();

    expect(
      tester
          .getTopLeft(find.byKey(const Key('cost_section_header_material')))
          .dy,
      lessThan(before),
    );
  });

  testWidgets('keeps an empty section in place with its placeholder', (
    tester,
  ) async {
    await tester.pumpWidget(app(loaded([materialLine()])));

    expect(find.byKey(const Key('cost_section_header_labor')), findsOneWidget);
    expect(
      find.byKey(const Key('cost_section_header_equipment')),
      findsOneWidget,
    );
    expect(
      find.byKey(CostSectionsList.emptySectionKey(CostItemType.labor)),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(
              CostSectionsList.emptySectionKey(CostItemType.equipment),
            ),
          )
          .data,
      'No equipment costs yet',
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(CostSectionsList.emptySectionKey(CostItemType.labor)),
          )
          .data,
      l10n.costSectionEmptyLabor,
    );
    expect(
      find.byKey(CostSectionsList.emptySectionKey(CostItemType.material)),
      findsNothing,
    );
    for (final type in CostItemType.values) {
      expect(find.byKey(CostSectionsList.examplesKey(type)), findsNothing);
    }
    expect(find.byKey(CostSectionsList.addFirstCostButtonKey), findsNothing);
    expect(find.byKey(CostSectionsList.emptyEstimateTitleKey), findsNothing);
  });

  testWidgets(
    'shows the Materials placeholder when only other sections have lines',
    (tester) async {
      await tester.pumpWidget(app(loaded([laborLine()])));

      expect(find.text(l10n.costSectionEmptyMaterial), findsOneWidget);
      expect(find.text(l10n.costSectionEmptyLabor), findsNothing);
    },
  );

  testWidgets(
    'shows no section placeholder while the whole estimate is empty',
    (tester) async {
      await tester.pumpWidget(app(loaded(const [])));

      for (final type in CostItemType.values) {
        expect(
          find.byKey(CostSectionsList.emptySectionKey(type)),
          findsNothing,
        );
      }
    },
  );

  testWidgets('puts 12 dp above the first card and between cards, 28 below', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(loaded([materialLine(id: 'm1'), materialLine(id: 'm2')])),
    );

    final header = tester.getBottomLeft(
      find.byKey(const Key('cost_section_header_material')),
    );
    final first = tester.getRect(find.byKey(const Key('cost_line_frame_m1')));
    final second = tester.getRect(find.byKey(const Key('cost_line_frame_m2')));
    final next = tester.getTopLeft(
      find.byKey(const Key('cost_section_header_labor')),
    );
    expect(first.top - header.dy, CoreSpacing.space3);
    expect(second.top - first.bottom, CoreSpacing.space3);
    expect(next.dy - second.bottom, CoreSpacing.space7);
  });

  testWidgets(
    'shows examples and the first-cost button when everything is empty',
    (tester) async {
      await tester.pumpWidget(app(loaded(const [])));

      expect(find.text(l10n.costSectionExamplesMaterial), findsOneWidget);
      expect(find.text(l10n.costSectionExamplesLabor), findsOneWidget);
      expect(find.text(l10n.costSectionExamplesEquipment), findsOneWidget);
      expect(find.text(l10n.emptyEstimateTitle), findsOneWidget);
      expect(find.text(l10n.emptyEstimateBody), findsOneWidget);

      await tester.tap(find.byKey(CostSectionsList.addFirstCostButtonKey));

      expect(firstCostTaps, 1);
    },
  );

  testWidgets('reports which line was tapped', (tester) async {
    await tester.pumpWidget(app(loaded([materialLine(id: 'm7')])));

    await tester.tap(find.byKey(const Key('cost_line_m7')));

    expect(tappedLines, ['m7']);
  });

  testWidgets('fills only the line just added with the highlight colour', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        loaded([materialLine(id: 'm1'), materialLine(id: 'm2')]),
        highlightedItemId: 'm2',
      ),
    );
    Color? fillOf(String id) {
      final frame = find.byKey(Key('cost_line_frame_$id'));
      final box = tester.widget<DecoratedBox>(
        find.descendant(of: frame, matching: find.byType(DecoratedBox)),
      );
      return (box.decoration as BoxDecoration).color;
    }

    final colors = AppColorsExtension.of(
      tester.element(find.byKey(const Key('cost_line_frame_m2'))),
    );
    expect(fillOf('m2'), colors.backgroundBlueLight);
    expect(fillOf('m1'), colors.pageBackground);
  });

  group('scrolling to the line just added', () {
    List<CostItem> manyLines() => [
      materialLine(id: 'm1'),
      for (var i = 0; i < 30; i++) equipmentLine(id: 'q$i', name: 'Lift $i'),
    ];

    bool isOnScreen(WidgetTester tester, String key) {
      final rect = tester.getRect(find.byKey(Key(key), skipOffstage: false));
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      return rect.bottom <= screen.height && rect.top >= 0;
    }

    testWidgets('brings a line below the fold into view', (tester) async {
      await tester.pumpWidget(app(loaded(manyLines())));
      expect(isOnScreen(tester, 'cost_line_q29'), isFalse);

      await tester.pumpWidget(
        app(loaded(manyLines()), highlightedItemId: 'q29'),
      );
      await tester.pumpAndSettle();

      expect(isOnScreen(tester, 'cost_line_q29'), isTrue);
    });

    testWidgets('leaves the list where it is when the new line is already on '
        'screen', (tester) async {
      List<CostItem> lines() => [
        materialLine(id: 'm1'),
        materialLine(id: 'm2'),
        for (var i = 0; i < 20; i++) equipmentLine(id: 'q$i', name: 'Lift $i'),
      ];
      await tester.pumpWidget(app(loaded(lines())));
      final headerBefore = top(tester, 'cost_section_header_material');

      await tester.pumpWidget(
        app(
          loaded([...lines(), materialLine(id: 'm3')]),
          highlightedItemId: 'm3',
        ),
      );
      await tester.pumpAndSettle();

      expect(top(tester, 'cost_section_header_material'), headerBefore);
      expect(isOnScreen(tester, 'cost_line_m3'), isTrue);
    });

    testWidgets('moves the list only until the line is fully visible', (
      tester,
    ) async {
      await tester.pumpWidget(app(loaded(manyLines())));

      await tester.pumpWidget(
        app(loaded(manyLines()), highlightedItemId: 'q10'),
      );
      await tester.pumpAndSettle();

      final rect = tester.getRect(find.byKey(const Key('cost_line_q10')));
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(rect.bottom, lessThanOrEqualTo(screen.height));
      expect(rect.bottom, greaterThan(screen.height - 40));
    });

    testWidgets('brings a line above the top edge into view', (tester) async {
      await tester.pumpWidget(app(loaded(manyLines())));
      await tester.drag(
        find.byKey(const Key('cost_sections_list')),
        const Offset(0, -3000),
      );
      await tester.pumpAndSettle();
      expect(isOnScreen(tester, 'cost_line_m1'), isFalse);

      await tester.pumpWidget(
        app(loaded(manyLines()), highlightedItemId: 'm1'),
      );
      await tester.pumpAndSettle();

      expect(isOnScreen(tester, 'cost_line_m1'), isTrue);
    });

    testWidgets('waits for the line to arrive when the list reloads', (
      tester,
    ) async {
      final before = manyLines();
      await tester.pumpWidget(app(loaded(before), highlightedItemId: 'q30'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        app(
          loaded([...before, equipmentLine(id: 'q30', name: 'Lift 30')]),
          highlightedItemId: 'q30',
        ),
      );
      await tester.pumpAndSettle();

      expect(isOnScreen(tester, 'cost_line_q30'), isTrue);
    });

    testWidgets('scrolls again when the same line is marked after the mark '
        'was cleared', (tester) async {
      await tester.pumpWidget(
        app(loaded(manyLines()), highlightedItemId: 'q29'),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(app(loaded(manyLines())));
      await tester.drag(
        find.byKey(const Key('cost_sections_list')),
        const Offset(0, 3000),
      );
      await tester.pumpAndSettle();
      expect(isOnScreen(tester, 'cost_line_q29'), isFalse);

      await tester.pumpWidget(
        app(loaded(manyLines()), highlightedItemId: 'q29'),
      );
      await tester.pumpAndSettle();

      expect(isOnScreen(tester, 'cost_line_q29'), isTrue);
    });

    testWidgets('does not pull the list back once the user scrolled away', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(loaded(manyLines()), highlightedItemId: 'q29'),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const Key('cost_sections_list')),
        const Offset(0, 3000),
      );
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        app(loaded(manyLines()), highlightedItemId: 'q29'),
      );
      await tester.pumpAndSettle();

      expect(isOnScreen(tester, 'cost_line_q29'), isFalse);
    });
  });

  group('unfinished line', () {
    testWidgets('sits first in its section, above the saved lines', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(loaded([materialLine(id: 'm1')]), unfinishedLine: unfinishedLine()),
      );

      expect(
        top(tester, 'cost_section_header_material'),
        lessThan(
          tester.getTopLeft(find.byKey(UnfinishedCostLineRow.rowKey)).dy,
        ),
      );
      expect(
        tester.getTopLeft(find.byKey(UnfinishedCostLineRow.rowKey)).dy,
        lessThan(top(tester, 'cost_line_m1')),
      );
    });

    testWidgets('replaces the placeholder of a section with no saved line', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(loaded([laborLine()]), unfinishedLine: unfinishedLine()),
      );

      expect(find.byKey(UnfinishedCostLineRow.rowKey), findsOneWidget);
      expect(
        find.byKey(CostSectionsList.emptySectionKey(CostItemType.material)),
        findsNothing,
      );
      expect(
        tester.getTopLeft(find.byKey(UnfinishedCostLineRow.rowKey)).dy,
        lessThan(top(tester, 'cost_section_header_labor')),
      );
    });

    testWidgets('makes an estimate with no saved line no longer empty', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(loaded(const []), unfinishedLine: unfinishedLine()),
      );

      expect(find.byKey(UnfinishedCostLineRow.rowKey), findsOneWidget);
      expect(find.byKey(CostSectionsList.emptyEstimateTitleKey), findsNothing);
      expect(find.byKey(CostSectionsList.addFirstCostButtonKey), findsNothing);
      for (final type in CostItemType.values) {
        expect(find.byKey(CostSectionsList.examplesKey(type)), findsNothing);
      }
      for (final type in [CostItemType.labor, CostItemType.equipment]) {
        expect(
          find.byKey(CostSectionsList.emptySectionKey(type)),
          findsOneWidget,
        );
      }
    });

    testWidgets('keeps the subtotal the bloc worked out', (tester) async {
      await tester.pumpWidget(
        app(loaded([materialLine()]), unfinishedLine: unfinishedLine()),
      );

      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('cost_section_subtotal_material')),
            )
            .data,
        r'$100.00',
      );
    });

    testWidgets('shows no unfinished line when there is none', (tester) async {
      await tester.pumpWidget(app(loaded([materialLine()])));

      expect(find.byKey(UnfinishedCostLineRow.rowKey), findsNothing);
    });

    testWidgets('reports a tap on the unfinished line with that line', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(loaded([materialLine()]), unfinishedLine: unfinishedLine()),
      );

      await tester.tap(find.byKey(UnfinishedCostLineRow.rowKey));

      expect(tappedUnfinishedLines, [unfinishedLine()]);
      expect(tappedLines, isEmpty);
    });
  });

  testWidgets('ends only a line the server has not received with Not synced', (
    tester,
  ) async {
    final costs = CostItemsLoaded(
      items: [
        materialLine(id: 'synced'),
        materialLine(id: 'waiting'),
      ],
      materialsSubtotal: 100,
      laborSubtotal: 0,
      equipmentSubtotal: 0,
      notSyncedIds: const {'waiting'},
    );

    await tester.pumpWidget(app(costs));

    expect(
      find.byKey(const Key('cost_line_not_synced_waiting')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('cost_line_not_synced_synced')), findsNothing);
    expect(find.text(l10n.costLineNotSynced), findsOneWidget);
  });

  testWidgets('removes Not synced with no message once the line syncs', (
    tester,
  ) async {
    final items = [materialLine(id: 'waiting')];
    CostItemsLoaded costs(Set<String> notSynced) => CostItemsLoaded(
      items: items,
      materialsSubtotal: 100,
      laborSubtotal: 0,
      equipmentSubtotal: 0,
      notSyncedIds: notSynced,
    );
    await tester.pumpWidget(app(costs({'waiting'})));

    await tester.pumpWidget(app(costs({})));

    expect(find.text(l10n.costLineNotSynced), findsNothing);
    expect(find.byKey(const Key('cost_line_waiting')), findsOneWidget);
  });

  group('sync line', () {
    CostItemsLoaded waiting(int count, {bool overdue = false}) =>
        CostItemsLoaded(
          items: [
            for (var i = 0; i < count; i++) materialLine(id: 'm$i'),
            for (var i = 0; i < 30; i++) equipmentLine(id: 'q$i'),
          ],
          materialsSubtotal: 100,
          laborSubtotal: 0,
          equipmentSubtotal: 300,
          notSyncedIds: {for (var i = 0; i < count; i++) 'm$i'},
          isSyncOverdue: overdue,
        );

    final syncLine = find.byKey(CostSectionsList.syncNoteKey);
    final firstHeader = find.byKey(const Key('cost_section_header_material'));

    testWidgets('is left out while every line is synced', (tester) async {
      await tester.pumpWidget(app(loaded([materialLine()])));

      expect(syncLine, findsNothing);
    });

    testWidgets('says how many lines are not synced yet', (tester) async {
      await tester.pumpWidget(app(waiting(1)));

      expect(
        tester.widget<Text>(syncLine).data,
        '1 line not synced yet. You can send once it syncs.',
      );
    });

    testWidgets('words more than one line for each of them', (tester) async {
      await tester.pumpWidget(app(waiting(3)));

      expect(
        tester.widget<Text>(syncLine).data,
        '3 lines not synced yet. You can send once they sync.',
      );
    });

    testWidgets('asks to check the sign-in once a line is overdue', (
      tester,
    ) async {
      await tester.pumpWidget(app(waiting(1, overdue: true)));

      expect(
        tester.widget<Text>(syncLine).data,
        '1 line not synced. Check that you are signed in.',
      );
    });

    testWidgets('is removed once every line is synced', (tester) async {
      await tester.pumpWidget(app(waiting(1)));

      await tester.pumpWidget(app(waiting(0)));

      expect(syncLine, findsNothing);
    });

    testWidgets('is the first line of the list, 4 dp from the top, 16 dp from '
        'the left and 8 dp above the first section header', (tester) async {
      await tester.pumpWidget(app(waiting(1)));
      final list = tester.getRect(find.byKey(const Key('cost_sections_list')));
      final line = tester.getRect(syncLine);

      expect(line.top - list.top, 4);
      expect(line.left - list.left, 16);
      expect(tester.getTopLeft(firstHeader).dy - line.bottom, 8);
    });

    testWidgets('keeps the small body text in the body colour', (tester) async {
      await tester.pumpWidget(app(waiting(1)));
      final context = tester.element(syncLine);
      final style = tester.widget<Text>(syncLine).style!;

      expect(
        style,
        context.textTheme.bodySmallRegular.copyWith(
          color: context.colorTheme.textBody,
        ),
      );
    });

    testWidgets('is read before the first section header', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(app(waiting(1)));
      final labels = [
        for (final node in tester.semantics.simulatedAccessibilityTraversal())
          node.label,
      ];
      final syncAt = labels.indexWhere(
        (label) => label.contains(l10n.estimateLinesNotSyncedYet(1)),
      );
      final headerAt = labels.indexWhere(
        (label) => label.contains(l10n.costSectionMaterials),
      );

      expect(syncAt, isNonNegative);
      expect(syncAt, lessThan(headerAt));
      semantics.dispose();
    });

    testWidgets('scrolls away with the list', (tester) async {
      await tester.pumpWidget(app(waiting(1)));
      final before = tester.getTopLeft(syncLine).dy;

      await tester.drag(
        find.byKey(const Key('cost_sections_list')),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(syncLine).dy, before - 300);
    });
  });
}
