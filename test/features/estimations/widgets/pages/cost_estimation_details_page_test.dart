import 'dart:async';

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/presentation/pages/cost_item_form_screen.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_cost_bottom_bar.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_sections_list.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_surface.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/cost_estimation_details_page_test_setup.dart';

void main() {
  setUpCostEstimationDetailsPageTests();

  group('CostEstimationDetailsPage', () {
    testWidgets('renders page successfully', (WidgetTester tester) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);

      expect(find.byType(CostSectionsList), findsOneWidget);
    });

    testWidgets('app bar is a CoreAppBar on the Figma Action Bar geometry', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);

      expect(find.byType(CoreAppBar), findsOneWidget);
      expect(
        tester.getSize(find.byType(CoreAppBar)).height,
        CoreSpacing.space12 + CoreSpacing.space2 * 2,
      );
    });

    testWidgets('app bar has the same fill as the page', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);

      final appBar = tester.widget<AppBar>(
        find.descendant(
          of: find.byType(CoreAppBar),
          matching: find.byType(AppBar),
        ),
      );
      expect(
        appBar.backgroundColor,
        sheetSurface(tester.element(find.byType(CoreAppBar))),
      );
    });

    testWidgets('displays back navigation button', (WidgetTester tester) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);

      expect(find.byKey(const Key('back_button')), findsOneWidget);
    });

    testWidgets('displays edit icon in app bar', (WidgetTester tester) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);

      expect(
        find.byKey(const Key('edit_estimation_name_icon')),
        findsOneWidget,
      );
    });

    testWidgets('displays more menu icon', (WidgetTester tester) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);

      expect(find.byKey(const Key('more_options_icon')), findsOneWidget);
    });

    testWidgets(
      'leaves + Add cost out of the bar while the estimate is empty',
      (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );

        await pumpAppAtRoute(tester, testEstimationRoute);

        expect(find.byKey(AddCostBottomBar.addCostButtonKey), findsNothing);
        expect(
          find.byKey(CostSectionsList.addFirstCostButtonKey),
          findsOneWidget,
        );
      },
    );

    testWidgets('shows no per-tab add buttons any more', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);

      expect(find.byKey(const Key('add_material_cost_button')), findsNothing);
      expect(find.byKey(const Key('add_equipment_cost_button')), findsNothing);
      expect(find.byKey(const Key('add_labour_cost_button')), findsNothing);
    });

    testWidgets('displays preview button in bottom bar', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);

      expect(find.byKey(const Key('preview_button')), findsOneWidget);
      expect(find.text(l10n.previewButton), findsOneWidget);
      expect(
        tester
            .widget<CoreButton>(find.byKey(AddCostBottomBar.previewButtonKey))
            .onPressed,
        isNull,
      );
    });

    group('estimate summary load', () {
      Future<void> openNewEquipmentSheet(
        WidgetTester tester, {
        bool settle = true,
      }) async {
        await tapAddCost(tester, CostItemType.equipment, settle: settle);
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await pumpFrames(tester, settle: settle);
      }

      testWidgets('opens the sheet when the estimate load failed', (
        tester,
      ) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await pumpAppAtRoute(
          tester,
          testEstimationRoute,
          beforePump: () {
            fakeSupabase.shouldThrowOnSelect = true;
            fakeSupabase.selectExceptionType = SupabaseExceptionType.socket;
          },
        );
        fakeSupabase.shouldThrowOnSelect = false;

        await openNewEquipmentSheet(tester);

        expect(find.byType(CostItemFormScreen), findsOneWidget);
      });

      testWidgets('opens the sheet while the estimate load never answers', (
        tester,
      ) async {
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
        fakeSupabase.shouldDelayOperations = false;

        await openNewEquipmentSheet(tester, settle: false);

        expect(find.byType(CostItemFormScreen), findsOneWidget);

        fakeSupabase.completer!.complete();
        await tester.pumpAndSettle();
      });
    });
  });
}
