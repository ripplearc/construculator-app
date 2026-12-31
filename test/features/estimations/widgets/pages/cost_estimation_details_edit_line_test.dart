import 'dart:async';

import 'package:construculator/features/estimation/presentation/bloc/added_line_highlight_cubit/added_line_highlight_cubit.dart';
import 'package:construculator/features/estimation/presentation/pages/cost_item_form_screen.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_cost_bottom_bar.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_to_estimate_footer.dart';
import 'package:construculator/features/estimation/presentation/widgets/confirmation_dialog.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_line_row.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_header.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/cost_estimation_details_page_test_setup.dart';
import '../../helpers/cost_item_test_data_map_factory.dart';

void main() {
  setUpCostEstimationDetailsPageTests();

  group('CostEstimationDetailsPage', () {
    group('Editing a line', () {
      Future<void> openLine(
        WidgetTester tester,
        List<Map<String, dynamic>> lines,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        seedEstimate();
        fakeSupabase.addTableData(DatabaseConstants.costItemsTable, lines);
        await pumpAppAtRoute(tester, testEstimationRoute);
      }

      Map<String, dynamic> scissorLift() =>
          CostItemTestDataMapFactory.createEquipmentItemData(
            id: 'q1',
            estimateId: testEstimationId,
            itemName: 'Scissor lift',
            duration: 3.0,
            dailyRate: 200.0,
            itemTotalCost: 600.0,
          );

      Finder lineRow(String id) => find.byKey(Key('cost_line_frame_$id'));

      testWidgets('tapping an equipment line opens its sheet, filled in', (
        tester,
      ) async {
        await openLine(tester, [scissorLift()]);

        await tester.tap(lineRow('q1'));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.text(l10n.saveThisLineButton), findsOneWidget);
        expect(find.text('Scissor lift'), findsWidgets);
      });

      testWidgets('saving a change shows the new total on the line and adds '
          'no line or toast', (tester) async {
        await openLine(tester, [scissorLift()]);
        await tester.tap(lineRow('q1'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('duration_field')), '4');
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(
          find.descendant(of: lineRow('q1'), matching: find.text(r'$800.00')),
          findsOneWidget,
        );
        expect(find.text('Added to Bedroom 2'), findsNothing);
        expect(
          fakeSupabase
              .getMethodCallsFor('insert')
              .where((c) => c['table'] == DatabaseConstants.costItemsTable),
          isEmpty,
        );
      });

      testWidgets('a saved change does not mark the line as just added', (
        tester,
      ) async {
        await openLine(tester, [scissorLift()]);
        await tester.tap(lineRow('q1'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('duration_field')), '4');
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
        await tester.pumpAndSettle();

        expect(
          BlocProvider.of<AddedLineHighlightCubit>(
            tester.element(find.byType(Scaffold).first),
          ).state,
          isNull,
        );
      });

      testWidgets('deleting takes the line off the list', (tester) async {
        await openLine(tester, [scissorLift()]);
        await tester.tap(lineRow('q1'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(AddToEstimateFooter.deleteButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(lineRow('q1'), findsNothing);
        expect(find.text(l10n.costSectionExamplesEquipment), findsOneWidget);
      });

      testWidgets('a save that fails after the sheet was closed shows the '
          'change was not saved and keeps the line', (tester) async {
        await openLine(tester, [scissorLift()]);
        await tester.tap(lineRow('q1'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('duration_field')), '4');
        await tester.pumpAndSettle();
        fakeSupabase.shouldDelayOperations = true;
        fakeSupabase.completer = Completer();
        fakeSupabase.shouldThrowOnUpdate = true;
        fakeSupabase.updateExceptionType = SupabaseExceptionType.socket;
        fakeSupabase.updateErrorMessage = 'Connection failed';

        await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
        await tester.pump();
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        fakeSupabase.completer!.complete();
        fakeSupabase.shouldDelayOperations = false;
        await tester.pumpAndSettle();

        expect(find.text(l10n.saveLineFailedError), findsOneWidget);
        expect(find.text(l10n.deleteLineFailedError), findsNothing);
        expect(
          find.descendant(of: lineRow('q1'), matching: find.text(r'$600.00')),
          findsOneWidget,
        );
      });

      testWidgets('a delete that fails after the sheet was closed shows the '
          'line was not deleted and keeps the line', (tester) async {
        await openLine(tester, [scissorLift()]);
        await tester.tap(lineRow('q1'));
        await tester.pumpAndSettle();
        fakeSupabase.shouldDelayOperations = true;
        fakeSupabase.completer = Completer();
        fakeSupabase.shouldThrowOnDelete = true;
        fakeSupabase.deleteExceptionType = SupabaseExceptionType.socket;
        fakeSupabase.deleteErrorMessage = 'Connection failed';

        await tester.tap(find.byKey(AddToEstimateFooter.deleteButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pump();
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        fakeSupabase.completer!.complete();
        fakeSupabase.shouldDelayOperations = false;
        await tester.pumpAndSettle();

        expect(find.text(l10n.deleteLineFailedError), findsOneWidget);
        expect(find.text(l10n.saveLineFailedError), findsNothing);
        expect(lineRow('q1'), findsOneWidget);
      });

      testWidgets('two quick taps on a line open one sheet', (tester) async {
        await openLine(tester, [scissorLift()]);

        final tapRow = tester
            .widget<CostLineRow>(find.byType(CostLineRow))
            .onTap!;
        tapRow();
        tapRow();
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
      });

      testWidgets('a line can be opened again once its sheet is closed', (
        tester,
      ) async {
        await openLine(tester, [scissorLift()]);
        await tester.tap(lineRow('q1'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();

        await tester.tap(lineRow('q1'));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
      });

      Map<String, dynamic> drywall() =>
          CostItemTestDataMapFactory.createMaterialItemData(
            id: 'm1',
            estimateId: testEstimationId,
            itemName: 'Drywall sheets',
            unitPrice: 100.0,
            quantity: 5.0,
            itemTotalCost: 500.0,
          );

      String barTotal(WidgetTester tester) =>
          tester.widget<Text>(find.byKey(AddCostBottomBar.totalKey)).data!;

      testWidgets('tapping a material line opens its sheet, filled in', (
        tester,
      ) async {
        await openLine(tester, [drywall()]);

        await tester.tap(lineRow('m1'));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.text(l10n.saveThisLineButton), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(SheetHeader),
            matching: find.text('Drywall sheets'),
          ),
          findsOneWidget,
        );
      });

      testWidgets('saving a change to a material line shows its new total '
          'and adds no line or toast', (tester) async {
        await openLine(tester, [drywall()]);
        expect(barTotal(tester), r'$500.00');
        await tester.tap(lineRow('m1'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('material_quantity_field')),
          '7',
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(CoreNumberKeypad.confirmButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(
          find.descendant(of: lineRow('m1'), matching: find.text(r'$700.00')),
          findsOneWidget,
        );
        expect(barTotal(tester), r'$700.00');
        expect(find.text('Added to Bedroom 2'), findsNothing);
        expect(
          BlocProvider.of<AddedLineHighlightCubit>(
            tester.element(find.byType(Scaffold).first),
          ).state,
          isNull,
        );
      });

      testWidgets('deleting a material line takes it off the list', (
        tester,
      ) async {
        await openLine(tester, [drywall()]);
        await tester.tap(lineRow('m1'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(AddToEstimateFooter.deleteButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(lineRow('m1'), findsNothing);
        expect(barTotal(tester), r'$0.00');
      });

      testWidgets('a save that fails after the sheet was closed shows the '
          'change was not saved and keeps the material line', (tester) async {
        await openLine(tester, [drywall()]);
        await tester.tap(lineRow('m1'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('material_quantity_field')),
          '7',
        );
        await tester.pumpAndSettle();
        fakeSupabase.shouldDelayOperations = true;
        fakeSupabase.completer = Completer();
        fakeSupabase.shouldThrowOnUpdate = true;
        fakeSupabase.updateExceptionType = SupabaseExceptionType.socket;
        fakeSupabase.updateErrorMessage = 'Connection failed';

        await tester.tap(find.byKey(CoreNumberKeypad.confirmButtonKey));
        await tester.pump();
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        fakeSupabase.completer!.complete();
        fakeSupabase.shouldDelayOperations = false;
        await tester.pumpAndSettle();

        expect(find.text(l10n.saveLineFailedError), findsOneWidget);
        expect(find.text(l10n.deleteLineFailedError), findsNothing);
        expect(
          find.descendant(of: lineRow('m1'), matching: find.text(r'$500.00')),
          findsOneWidget,
        );
      });

      testWidgets('a delete that fails after the sheet was closed shows the '
          'line was not deleted and keeps the material line', (tester) async {
        await openLine(tester, [drywall()]);
        await tester.tap(lineRow('m1'));
        await tester.pumpAndSettle();
        fakeSupabase.shouldDelayOperations = true;
        fakeSupabase.completer = Completer();
        fakeSupabase.shouldThrowOnDelete = true;
        fakeSupabase.deleteExceptionType = SupabaseExceptionType.socket;
        fakeSupabase.deleteErrorMessage = 'Connection failed';

        await tester.tap(find.byKey(AddToEstimateFooter.deleteButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pump();
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        fakeSupabase.completer!.complete();
        fakeSupabase.shouldDelayOperations = false;
        await tester.pumpAndSettle();

        expect(find.text(l10n.deleteLineFailedError), findsOneWidget);
        expect(find.text(l10n.saveLineFailedError), findsNothing);
        expect(lineRow('m1'), findsOneWidget);
      });

      testWidgets('a material line and an equipment line cannot both be '
          'opened at once', (tester) async {
        await openLine(tester, [drywall(), scissorLift()]);

        final rows = tester.widgetList<CostLineRow>(find.byType(CostLineRow));
        for (final row in rows) {
          row.onTap!();
        }
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
      });

      testWidgets('tapping a labor line opens no sheet yet', (tester) async {
        await openLine(tester, [
          CostItemTestDataMapFactory.createLaborItemData(
            id: 'l1',
            estimateId: testEstimationId,
            itemName: 'Framing crew',
          ),
        ]);

        await tester.tap(lineRow('l1'));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
      });

      testWidgets('closing an untouched sheet leaves the line as it was', (
        tester,
      ) async {
        await openLine(tester, [scissorLift()]);
        await tester.tap(lineRow('q1'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(fakeSupabase.getMethodCallsFor('update'), isEmpty);
        expect(lineRow('q1'), findsOneWidget);
      });
    });
  });
}
