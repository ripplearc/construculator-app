import 'dart:async';

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/presentation/pages/cost_item_form_screen.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_to_estimate_footer.dart';
import 'package:construculator/features/estimation/presentation/widgets/confirmation_dialog.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_header.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../libraries/estimation/helpers/estimation_test_data_map_factory.dart';
import '../../helpers/cost_estimation_details_page_test_setup.dart';
import '../../helpers/cost_item_test_data_map_factory.dart';

void main() {
  setUpCostEstimationDetailsPageTests();

  group('CostEstimationDetailsPage', () {
    group('Add to estimate', () {
      Future<void> openEquipmentSheet(
        WidgetTester tester, {
        bool seedsEstimate = true,
        Completer<void>? heldEstimateLoad,
      }) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        if (seedsEstimate) seedEstimate();
        final settle = heldEstimateLoad == null;
        await pumpAppAtRoute(
          tester,
          testEstimationRoute,
          beforePump: settle
              ? null
              : () {
                  fakeSupabase.shouldDelayOperations = true;
                  fakeSupabase.completer = heldEstimateLoad;
                },
          settle: settle,
        );
        fakeSupabase.shouldDelayOperations = false;
        await tapAddCost(tester, CostItemType.equipment, settle: settle);
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await pumpFrames(tester, settle: settle);
      }

      Future<void> fillValidDayForm(
        WidgetTester tester, {
        bool settle = true,
      }) async {
        await tester.enterText(
          find.byKey(const Key('equipment_name_field')),
          'Scissor lift',
        );
        await tester.enterText(find.byKey(const Key('duration_field')), '4');
        await tester.enterText(find.byKey(const Key('rate_field')), '145');
        await pumpFrames(tester, settle: settle);
      }

      testWidgets('starts disabled and names the equipment name as missing', (
        tester,
      ) async {
        await openEquipmentSheet(tester);

        expect(find.text('Adds to this estimate'), findsOneWidget);
        expect(find.text('Needs a name before it can total'), findsOneWidget);
        expect(
          find.text('Enter an equipment name to continue'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('cost_item_total_label')), findsNothing);
      });

      testWidgets('names the next missing field as the form is filled', (
        tester,
      ) async {
        await openEquipmentSheet(tester);

        await tester.enterText(
          find.byKey(const Key('equipment_name_field')),
          'Scissor lift',
        );
        await tester.pumpAndSettle();
        expect(find.text('Enter a duration to continue'), findsOneWidget);

        await tester.enterText(find.byKey(const Key('duration_field')), '4');
        await tester.pumpAndSettle();
        expect(find.text('Enter a rate to continue'), findsOneWidget);

        await tester.enterText(find.byKey(const Key('duration_field')), '0');
        await tester.pumpAndSettle();
        expect(find.text('Fix the duration to continue'), findsOneWidget);
      });

      testWidgets('shows the live line total and the estimate total after', (
        tester,
      ) async {
        await openEquipmentSheet(tester);

        await fillValidDayForm(tester);

        expect(find.text(r'$580.00'), findsOneWidget);
        expect(find.text(r' total  $2,993.62 →'), findsOneWidget);
        expect(find.text(r'$3,573.62'), findsOneWidget);
        expect(find.text('Add to estimate'), findsOneWidget);
      });

      testWidgets('shows a dash for the estimate total when the estimate '
          'could not be loaded', (tester) async {
        await openEquipmentSheet(tester, seedsEstimate: false);

        await fillValidDayForm(tester);

        expect(find.text(r'$580.00'), findsOneWidget);
        expect(find.text(r' total  — →'), findsOneWidget);
        expect(zeroDollarsInAddToEstimatePanel(), findsNothing);
      });

      testWidgets('shows a dash for the estimate total while the estimate is '
          'still loading, then the total once it arrives', (tester) async {
        final estimateLoad = Completer<void>();
        await openEquipmentSheet(tester, heldEstimateLoad: estimateLoad);

        await fillValidDayForm(tester, settle: false);

        expect(find.text(r' total  — →'), findsOneWidget);
        expect(zeroDollarsInAddToEstimatePanel(), findsNothing);

        estimateLoad.complete();
        await tester.pumpAndSettle();

        expect(find.text(r' total  $2,993.62 →'), findsOneWidget);
        expect(find.text(r'$3,573.62'), findsOneWidget);
      });

      testWidgets('adding saves the line, closes the sheet and shows the '
          'toast', (tester) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);

        await tester.tap(addButton());
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.text('Added to Bedroom 2'), findsOneWidget);
        final inserts = fakeSupabase
            .getMethodCallsFor('insert')
            .where((c) => c['table'] == DatabaseConstants.costItemsTable);
        expect(inserts, hasLength(1));
        final saved = inserts.single['data'] as Map<String, dynamic>;
        expect(saved['estimate_id'], testEstimationId);
        expect(saved['item_total_cost'], 580);
      });

      testWidgets('marks the equipment line just added and moves the mark to '
          'the next one', (tester) async {
        await openEquipmentSheet(tester);
        expect(highlightedLine(tester), isNull);
        await fillValidDayForm(tester);
        await tester.tap(addButton());
        await tester.pumpAndSettle();
        final first = highlightedLine(tester);
        expect(first, isNotNull);

        await tapAddCost(tester, CostItemType.equipment);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await tester.pumpAndSettle();
        await fillValidDayForm(tester);
        await tester.tap(addButton());
        await tester.pumpAndSettle();

        expect(highlightedLine(tester), isNotNull);
        expect(highlightedLine(tester), isNot(first));
      });

      testWidgets('does not draw the added toast over the line just added at '
          'the end of a long list', (tester) async {
        fakeSupabase.addTableData(DatabaseConstants.costItemsTable, [
          for (var i = 0; i < 14; i++)
            CostItemTestDataMapFactory.createEquipmentItemData(
              id: 'seed-q$i',
              estimateId: testEstimationId,
              itemName: 'Lift $i',
              itemTotalCost: 100,
            ),
        ]);
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);

        await tester.tap(addButton());
        await tester.pumpAndSettle();

        final newLine = tester.getRect(
          find.byKey(Key('cost_line_${highlightedLine(tester)}')),
        );
        final toast = tester.getRect(find.text('Added to Bedroom 2'));
        expect(newLine.overlaps(toast), isFalse);
      });

      testWidgets('reloads the estimate total after an add', (tester) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        final loadsBefore = fakeSupabase
            .getMethodCallsFor('selectSingle')
            .length;

        await tester.tap(addButton());
        await tester.pumpAndSettle();

        expect(
          fakeSupabase.getMethodCallsFor('selectSingle'),
          hasLength(loadsBefore + 1),
        );
      });

      testWidgets('keeps the sheet open and shows the error line above the '
          'button when the save fails', (tester) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        fakeSupabase.shouldThrowOnInsert = true;
        fakeSupabase.insertExceptionType = SupabaseExceptionType.socket;
        fakeSupabase.insertErrorMessage = 'Connection failed';

        await tester.tap(addButton());
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(AddToEstimateFooter.errorKey),
            matching: find.text(l10n.addToEstimateFailedError),
          ),
          findsOneWidget,
        );
        expect(find.text('Added to Bedroom 2'), findsNothing);

        fakeSupabase.shouldThrowOnInsert = false;
        await tester.tap(addButton());
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text('Added to Bedroom 2'), findsOneWidget);
      });

      testWidgets('a fee larger than the base cost asks before adding', (
        tester,
      ) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        await tester.ensureVisible(find.byKey(const Key('delivery_fee_row')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('delivery_fee_row')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('delivery_fee_field')),
          '8500',
        );
        await tester.pumpAndSettle();

        await tester.tap(addButton());
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('outsized_fee_dialog_title')),
          findsOneWidget,
        );
        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(
          fakeSupabase
              .getMethodCallsFor('insert')
              .where((c) => c['table'] == DatabaseConstants.costItemsTable),
          isEmpty,
        );

        await tester.tap(
          find.byKey(const Key('outsized_fee_dialog_add_it_button')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text('Added to Bedroom 2'), findsOneWidget);
      });

      testWidgets('a fee within the base cost adds without asking', (
        tester,
      ) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        await tester.ensureVisible(find.byKey(const Key('delivery_fee_row')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('delivery_fee_row')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('delivery_fee_field')),
          '85',
        );
        await tester.pumpAndSettle();

        await tester.tap(addButton());
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('outsized_fee_dialog_title')),
          findsNothing,
        );
        expect(find.text('Added to Bedroom 2'), findsOneWidget);
      });

      testWidgets('shows the delivery fee inside the line total', (
        tester,
      ) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        await tester.ensureVisible(find.byKey(const Key('delivery_fee_row')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('delivery_fee_row')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('delivery_fee_field')),
          '85',
        );
        await tester.pumpAndSettle();

        expect(find.text(r'$665.00'), findsOneWidget);
        expect(find.text('incl. delivery'), findsOneWidget);
        expect(find.text(r'+$85.00'), findsOneWidget);
        expect(find.text(r'$3,658.62'), findsOneWidget);
      });

      testWidgets('a Job line shows the amount as the total', (tester) async {
        await openEquipmentSheet(tester);
        await tester.enterText(
          find.byKey(const Key('equipment_name_field')),
          'Dumpster',
        );
        await tester.tap(find.byKey(const Key('job_method_chip')));
        await tester.pumpAndSettle();
        expect(find.text('Enter an amount to continue'), findsOneWidget);

        await tester.enterText(find.byKey(const Key('amount_field')), '400');
        await tester.pumpAndSettle();

        expect(find.text(r'$400.00'), findsOneWidget);
        expect(find.text(r'$3,393.62'), findsOneWidget);
      });

      testWidgets('closing the sheet without adding reloads the estimate', (
        tester,
      ) async {
        await openEquipmentSheet(tester);
        final loadsBefore = fakeSupabase
            .getMethodCallsFor('selectSingle')
            .length;

        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();

        expect(
          fakeSupabase.getMethodCallsFor('selectSingle'),
          hasLength(loadsBefore + 1),
        );
        expect(find.text('Added to Bedroom 2'), findsNothing);
      });

      testWidgets('the next sheet adds the saved line to the estimate total', (
        tester,
      ) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);

        await tester.tap(addButton());
        await tester.pumpAndSettle();
        await tapAddCost(tester, CostItemType.equipment);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await tester.pumpAndSettle();
        await fillValidDayForm(tester);

        expect(find.text(r' total  $3,573.62 →'), findsOneWidget);
        expect(find.text(r'$4,153.62'), findsOneWidget);
      });

      testWidgets('dismissing the sheet while saving still confirms the add', (
        tester,
      ) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        fakeSupabase.shouldDelayOperations = true;
        fakeSupabase.completer = Completer();

        await tester.tap(addButton());
        await tester.pump();
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text('Added to Bedroom 2'), findsNothing);

        fakeSupabase.completer!.complete();
        fakeSupabase.shouldDelayOperations = false;
        await tester.pumpAndSettle();

        expect(find.text('Added to Bedroom 2'), findsOneWidget);
      });

      testWidgets('a second tap on Add while saving does not save twice', (
        tester,
      ) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        fakeSupabase.shouldDelayOperations = true;
        fakeSupabase.completer = Completer();

        await tester.tap(addButton());
        await tester.pump();
        await tester.tap(addButton(), warnIfMissed: false);
        await tester.pump();
        fakeSupabase.completer!.complete();
        fakeSupabase.shouldDelayOperations = false;
        await tester.pumpAndSettle();

        expect(
          fakeSupabase
              .getMethodCallsFor('insert')
              .where((c) => c['table'] == DatabaseConstants.costItemsTable),
          hasLength(1),
        );
      });

      testWidgets('hides the error line while the next save runs', (
        tester,
      ) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        fakeSupabase.shouldThrowOnInsert = true;
        fakeSupabase.insertExceptionType = SupabaseExceptionType.socket;
        fakeSupabase.insertErrorMessage = 'Connection failed';
        await tester.tap(addButton());
        await tester.pumpAndSettle();
        expect(find.byKey(AddToEstimateFooter.errorKey), findsOneWidget);

        fakeSupabase.shouldThrowOnInsert = false;
        fakeSupabase.shouldDelayOperations = true;
        final heldSave = Completer<void>();
        fakeSupabase.completer = heldSave;
        addTearDown(() {
          if (!heldSave.isCompleted) heldSave.complete();
        });
        await tester.tap(addButton());
        await tester.pump();

        expect(find.byKey(AddToEstimateFooter.errorKey), findsNothing);

        heldSave.complete();
        fakeSupabase.shouldDelayOperations = false;
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
      });

      testWidgets('a save that fails after the sheet was dismissed still shows '
          'the error', (tester) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        fakeSupabase.shouldDelayOperations = true;
        fakeSupabase.completer = Completer();
        fakeSupabase.shouldThrowOnInsert = true;
        fakeSupabase.insertExceptionType = SupabaseExceptionType.socket;
        fakeSupabase.insertErrorMessage = 'Connection failed';

        await tester.tap(addButton());
        await tester.pump();
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        fakeSupabase.completer!.complete();
        fakeSupabase.shouldDelayOperations = false;
        await tester.pumpAndSettle();

        expect(find.text(l10n.addToEstimateFailedError), findsOneWidget);
        expect(find.text('Added to Bedroom 2'), findsNothing);
      });

      testWidgets('the toast names the estimate the sheet was opened from', (
        tester,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        fakeSupabase.addTableData(DatabaseConstants.costEstimatesTable, [
          EstimationTestDataMapFactory.createFakeEstimationData(
            id: testEstimationId,
            estimateName: 'Kitchen',
            totalCost: 1,
          ),
        ]);
        fakeSupabase.addTableData(DatabaseConstants.costItemsTable, [
          CostItemTestDataMapFactory.createMaterialItemData(
            id: 'seed-1',
            estimateId: testEstimationId,
            itemTotalCost: 100,
          ),
        ]);
        await pumpAppAtRoute(tester, testEstimationRoute);
        await tapAddCost(tester, CostItemType.equipment);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await tester.pumpAndSettle();
        await fillValidDayForm(tester);

        expect(find.text('Kitchen'), findsOneWidget);
        expect(find.text(r' total  $100.00 →'), findsOneWidget);

        await tester.tap(addButton());
        await tester.pumpAndSettle();

        expect(find.text('Added to Kitchen'), findsOneWidget);
      });
      testWidgets('a delivery fee above the largest keeps Add on', (
        tester,
      ) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        await tester.ensureVisible(find.byKey(const Key('delivery_fee_row')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('delivery_fee_row')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('delivery_fee_field')),
          '1000000',
        );
        await tester.pumpAndSettle();

        expect(find.text('Fix the delivery fee to continue'), findsNothing);
        expect(find.text('Add to estimate'), findsOneWidget);
      });

      testWidgets('dismissing the sheet after a failed save does not repeat '
          'the error', (tester) async {
        await openEquipmentSheet(tester);
        await fillValidDayForm(tester);
        fakeSupabase.shouldThrowOnInsert = true;
        fakeSupabase.insertExceptionType = SupabaseExceptionType.socket;
        fakeSupabase.insertErrorMessage = 'Connection failed';
        await tester.tap(addButton());
        await tester.pumpAndSettle();
        expect(find.byKey(AddToEstimateFooter.errorKey), findsOneWidget);

        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text(l10n.addToEstimateFailedError), findsNothing);
      });
    });
  });
}
