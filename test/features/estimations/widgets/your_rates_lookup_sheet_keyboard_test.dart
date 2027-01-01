import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/your_rates_bloc/your_rates_bloc.dart';
import 'package:construculator/features/estimation/presentation/widgets/your_rates_lookup_sheet.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/check/testing/fake_active_user_provider.dart';
import 'package:construculator/libraries/company/domain/current_company_resolver.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/fake_your_rates_database.dart';
import '../../../utils/start_test_session.dart';

void main() {
  late FakeSupabaseWrapper fakeSupabase;
  late FakeYourRatesDatabase database;
  final clock = FakeClockImpl(DateTime(2026, 1, 15));

  setUpAll(() {
    database = FakeYourRatesDatabase();
    fakeSupabase = FakeSupabaseWrapper(clock: clock);
    final bootstrap = FakeAppBootstrapFactory.create(
      supabaseWrapper: fakeSupabase,
    );
    Modular.init(EstimationModule(bootstrap));
    Modular.replaceInstance<ActiveUserProvider>(
      FakeActiveUserProvider(
        userIdOf: () => Modular.get<SupabaseWrapper>().currentUser?.id,
      ),
    );
    startTestSession();
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(database);
  });

  tearDownAll(() {
    Modular.dispose();
  });

  setUp(() {
    database.reset();
    Modular.get<CurrentCompanyResolver>().clearCache();
    fakeSupabase.setRpcResponse(
      DatabaseConstants.getMyCompanyIdRpcFunction,
      'company-1',
    );
    database.seedRows([
      for (var i = 0; i < 4; i++)
        {
          'id': 'rate-$i',
          'company_id': 'company-1',
          'category': 'equipment',
          'item_name': 'Excavator $i',
          'rate_amount': 100 + i,
          'rate_currency': 'USD',
          'equipment_method': 'day',
          'saved_at': DateTime(2026, 1, 15 - i).toIso8601String(),
        },
    ]);
  });

  tearDown(() {
    fakeSupabase.reset();
    database.reset();
  });

  const screen = Size(320, 568);
  final searchBox = find.byKey(CoreSearchBox.textFieldKey);
  final useButton = find.byKey(const Key('your_rates_use_button'));

  Future<void> openSheetOnShortPhone(
    WidgetTester tester, {
    required double textScale,
  }) async {
    tester.view
      ..physicalSize = screen
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              key: const Key('open_sheet'),
              onPressed: () => YourRatesLookupSheet.show(
                context: context,
                initialQuery: '',
                method: EquipmentPricingMethod.day,
                onSwitchMethod: (_) {},
                clock: clock,
                blocFactory: () => Modular.get<YourRatesBloc>(),
              ),
              child: const SizedBox(),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open_sheet')));
    await tester.pumpAndSettle();
  }

  Future<void> unpickTheRow(WidgetTester tester) async {
    final row = find.byKey(const Key('your_rate_row_rate-0'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(useButton, findsNothing);
    await tester.ensureVisible(searchBox);
    await tester.pumpAndSettle();
  }

  Future<void> openKeyboard(WidgetTester tester, double height) async {
    tester.view
      ..padding = FakeViewPadding.zero
      ..viewInsets = FakeViewPadding(bottom: height);
    await tester.pumpAndSettle();
  }

  Future<void> tapSearchBoxAndOpenKeyboard(
    WidgetTester tester,
    double keyboard,
  ) async {
    await tester.tap(searchBox);
    await tester.pump();
    await openKeyboard(tester, keyboard);
  }

  for (final (textScale, isRowPicked, keyboard) in const [
    (1.0, true, 300.0),
    (1.0, true, 320.0),
    (1.0, true, 340.0),
    (1.0, false, 360.0),
    (2.0, true, 300.0),
    (2.0, false, 300.0),
    (2.0, false, 320.0),
  ]) {
    testWidgets('the search box the user types in stays in view and can be '
        'tapped above a $keyboard dp keyboard, at text size $textScale with '
        '${isRowPicked ? 'a' : 'no'} row picked', (tester) async {
      await openSheetOnShortPhone(tester, textScale: textScale);
      if (!isRowPicked) await unpickTheRow(tester);

      await tapSearchBoxAndOpenKeyboard(tester, keyboard);

      expect(searchBox.hitTestable(), findsOneWidget);
      expect(
        tester.getRect(searchBox).bottom,
        lessThanOrEqualTo(screen.height - keyboard),
      );
      expect(tester.takeException(), isNull);
    });
  }

  Future<void> scrollByHand(WidgetTester tester, double distance) async {
    await tester.dragFrom(
      Offset(4, tester.getCenter(searchBox).dy),
      Offset(0, -distance),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the rows the user scrolls by hand while the keyboard is open '
      'stay where the user left them', (tester) async {
    await openSheetOnShortPhone(tester, textScale: 1);
    await tapSearchBoxAndOpenKeyboard(tester, 300);
    final top = tester.getRect(searchBox).top;

    await scrollByHand(tester, 60);
    final scrolled = tester.getRect(searchBox).top;
    expect(scrolled, lessThan(top));

    await tester.pump();
    await tester.pumpAndSettle();
    expect(tester.getRect(searchBox).top, scrolled);
  });

  testWidgets('picking the last row after scrolling down to it above the open '
      'keyboard does not bring the search box back', (tester) async {
    await openSheetOnShortPhone(tester, textScale: 1);
    await unpickTheRow(tester);
    await tapSearchBoxAndOpenKeyboard(tester, 300);
    await scrollByHand(tester, 800);
    final lastRow = find.byKey(const Key('your_rate_row_rate-3'));
    expect(searchBox.hitTestable(), findsNothing);

    await tester.tapAt(tester.getRect(lastRow).topLeft + const Offset(40, 24));
    await tester.pumpAndSettle();

    expect(useButton, findsOneWidget);
    expect(searchBox.hitTestable(), findsNothing);
  });
}
