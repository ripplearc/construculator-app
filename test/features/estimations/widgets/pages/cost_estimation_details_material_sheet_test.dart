import 'dart:async';

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/presentation/pages/cost_item_form_screen.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_cost_bottom_bar.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_to_estimate_footer.dart';
import 'package:construculator/features/estimation/presentation/widgets/confirmation_dialog.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_sections_list.dart';
import 'package:construculator/features/estimation/presentation/widgets/guarded_quick_sheet.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_header.dart';
import 'package:construculator/features/estimation/presentation/widgets/your_rates_recents_sheet.dart';
import 'package:construculator/libraries/identifiers/interfaces/id_generator.dart';
import 'package:construculator/libraries/identifiers/testing/fake_id_generator_impl.dart';
import 'package:construculator/libraries/network_status/interfaces/network_status.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../utils/toast_test_utils.dart';
import '../../helpers/cost_estimation_details_page_test_setup.dart';
import '../../helpers/cost_item_test_data_map_factory.dart';

void main() {
  setUpCostEstimationDetailsPageTests();

  group('CostEstimationDetailsPage', () {
    group('New material cost sheet', () {
      Future<void> openMaterialSheet(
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
        await tapAddCost(tester, CostItemType.material, settle: settle);
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await pumpFrames(tester, settle: settle);
      }

      Future<void> fillValidMaterialForm(
        WidgetTester tester, {
        bool settle = true,
      }) async {
        await tester.enterText(
          find.byKey(const Key('material_name_field')),
          'Interior paint',
        );
        await tester.enterText(
          find.byKey(const Key('material_quantity_field')),
          '3',
        );
        await pumpFrames(tester, settle: settle);
        // On this 600 dp screen the number pad leaves one row of the form in
        // view, so the unit button is scrolled to first.
        await tester.ensureVisible(find.byKey(const Key('material_unit_pill')));
        await tester.tap(find.byKey(const Key('material_unit_pill')));
        await pumpFrames(tester, settle: settle);
        await tester.ensureVisible(
          find.byKey(const Key('unit_option_gallons')),
        );
        await tester.tap(find.byKey(const Key('unit_option_gallons')));
        await pumpFrames(tester, settle: settle);
        await tester.enterText(
          find.byKey(const Key('material_rate_field')),
          '52',
        );
        await pumpFrames(tester, settle: settle);
        // A tap on the title closes the number pad, which hides Add.
        await tester.tap(find.text('New material cost'));
        await pumpFrames(tester, settle: settle);
      }

      void serverReceivesEveryLine() {
        for (final row in database.costItems.rows) {
          database.costItems.finishUpload(row['id']! as String);
        }
      }

      Future<void> addLine(WidgetTester tester) async {
        await tester.tap(addButton());
        await tester.pumpAndSettle();
        serverReceivesEveryLine();
        await tester.pumpAndSettle();
      }

      testWidgets('tapping Add material cost opens the sheet over the page', (
        tester,
      ) async {
        await openMaterialSheet(tester);

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.text('New material cost'), findsOneWidget);
        expect(find.text('Enter a material name to continue'), findsOneWidget);
      });

      testWidgets('shows a dash for the estimate total when the estimate '
          'could not be loaded', (tester) async {
        await openMaterialSheet(tester, seedsEstimate: false);

        await fillValidMaterialForm(tester);

        expect(find.text(r'$171.60'), findsOneWidget);
        expect(find.text(r' total  — →'), findsOneWidget);
        expect(zeroDollarsInAddToEstimatePanel(), findsNothing);
      });

      testWidgets('shows a dash for the estimate total while the estimate is '
          'still loading, then the total once it arrives', (tester) async {
        final estimateLoad = Completer<void>();
        await openMaterialSheet(tester, heldEstimateLoad: estimateLoad);

        await fillValidMaterialForm(tester, settle: false);

        expect(find.text(r' total  — →'), findsOneWidget);
        expect(zeroDollarsInAddToEstimatePanel(), findsNothing);

        estimateLoad.complete();
        await tester.pumpAndSettle();

        expect(find.text(r' total  $2,993.62 →'), findsOneWidget);
        expect(find.text(r'$3,165.22'), findsOneWidget);
      });

      String fieldText(WidgetTester tester, String key) => tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(Key(key)),
              matching: find.byType(TextField),
            ),
          )
          .controller!
          .text;

      Future<void> openMaterialRecents(WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        seedEstimate();
        await pumpAppAtRoute(tester, testEstimationRoute);
        await tapAddCost(tester, CostItemType.material);
        await tester.pumpAndSettle();
      }

      testWidgets('Add material cost opens the material recents first', (
        tester,
      ) async {
        await openMaterialRecents(tester);

        expect(find.byType(YourRatesRecentsSheet), findsOneWidget);
        expect(find.text(l10n.yourRatesMaterialRecentsTitle), findsOneWidget);
        expect(find.byType(CostItemFormScreen), findsNothing);
      });

      testWidgets('a picked recent material asks only for the quantity, and '
          'the number pad\'s Add to estimate saves the line at its saved '
          'price', (tester) async {
        database.seedRows([
          {
            'id': 'drywall-rate',
            'company_id': 'company-1',
            'category': 'material',
            'item_name': '5/8" Type-X drywall',
            'rate_amount': 14.75,
            'rate_currency': 'USD',
            'unit': 'sheets',
            'saved_at': clock.now().toIso8601String(),
          },
        ]);
        await openMaterialRecents(tester);

        await tester.tap(find.byKey(const Key('your_rate_row_drywall-rate')));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.text(r'$14.75 / sheet · your default'), findsOneWidget);
        expect(find.text('How many sheets?'), findsOneWidget);
        expect(find.byKey(const Key('material_name_field')), findsNothing);
        expect(find.byKey(const Key('material_rate_field')), findsNothing);

        await tester.tap(find.byKey(const Key('material_quantity_field')));
        await tester.pumpAndSettle();
        expect(find.byKey(AddToEstimateFooter.buttonKey), findsNothing);
        await tester.tap(find.byKey(const Key('calc_key_two')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('calc_key_five')));
        await tester.pump();
        await tester.tap(find.byKey(CoreNumberKeypad.confirmButtonKey));
        await tester.pumpAndSettle();
        serverReceivesEveryLine();
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        final saved = database.costItems.rows.single;
        expect(saved['estimate_id'], testEstimationId);
        expect(saved['item_name'], '5/8" Type-X drywall');
        expect(saved['item_total_cost'], 368.75);
      });

      testWidgets('a typed name opens the form with that name', (tester) async {
        await openMaterialRecents(tester);

        await tester.enterText(
          find.descendant(
            of: find.byKey(const Key('your_rates_search_field')),
            matching: find.byType(EditableText),
          ),
          'primer',
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('create_typed_name_row')));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(fieldText(tester, 'material_name_field'), 'primer');
        expect(fieldText(tester, 'material_rate_field'), isEmpty);
      });

      Future<void> createTypedMaterial(WidgetTester tester, String name) async {
        database.seedRows([
          {
            'id': 'interior-paint',
            'company_id': 'company-1',
            'category': 'material',
            'item_name': 'Interior paint',
            'rate_amount': 52,
            'rate_currency': 'USD',
            'unit': 'gallons',
            'saved_at': clock.now().toIso8601String(),
          },
        ]);
        await openMaterialRecents(tester);
        await tester.enterText(
          find.descendant(
            of: find.byKey(const Key('your_rates_search_field')),
            matching: find.byType(EditableText),
          ),
          name,
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('create_typed_name_row')));
        await tester.pumpAndSettle();
      }

      testWidgets('Create on a saved material name typed in other capitals '
          'and with extra spaces asks only for the quantity, at the saved '
          'price, with no Sample rate tag', (tester) async {
        await createTypedMaterial(tester, 'interior  PAINT');

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.text('Interior paint'), findsOneWidget);
        expect(find.text(r'$52.00 / gal · your default'), findsOneWidget);
        expect(find.text('How many gal?'), findsOneWidget);
        expect(find.byKey(const Key('material_name_field')), findsNothing);
        expect(find.byKey(const Key('material_rate_field')), findsNothing);
        expect(find.byKey(const Key('rate_status_badge')), findsNothing);
        expect(find.text(l10n.materialSampleRateBadge), findsNothing);
      });

      testWidgets('Create on a misspelt material name opens a blank form with '
          'that name, and its look-up lists the saved price under YOUR '
          'RATES', (tester) async {
        await createTypedMaterial(tester, 'interor paint');

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(fieldText(tester, 'material_name_field'), 'interor paint');
        expect(fieldText(tester, 'material_rate_field'), isEmpty);

        await tester.ensureVisible(find.byKey(const Key('lookup_rate_button')));
        await tester.tap(find.byKey(const Key('lookup_rate_button')));
        await tester.pumpAndSettle();

        final heading = find.text('YOUR RATES');
        final savedRow = find.byKey(const Key('your_rate_row_interior-paint'));
        expect(heading, findsOneWidget);
        expect(savedRow, findsOneWidget);
        expect(
          tester.getTopLeft(heading).dy,
          lessThan(tester.getTopLeft(savedRow).dy),
        );
      });

      testWidgets('opens the sheet even when the estimate cannot be loaded', (
        tester,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await pumpAppAtRoute(tester, testEstimationRoute);

        await tapAddCost(tester, CostItemType.material);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
      });

      testWidgets('shows the estimate total before and after the line', (
        tester,
      ) async {
        await openMaterialSheet(tester);

        await fillValidMaterialForm(tester);

        expect(find.text(r'$171.60'), findsOneWidget);
        expect(find.text(r' total  $2,993.62 →'), findsOneWidget);
        expect(find.text(r'$3,165.22'), findsOneWidget);
      });

      testWidgets('adding saves the line, closes the sheet and shows the '
          'toast', (tester) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);

        await addLine(tester);

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text('Added to Bedroom 2'), findsOneWidget);
        final saved = database.costItems.rows.single;
        expect(saved['estimate_id'], testEstimationId);
        expect(saved['item_name'], 'Interior paint');
        expect(saved['item_total_cost'], 171.6);
      });

      testWidgets('dismissing the sheet while saving still confirms the add', (
        tester,
      ) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        database.costItems.writeGate = Completer();

        await tester.tap(addButton());
        await tester.pump();
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text('Added to Bedroom 2'), findsNothing);

        database.costItems.writeGate!.complete();
        await tester.pumpAndSettle();
        serverReceivesEveryLine();
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.text('Added to Bedroom 2'), findsOneWidget);
      });

      testWidgets('a save that fails after the sheet was dismissed shows a red '
          'alert that stays until it is closed', (tester) async {
        CoreToast.enableTimers();
        addTearDown(CoreToast.disableTimers);
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        database.costItems.writeGate = Completer();
        database.costItems.executeError = StateError('disk full');

        await tester.tap(addButton());
        await tester.pump();
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        database.costItems.writeGate!.complete();
        await tester.pumpAndSettle();
        serverReceivesEveryLine();
        await tester.pump();
        await tester.pumpAndSettle();

        expect(find.text(l10n.addToEstimateFailedError), findsOneWidget);
        expect(find.text('Added to Bedroom 2'), findsNothing);
        await tester.pump(kToastDismissDuration);
        expect(find.text(l10n.addToEstimateFailedError), findsOneWidget);

        await tester.tap(find.byKey(const Key('toast_close_button')));
        await tester.pumpAndSettle();

        expect(find.text(l10n.addToEstimateFailedError), findsNothing);
      });

      testWidgets('a swipe down on the form with a name typed asks to discard '
          'the line', (tester) async {
        await openMaterialSheet(tester);
        await tester.enterText(
          find.byKey(const Key('material_name_field')),
          'Interior paint',
        );

        await tester.fling(
          find.byKey(const Key('material_name_field')),
          const Offset(0, 300),
          1500,
        );
        await tester.pumpAndSettle();

        expect(find.text(l10n.discardLineDialogTitle), findsOneWidget);
        expect(find.byType(CostItemFormScreen), findsOneWidget);
      });

      testWidgets('a swipe down on the handle with a name typed asks to '
          'discard the line', (tester) async {
        await openMaterialSheet(tester);
        await tester.enterText(
          find.byKey(const Key('material_name_field')),
          'Interior paint',
        );

        await tester.fling(
          find.byKey(GuardedQuickSheet.handleKey),
          const Offset(0, 300),
          1500,
        );
        await tester.pumpAndSettle();

        expect(find.text(l10n.discardLineDialogTitle), findsOneWidget);
        expect(find.byType(CostItemFormScreen), findsOneWidget);
      });

      testWidgets('a swipe down on the handle closes the sheet when nothing '
          'was typed', (tester) async {
        await openMaterialSheet(tester);

        await tester.fling(
          find.byKey(GuardedQuickSheet.handleKey),
          const Offset(0, 300),
          1500,
        );
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
      });

      testWidgets('closing the sheet without adding shows no toast', (
        tester,
      ) async {
        await openMaterialSheet(tester);
        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.textContaining('Added to'), findsNothing);
        expect(database.costItems.executeCalls, isEmpty);
      });

      testWidgets('keeps the sheet open with its values and shows an error '
          'when the save fails, then adds on a second try', (tester) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        database.costItems.executeError = StateError('disk full');

        await addLine(tester);

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.text('Interior paint'), findsOneWidget);
        expect(find.text(l10n.addToEstimateFailedError), findsOneWidget);
        expect(find.text('Added to Bedroom 2'), findsNothing);

        database.costItems.executeError = null;
        await addLine(tester);

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text('Added to Bedroom 2'), findsOneWidget);
      });

      void serverWillHaveTheAddedLine() {
        Modular.replaceInstance<IdGenerator>(FakeIdGeneratorImpl());
      }

      void serverHasTheAddedLine() {
        fakeSupabase.addTableData(DatabaseConstants.costItemsTable, [
          CostItemTestDataMapFactory.createMaterialItemData(
            id: FakeIdGeneratorImpl.idAt(1),
            estimateId: testEstimationId,
            itemName: 'Interior paint',
            itemTotalCost: 156,
          ),
        ]);
      }

      testWidgets('marks the line just added', (tester) async {
        await openMaterialSheet(tester);
        expect(highlightedLine(tester), isNull);
        await fillValidMaterialForm(tester);

        await addLine(tester);

        expect(highlightedLine(tester), isNotNull);
      });

      testWidgets('says Added to the estimate when the server has the line '
          'within 2 seconds', (tester) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);

        await tester.tap(addButton());
        await tester.pumpAndSettle();
        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text('Added to Bedroom 2'), findsNothing);
        database.costItems.finishUpload(
          database.costItems.rows.single['id']! as String,
        );
        await tester.pumpAndSettle();

        expect(find.text('Added to Bedroom 2'), findsOneWidget);
        expect(find.text(l10n.addedOnThisPhoneToast), findsNothing);
      });

      testWidgets('shows no toast when the screen is left while waiting for '
          'the server', (tester) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        await tester.tap(addButton());
        await tester.pumpAndSettle();

        await tester.pumpWidget(const SizedBox());
        serverReceivesEveryLine();
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text(l10n.addedOnThisPhoneToast), findsNothing);
      });

      testWidgets('says Added on this phone at once with no signal', (
        tester,
      ) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        network.setStatus(NetworkStatus.offline);

        await tester.tap(addButton());
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text(l10n.addedOnThisPhoneToast), findsOneWidget);
        expect(find.text('Added to Bedroom 2'), findsNothing);
      });

      testWidgets('marks a line added on this phone Not synced, with the sync '
          'line at the top of the list, until the server has it', (
        tester,
      ) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);

        await tester.tap(addButton());
        await tester.pumpAndSettle();

        final line = database.costItems.rows.single['id']! as String;
        expect(find.byKey(Key('cost_line_not_synced_$line')), findsOneWidget);
        final syncLine = find.byKey(CostSectionsList.syncNoteKey);
        expect(
          tester.widget<Text>(syncLine).data,
          '1 line not synced yet. You can send once it syncs.',
        );
        expect(
          find.descendant(
            of: find.byType(CostSectionsList),
            matching: syncLine,
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(AddCostBottomBar),
            matching: syncLine,
          ),
          findsNothing,
        );
        expect(
          tester.getBottomLeft(syncLine).dy,
          lessThan(
            tester
                .getTopLeft(
                  find.byKey(const Key('cost_section_header_material')),
                )
                .dy,
          ),
        );

        database.costItems.finishUpload(line);
        await tester.pumpAndSettle();

        expect(find.byKey(Key('cost_line_not_synced_$line')), findsNothing);
        expect(syncLine, findsNothing);
        expect(find.byKey(Key('cost_line_$line')), findsOneWidget);
      });

      testWidgets('shows the new line in the Materials section and moves its '
          'subtotal', (tester) async {
        serverWillHaveTheAddedLine();
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        final subtotalBefore = tester
            .widget<Text>(
              find.byKey(const Key('cost_section_subtotal_material')),
            )
            .data;
        serverHasTheAddedLine();

        await addLine(tester);

        final line = highlightedLine(tester)!;
        expect(find.byKey(Key('cost_line_$line')), findsOneWidget);
        expect(find.text('Interior paint'), findsOneWidget);
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('cost_section_subtotal_material')),
              )
              .data,
          isNot(subtotalBefore),
        );
        expect(
          find.byKey(CostSectionsList.examplesKey(CostItemType.material)),
          findsNothing,
        );
      });

      testWidgets('tapping the new line clears its highlight', (tester) async {
        serverWillHaveTheAddedLine();
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        serverHasTheAddedLine();
        await addLine(tester);
        final line = highlightedLine(tester)!;

        await tester.tap(find.byKey(Key('cost_line_$line')));
        await tester.pumpAndSettle();

        expect(highlightedLine(tester), isNull);
      });

      testWidgets('moves the mark to the next line added, even for the same '
          'material', (tester) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        await addLine(tester);
        final first = highlightedLine(tester);

        await tapAddCost(tester, CostItemType.material);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await tester.pumpAndSettle();
        await fillValidMaterialForm(tester);
        await addLine(tester);

        expect(highlightedLine(tester), isNotNull);
        expect(highlightedLine(tester), isNot(first));
        expect(database.costItems.rows, hasLength(2));
      });

      testWidgets('marks nothing when the save fails or the sheet is just '
          'closed', (tester) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        database.costItems.executeError = StateError('disk full');
        await addLine(tester);
        expect(highlightedLine(tester), isNull);

        database.costItems.executeError = null;
        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pumpAndSettle();

        expect(highlightedLine(tester), isNull);
      });

      testWidgets('is not brought back when the screen is opened again', (
        tester,
      ) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        await addLine(tester);
        expect(highlightedLine(tester), isNotNull);

        await tester.pumpWidget(const SizedBox());
        await pumpAppAtRoute(tester, testEstimationRoute);

        expect(highlightedLine(tester), isNull);
      });

      testWidgets('discarding after a failed save leaves no error behind'
          ' on the page', (tester) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        database.costItems.executeError = StateError('disk full');
        await addLine(tester);
        expect(
          find.descendant(
            of: find.byKey(AddToEstimateFooter.errorKey),
            matching: find.text(l10n.addToEstimateFailedError),
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(SheetHeader.backButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsNothing);
        expect(find.text(l10n.addToEstimateFailedError), findsNothing);
      });

      testWidgets('a second tap on Add while saving does not save twice', (
        tester,
      ) async {
        await openMaterialSheet(tester);
        await fillValidMaterialForm(tester);
        database.costItems.writeGate = Completer();

        await tester.tap(addButton());
        await tester.pump();
        await tester.tap(addButton(), warnIfMissed: false);
        await tester.pump();
        database.costItems.writeGate!.complete();
        await tester.pumpAndSettle();
        serverReceivesEveryLine();
        await tester.pump();
        await tester.pumpAndSettle();

        expect(database.costItems.executeCalls, hasLength(1));
      });
    });
  });
}
