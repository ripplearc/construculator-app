import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/presentation/pages/cost_item_form_screen.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_to_estimate_footer.dart';
import 'package:construculator/features/estimation/presentation/widgets/guarded_quick_sheet.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_header.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_surface.dart';
import 'package:construculator/features/estimation/presentation/widgets/your_rates_recents_sheet.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:construculator/libraries/router/routes/estimation_routes.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/cost_estimation_details_page_test_setup.dart';

void main() {
  setUpCostEstimationDetailsPageTests();

  group('CostEstimationDetailsPage', () {
    testWidgets('picking Labor in the category list opens the Labor form', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);

      await tapAddCost(tester, CostItemType.labor);
      await tester.pump();

      final fakeRouter = Modular.get<AppRouter>() as FakeAppRouter;
      expect(
        fakeRouter.navigationHistory,
        contains(RouteCall('$fullAddLabourCostRoute/$testEstimationId', null)),
      );
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets(
      'picking Equipment in the category list opens "Your recents" instead of '
      'navigating to a route',
      (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );

        await pumpAppAtRoute(tester, testEstimationRoute);

        await tapAddCost(tester, CostItemType.equipment);
        await tester.pumpAndSettle();

        expect(find.byType(YourRatesRecentsSheet), findsOneWidget);
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(find.byType(CostItemFormScreen), findsNothing);
      },
    );

    testWidgets(
      '"Your recents" has no sample-rate notice and offers "New equipment '
      'cost"',
      (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );

        await pumpAppAtRoute(tester, testEstimationRoute);

        await tapAddCost(tester, CostItemType.equipment);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('your_rates_disclaimer')), findsNothing);
        expect(find.byKey(const Key('new_cost_row')), findsOneWidget);
      },
    );

    testWidgets(
      'tapping "New equipment cost" on "Your recents" opens the form blank',
      (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );

        await pumpAppAtRoute(tester, testEstimationRoute);

        await tapAddCost(tester, CostItemType.equipment);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.byType(BottomSheet), findsOneWidget);
      },
    );

    testWidgets(
      'creating a typed name on "Your recents" opens the form with that name',
      (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );

        await pumpAppAtRoute(tester, testEstimationRoute);

        await tapAddCost(tester, CostItemType.equipment);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byKey(const Key('your_rates_search_field')),
            matching: find.byType(EditableText),
          ),
          'mini excavator',
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('create_typed_name_row')));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.text('mini excavator'), findsOneWidget);
      },
    );

    testWidgets('swiping "Your recents" down opens no form', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);
      await tapAddCost(tester, CostItemType.equipment);
      await tester.pumpAndSettle();
      await tester.fling(
        find.byKey(const Key('new_cost_row')),
        const Offset(0, 600),
        2000,
      );
      await tester.pumpAndSettle();

      expect(find.byType(YourRatesRecentsSheet), findsNothing);
      expect(find.byType(CostItemFormScreen), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('tapping outside "Your recents" opens no form', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);
      await tapAddCost(tester, CostItemType.equipment);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(find.byType(YourRatesRecentsSheet), findsNothing);
      expect(find.byType(CostItemFormScreen), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets(
      'when the saved rates cannot be read, "New equipment cost" still opens '
      'the blank form',
      (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        fakeSupabase.shouldThrowOnSelectMatch = true;

        await pumpAppAtRoute(tester, testEstimationRoute);
        await tapAddCost(tester, CostItemType.equipment);
        await tester.pumpAndSettle();

        expect(find.byType(YourRatesRecentsSheet), findsOneWidget);
        expect(find.byKey(const Key('new_cost_row')), findsOneWidget);

        await tester.tap(find.byKey(const Key('new_cost_row')));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
      },
    );

    testWidgets('the back arrow on "Your recents" opens no form', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);
      await tapAddCost(tester, CostItemType.equipment);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(SheetHeader.backButtonKey));
      await tester.pumpAndSettle();

      expect(find.byType(YourRatesRecentsSheet), findsNothing);
      expect(find.byType(CostItemFormScreen), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('the back action on "Your recents" opens no form', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);
      await tapAddCost(tester, CostItemType.equipment);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(YourRatesRecentsSheet), findsNothing);
      expect(find.byType(CostItemFormScreen), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
    });

    var seededRecents = 0;

    Future<void> seedRecent({
      required String itemName,
      required double amount,
      required EquipmentPricingMethod method,
    }) async {
      final savedAt = clock.now().subtract(const Duration(days: 10));
      seededRecents++;
      database.seedRows([
        {
          'id': 'recent-$seededRecents',
          'company_id': 'company-1',
          'category': 'equipment',
          'item_name': itemName,
          'rate_amount': amount,
          'rate_currency': 'USD',
          'equipment_method': method.name,
          'saved_at': savedAt.toIso8601String(),
          'last_used_at': savedAt.toIso8601String(),
        },
      ]);
    }

    Future<void> openRecents(WidgetTester tester) async {
      await pumpAppAtRoute(tester, testEstimationRoute);
      await tapAddCost(tester, CostItemType.equipment);
      await tester.pumpAndSettle();
    }

    testWidgets(
      'tapping a recent Day row opens the compact saved-rate screen: name and '
      'price in the sheet header, Duration as the only field',
      (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await seedRecent(
          itemName: 'Scissor lift — 19ft',
          amount: 120,
          method: EquipmentPricingMethod.day,
        );
        await openRecents(tester);
        expect(find.text('Used last week'), findsOneWidget);

        await tester.tap(find.text('Scissor lift — 19ft'));
        await tester.pumpAndSettle();

        expect(find.byType(CostItemFormScreen), findsOneWidget);
        expect(find.text('Scissor lift — 19ft'), findsOneWidget);
        expect(find.text(r'$120.00 / day · your default'), findsOneWidget);
        expect(find.byKey(const Key('equipment_name_field')), findsNothing);
        expect(find.byKey(const Key('day_method_chip')), findsNothing);
        expect(find.byKey(const Key('rate_field')), findsNothing);
        expect(find.byKey(const Key('duration_field')), findsOneWidget);
      },
    );

    testWidgets(
      'tapping a recent Job row opens the compact screen with the amount '
      'filled, and editing the amount keeps it compact',
      (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );
        await seedRecent(
          itemName: 'Dumpster — 30 yd',
          amount: 400,
          method: EquipmentPricingMethod.job,
        );
        await openRecents(tester);

        await tester.tap(find.text('Dumpster — 30 yd'));
        await tester.pumpAndSettle();

        expect(find.text(r'$400.00 job · your default'), findsOneWidget);
        expect(find.text('400'), findsOneWidget);

        await tester.enterText(find.byKey(const Key('amount_field')), '450');
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('equipment_name_field')), findsNothing);
        expect(find.byKey(const Key('job_method_chip')), findsNothing);
        expect(find.byKey(const Key('amount_field')), findsOneWidget);
      },
    );

    testWidgets(
      'equipment sheet shows the New equipment cost title and no cost-file '
      'mode toggle',
      (WidgetTester tester) async {
        setUpAuthenticatedUser(
          credentialId: 'test-credential-id',
          email: 'test@example.com',
        );

        await pumpAppAtRoute(tester, testEstimationRoute);
        await tapAddCost(tester, CostItemType.equipment);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('new_cost_row')));
        await tester.pumpAndSettle();

        expect(find.text('New equipment cost'), findsOneWidget);
        final surface = sheetSurface(tester.element(find.byType(BottomSheet)));
        expect(
          tester
              .widget<GuardedQuickSheet>(find.byType(GuardedQuickSheet))
              .backgroundColor,
          surface,
        );
        expect(find.byKey(const Key('how_to_calculate_label')), findsNothing);
        expect(find.byKey(const Key('from_cost_file_pill')), findsNothing);
      },
    );

    testWidgets('equipment sheet is shorter than 90 percent of the screen', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);
      await tapAddCost(tester, CostItemType.equipment);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('new_cost_row')));
      await tester.pumpAndSettle();

      final sheetHeight = tester
          .getSize(find.byType(CostItemFormScreen))
          .height;
      final screenHeight =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      expect(sheetHeight, lessThan(screenHeight * 0.9));
    });

    testWidgets('equipment sheet keeps the Rate field above the keyboard', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);

      await pumpAppAtRoute(tester, testEstimationRoute);
      await tapAddCost(tester, CostItemType.equipment);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('new_cost_row')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('rate_field')));
      await tester.pumpAndSettle();

      final screenHeight =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      final keyboardTop = screenHeight - 300 / tester.view.devicePixelRatio;
      final rateBottom = tester
          .getRect(find.byKey(const Key('rate_field')))
          .bottom;
      final footerTop = tester
          .getRect(find.byKey(AddToEstimateFooter.panelKey))
          .top;
      expect(tester.takeException(), isNull);
      expect(rateBottom, lessThanOrEqualTo(keyboardTop));
      expect(rateBottom, lessThanOrEqualTo(footerTop));
    });

    testWidgets('tapping the back arrow on the equipment sheet closes it', (
      WidgetTester tester,
    ) async {
      setUpAuthenticatedUser(
        credentialId: 'test-credential-id',
        email: 'test@example.com',
      );

      await pumpAppAtRoute(tester, testEstimationRoute);
      await tapAddCost(tester, CostItemType.equipment);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('new_cost_row')));
      await tester.pumpAndSettle();
      expect(find.byType(CostItemFormScreen), findsOneWidget);

      await tester.tap(find.byKey(SheetHeader.backButtonKey));
      await tester.pumpAndSettle();

      expect(find.byType(CostItemFormScreen), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
    });
  });
}
