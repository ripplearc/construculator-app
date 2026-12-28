import 'dart:convert';

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/features/estimation/presentation/pages/cost_item_form_screen.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_cost_bottom_bar.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_to_estimate_footer.dart';
import 'package:construculator/features/estimation/presentation/widgets/confirmation_dialog.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_line_card_frame.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_sections_list.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_header.dart';
import 'package:construculator/features/estimation/presentation/widgets/unfinished_cost_line_row.dart';
import 'package:construculator/libraries/identifiers/interfaces/id_generator.dart';
import 'package:construculator/libraries/identifiers/testing/fake_id_generator_impl.dart';
import 'package:construculator/libraries/storage/testing/user_space_test_values.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../libraries/estimation/helpers/estimation_test_data_map_factory.dart';
import '../../helpers/cost_estimation_details_page_test_setup.dart';
import '../../helpers/cost_item_test_data_map_factory.dart';

void main() {
  setUpCostEstimationDetailsPageTests();

  group('CostEstimationDetailsPage', () {
    group('Unfinished line', () {
      tearDown(() => setUserSpaceTestValues({}));

      UnfinishedCostLine paintLine({
        String estimateId = testEstimationId,
        String? costItemId,
      }) => UnfinishedCostLine(
        category: CostItemType.material,
        estimateId: estimateId,
        costItemId: costItemId,
        itemName: 'Interior paint',
        quantity: 3,
        unit: Unit.gallons,
        rate: 52,
        // The estimation module reads the phone's real clock, so the
        // line must be younger than 7 days by that clock.
        updatedAt: DateTime.now(),
      );

      Future<void> openWith(
        WidgetTester tester,
        UnfinishedCostLine line, {
        bool withSavedLines = true,
      }) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        if (withSavedLines) {
          seedEstimate();
        } else {
          fakeSupabase.addTableData(DatabaseConstants.costEstimatesTable, [
            EstimationTestDataMapFactory.createFakeEstimationData(
              id: testEstimationId,
            ),
          ]);
        }
        await pumpAppAtRoute(
          tester,
          testEstimationRoute,
          beforePump: () => setUserSpaceTestValues({
            'unfinished_cost_line.test-credential-id': jsonEncode(
              line.toJson(),
            ),
          }),
        );
      }

      Finder unfinishedRow() => find.byKey(UnfinishedCostLineRow.rowKey);

      String materialsSubtotal(WidgetTester tester) => tester
          .widget<Text>(find.byKey(const Key('cost_section_subtotal_material')))
          .data!;

      testWidgets('shows the line first in Materials and leaves it out of the '
          'subtotal', (tester) async {
        await openWith(tester, paintLine());

        expect(unfinishedRow(), findsOneWidget);
        expect(
          tester.getTopLeft(unfinishedRow()).dy,
          lessThan(
            tester.getTopLeft(find.byKey(const Key('cost_line_seed-1'))).dy,
          ),
        );
        expect(materialsSubtotal(tester), r'$2,993.62');
      });

      testWidgets('does not show a line typed for another estimate', (
        tester,
      ) async {
        await openWith(tester, paintLine(estimateId: 'other-estimate'));

        expect(unfinishedRow(), findsNothing);
      });

      testWidgets('reads the line again when a sheet closes with no '
          'change', (tester) async {
        await openWith(tester, paintLine(estimateId: 'other-estimate'));
        expect(unfinishedRow(), findsNothing);
        await tester.tap(find.byKey(const Key('cost_line_seed-1')));
        await tester.pumpAndSettle();

        await Modular.get<UnfinishedCostLineRepository>().save(paintLine());
        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(unfinishedRow(), findsOneWidget);
      });

      testWidgets('keeps + Add cost in the bar when the only line is '
          'unfinished', (tester) async {
        await openWith(tester, paintLine(), withSavedLines: false);

        expect(unfinishedRow(), findsOneWidget);
        expect(find.byKey(AddCostBottomBar.addCostButtonKey), findsOneWidget);
        expect(
          find.byKey(CostSectionsList.addFirstCostButtonKey),
          findsNothing,
        );
      });

      testWidgets('a tap opens the sheet filled in, and Discard removes the '
          'row', (tester) async {
        await openWith(tester, paintLine());

        await tester.tap(unfinishedRow());
        await tester.pumpAndSettle();
        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.text(l10n.addToEstimateButton), findsOneWidget);

        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();
        expect(find.text(l10n.discardLineDialogTitle), findsOneWidget);
        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(unfinishedRow(), findsNothing);
      });

      testWidgets('a quick second tap on the row opens one sheet', (
        tester,
      ) async {
        await openWith(tester, paintLine());

        final tapRow = tester.widget<CostLineCardFrame>(unfinishedRow()).onTap!;
        tapRow();
        tapRow();
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
      });

      testWidgets('a change to a saved line deleted since opens as a new '
          'line', (tester) async {
        await openWith(tester, paintLine(costItemId: 'deleted-line'));

        await tester.tap(unfinishedRow());
        await tester.pumpAndSettle();

        expect(find.text(l10n.newMaterialCostSheetTitle), findsOneWidget);
        expect(find.text(l10n.addToEstimateButton), findsOneWidget);
      });

      testWidgets('Keep editing keeps the row once the sheet is closed later', (
        tester,
      ) async {
        await openWith(tester, paintLine());
        await tester.tap(unfinishedRow());
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(ConfirmationDialog.primaryButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(unfinishedRow(), findsOneWidget);
      });

      testWidgets('Add to estimate adds the line and removes the row', (
        tester,
      ) async {
        Modular.replaceInstance<IdGenerator>(FakeIdGeneratorImpl());
        await openWith(tester, paintLine());
        await tester.tap(unfinishedRow());
        await tester.pumpAndSettle();
        fakeSupabase.addTableData(DatabaseConstants.costItemsTable, [
          CostItemTestDataMapFactory.createMaterialItemData(
            id: FakeIdGeneratorImpl.idAt(1),
            estimateId: testEstimationId,
            itemName: 'Interior paint',
            itemTotalCost: 171.6,
          ),
        ]);

        await tester.tap(find.byKey(AddToEstimateFooter.buttonKey));
        await tester.pumpAndSettle();
        for (final row in database.costItems.rows) {
          database.costItems.finishUpload(row['id']! as String);
        }
        await tester.pump();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(unfinishedRow(), findsNothing);
        expect(
          find.byKey(Key('cost_line_${FakeIdGeneratorImpl.idAt(1)}')),
          findsOneWidget,
        );
      });
    });
  });
}
