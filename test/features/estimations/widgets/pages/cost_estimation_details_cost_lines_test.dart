import 'dart:async';

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_cost_bottom_bar.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_cost_category_sheet.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_sections_list.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:construculator/libraries/router/routes/preview_routes.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/cost_estimation_details_page_test_setup.dart';
import '../../helpers/cost_item_test_data_map_factory.dart';

void main() {
  setUpCostEstimationDetailsPageTests();

  group('CostEstimationDetailsPage', () {
    group('cost lines', () {
      void seedLines(List<Map<String, dynamic>> rows) {
        fakeSupabase.addTableData(DatabaseConstants.costItemsTable, rows);
      }

      testWidgets(
        'Preview opens the Preview page of the estimate once it has a '
        'line',
        (WidgetTester tester) async {
          setUpAuthenticatedUser(
            credentialId: 'test-credential-id',
            email: 'test@example.com',
          );
          seedLines([
            CostItemTestDataMapFactory.createMaterialItemData(
              id: 'm1',
              estimateId: testEstimationId,
              itemName: 'Drywall sheets',
              itemTotalCost: 100,
            ),
          ]);

          await pumpAppAtRoute(tester, testEstimationRoute);
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(AddCostBottomBar.previewButtonKey));
          await tester.pump();

          final fakeRouter = Modular.get<AppRouter>() as FakeAppRouter;
          expect(
            fakeRouter.navigationHistory,
            contains(RouteCall('$fullPreviewRoute/$testEstimationId', null)),
          );
        },
      );

      testWidgets('shows each line in its section with the section subtotal', (
        WidgetTester tester,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        seedLines([
          CostItemTestDataMapFactory.createMaterialItemData(
            id: 'm1',
            estimateId: testEstimationId,
            itemName: 'Drywall sheets',
            itemTotalCost: 100,
          ),
          CostItemTestDataMapFactory.createEquipmentItemData(
            id: 'q1',
            estimateId: testEstimationId,
            itemName: 'Scissor lift',
            itemTotalCost: 300,
          ),
        ]);

        await pumpAppAtRoute(tester, testEstimationRoute);

        expect(find.text('Drywall sheets'), findsOneWidget);
        expect(find.text('Scissor lift'), findsOneWidget);
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('cost_section_subtotal_material')),
              )
              .data,
          r'$100.00',
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('cost_section_subtotal_labor')),
              )
              .data,
          r'$0.00',
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('cost_section_subtotal_equipment')),
              )
              .data,
          r'$300.00',
        );
        expect(
          find.byKey(CostSectionsList.examplesKey(CostItemType.labor)),
          findsNothing,
        );
        expect(find.byKey(AddCostBottomBar.addCostButtonKey), findsOneWidget);
      });

      testWidgets(
        'shows examples, a first-cost button and a greyed-out Preview '
        'for an empty estimate',
        (WidgetTester tester) async {
          setUpAuthenticatedUser(
            credentialId: 'test-credential-id',
            email: 'test@example.com',
          );

          await pumpAppAtRoute(tester, testEstimationRoute);

          expect(find.text(l10n.costSectionExamplesEquipment), findsOneWidget);
          expect(
            find.byKey(CostSectionsList.addFirstCostButtonKey),
            findsOneWidget,
          );
          expect(find.byKey(AddCostBottomBar.previewButtonKey), findsOneWidget);
          expect(
            tester
                .widget<CoreButton>(
                  find.byKey(AddCostBottomBar.previewButtonKey),
                )
                .onPressed,
            isNull,
          );
        },
      );

      testWidgets('the first-cost button opens the same category list as '
          '+ Add cost', (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await pumpAppAtRoute(tester, testEstimationRoute);

        await tester.tap(find.byKey(CostSectionsList.addFirstCostButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(AddCostCategorySheet), findsOneWidget);
      });

      testWidgets('shows the estimate total in the bar', (
        WidgetTester tester,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        seedEstimate();

        await pumpAppAtRoute(tester, testEstimationRoute);

        expect(
          tester.widget<Text>(find.byKey(AddCostBottomBar.totalKey)).data,
          r'$2,993.62',
        );
      });

      testWidgets('shows the total with the cost and markup line after a '
          'markup', (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        seedEstimate();
        markupProvider.markupCentsFor = (_, _) => 44900;

        await pumpAppAtRoute(tester, testEstimationRoute);

        expect(
          tester.widget<Text>(find.byKey(AddCostBottomBar.totalKey)).data,
          r'$3,442.62',
        );
        expect(
          tester
              .widget<Text>(find.byKey(AddCostBottomBar.costAndMarkupNoteKey))
              .data,
          l10n.estimateCostAndMarkupNote(r'$2,993.62', r'$449.00'),
        );
      });

      testWidgets('shows the total with no small line when there is no '
          'markup', (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        seedEstimate();

        await pumpAppAtRoute(tester, testEstimationRoute);

        expect(find.byKey(AddCostBottomBar.costAndMarkupNoteKey), findsNothing);
      });

      testWidgets('shows a dash, not zero dollars, while the estimate has not '
          'loaded', (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await pumpAppAtRoute(
          tester,
          testEstimationRoute,
          beforePump: () {
            fakeSupabase.shouldDelayOperations = true;
            fakeSupabase.completer = Completer();
          },
          settle: false,
        );

        expect(
          tester.widget<Text>(find.byKey(AddCostBottomBar.totalKey)).data,
          '-',
        );
        fakeSupabase.completer!.complete();
        fakeSupabase.shouldDelayOperations = false;
        await tester.pumpAndSettle();
      });

      testWidgets('reloads the list after the Labor form is closed', (
        WidgetTester tester,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await pumpAppAtRoute(tester, testEstimationRoute);
        seedLines([
          CostItemTestDataMapFactory.createLaborItemData(
            id: 'l1',
            estimateId: testEstimationId,
            itemName: 'Framing crew',
          ),
        ]);

        await tapAddCost(tester, CostItemType.labor);
        await tester.pumpAndSettle();

        expect(find.text('Framing crew'), findsOneWidget);
      });

      testWidgets('a failed load explains that nothing was changed and shows '
          'a dash for the total in the bar', (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        seedEstimate();
        await pumpAppAtRoute(
          tester,
          testEstimationRoute,
          beforePump: () {
            fakeSupabase.shouldThrowOnSelectMatch = true;
            fakeSupabase.selectMatchExceptionType =
                SupabaseExceptionType.socket;
          },
        );

        expect(
          tester
              .widget<Text>(find.byKey(const Key('cost_items_load_failed')))
              .data,
          l10n.costItemsLoadFailed,
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('cost_items_load_failed_hint')),
              )
              .data,
          l10n.costItemsLoadFailedHint,
        );
        expect(
          tester.widget<Text>(find.byKey(AddCostBottomBar.totalKey)).data,
          '-',
        );
      });

      testWidgets('a second failed load in a row says it still could not '
          'load, and a worked retry clears the message', (
        WidgetTester tester,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await pumpAppAtRoute(
          tester,
          testEstimationRoute,
          beforePump: () {
            fakeSupabase.shouldThrowOnSelectMatch = true;
            fakeSupabase.selectMatchExceptionType =
                SupabaseExceptionType.socket;
          },
        );

        await tester.tap(find.byKey(const Key('cost_items_retry_button')));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<Text>(find.byKey(const Key('cost_items_load_failed')))
              .data,
          l10n.costItemsLoadFailedAgain,
        );

        fakeSupabase.shouldThrowOnSelectMatch = false;
        await tester.tap(find.byKey(const Key('cost_items_retry_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('cost_items_load_failed')), findsNothing);
      });

      testWidgets('shows a dash instead of an old total when the total fails '
          'to reload', (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        seedEstimate();
        await pumpAppAtRoute(tester, testEstimationRoute);
        expect(
          tester.widget<Text>(find.byKey(AddCostBottomBar.totalKey)).data,
          r'$2,993.62',
        );

        fakeSupabase.shouldThrowOnSelect = true;
        fakeSupabase.shouldThrowOnSelectMatch = true;
        fakeSupabase.shouldThrowOnSelectMultiple = true;
        fakeSupabase.selectMatchExceptionType = SupabaseExceptionType.socket;
        await tapAddCost(tester, CostItemType.labor);
        await tester.pumpAndSettle();

        expect(
          tester.widget<Text>(find.byKey(AddCostBottomBar.totalKey)).data,
          '-',
        );
      });

      testWidgets('a failed load shows a retry, not an empty estimate', (
        WidgetTester tester,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await pumpAppAtRoute(
          tester,
          testEstimationRoute,
          beforePump: () {
            fakeSupabase.shouldThrowOnSelectMatch = true;
            fakeSupabase.selectMatchExceptionType =
                SupabaseExceptionType.socket;
          },
        );

        expect(find.byKey(const Key('cost_items_load_failed')), findsOneWidget);
        expect(find.byType(CostSectionsList), findsNothing);
        expect(
          find.byKey(CostSectionsList.addFirstCostButtonKey),
          findsNothing,
        );

        fakeSupabase.shouldThrowOnSelectMatch = false;
        seedLines([
          CostItemTestDataMapFactory.createMaterialItemData(
            id: 'm1',
            estimateId: testEstimationId,
            itemName: 'Drywall sheets',
          ),
        ]);
        await tester.tap(find.byKey(const Key('cost_items_retry_button')));
        await tester.pumpAndSettle();

        expect(find.text('Drywall sheets'), findsOneWidget);
      });
    });
  });
}
