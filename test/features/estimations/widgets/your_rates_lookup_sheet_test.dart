import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/your_rates_bloc/your_rates_bloc.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_header.dart';
import 'package:construculator/features/estimation/presentation/widgets/your_rates_lookup_sheet.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/check/testing/fake_active_user_provider.dart';
import 'package:construculator/libraries/company/domain/current_company_resolver.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/fake_your_rates_database.dart';
import '../../../utils/start_test_session.dart';
import '../helpers/sheet_fill_tests.dart';

void main() {
  late FakeSupabaseWrapper fakeSupabase;
  late FakeYourRatesDatabase database;
  late AppLocalizations l10n;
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
    l10n = lookupAppLocalizations(const Locale('en'));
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

  Future<void> openSheet(
    WidgetTester tester,
    List<YourRateEntry?> results, {
    String initialQuery = '',
    EquipmentPricingMethod method = EquipmentPricingMethod.day,
    List<EquipmentPricingMethod>? switchedTo,
    ThemeData? theme,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? CoreTheme.light(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const Key('open_sheet'),
                onPressed: () async {
                  results.add(
                    await YourRatesLookupSheet.show(
                      context: context,
                      initialQuery: initialQuery,
                      method: method,
                      onSwitchMethod: (switched) => switchedTo?.add(switched),
                      clock: clock,
                      blocFactory: () => Modular.get<YourRatesBloc>(),
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open_sheet')));
    await tester.pumpAndSettle();
  }

  testSheetFillInEachTheme(
    'the equipment look-up sheet',
    (tester, theme) => openSheet(tester, [], theme: theme),
  );

  group('YourRatesLookupSheet – with no signal', () {
    testWidgets('shows the saved prices, not the no-saved-rates text', (
      tester,
    ) async {
      final user = FakeUser(id: 'user-1', createdAt: '2026-01-01T00:00:00Z');
      await Modular.get<CurrentCompanyResolver>().clearCache();
      database.keepCompanyOnPhone(userId: user.id, companyId: 'company-1');
      fakeSupabase
        ..setCurrentUser(user)
        ..shouldThrowOnRpc = true
        ..rpcExceptionType = SupabaseExceptionType.socket;

      await openSheet(tester, []);

      expect(find.byKey(const Key('your_rate_row_rate-0')), findsOneWidget);
      expect(find.byKey(const Key('your_rates_empty_state')), findsNothing);
    });
  });

  group('YourRatesLookupSheet – header', () {
    testWidgets('shows a back arrow next to the Look up a rate title', (
      tester,
    ) async {
      await openSheet(tester, []);

      expect(find.byKey(SheetHeader.backButtonKey), findsOneWidget);
      expect(find.text(l10n.yourRatesLookupTitle), findsOneWidget);
    });

    testWidgets('keeps the search field above the keyboard', (tester) async {
      fakeSupabase.reset();
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      addTearDown(tester.view.resetViewInsets);
      await openSheet(tester, []);

      final keyboardTop =
          (tester.view.physicalSize.height - 900) /
          tester.view.devicePixelRatio;
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.byKey(const Key('your_rates_search_field'))).bottom,
        lessThanOrEqualTo(keyboardTop),
      );
    });

    testWidgets('scrolls the results when the sheet is too short for them', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1170, 1200);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await openSheet(tester, []);

      await tester.dragUntilVisible(
        find.byKey(const Key('your_rate_row_rate-3')),
        find.byType(SingleChildScrollView),
        const Offset(0, -100),
      );

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('your_rate_row_rate-3')), findsOneWidget);
    });

    testWidgets('tapping the back arrow closes the sheet without a pick', (
      tester,
    ) async {
      final results = <YourRateEntry?>[];
      await openSheet(tester, results);

      await tester.tap(find.byKey(SheetHeader.backButtonKey));
      await tester.pumpAndSettle();

      expect(find.byType(YourRatesLookupSheet), findsNothing);
      expect(results, [null]);
    });
  });

  Map<String, dynamic> row(
    String id,
    String name, {
    String method = 'day',
    double amount = 100,
    DateTime? savedAt,
    DateTime? lastUsedAt,
  }) => {
    'id': id,
    'company_id': 'company-1',
    'category': 'equipment',
    'item_name': name,
    'rate_amount': amount,
    'rate_currency': 'USD',
    'equipment_method': method,
    'saved_at': (savedAt ?? DateTime(2026, 1, 1)).toIso8601String(),
    'last_used_at': lastUsedAt?.toIso8601String(),
  };

  Future<void> search(WidgetTester tester, String query) async {
    await tester.enterText(find.byKey(CoreSearchBox.textFieldKey), query);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
  }

  group('YourRatesLookupSheet – rows', () {
    testWidgets('lists every saved rate of the active method, not four', (
      tester,
    ) async {
      fakeSupabase.reset();
      database.reset();
      fakeSupabase.setRpcResponse(
        DatabaseConstants.getMyCompanyIdRpcFunction,
        'company-1',
      );
      database.seedRows([
        for (var i = 0; i < 6; i++) row('day-$i', 'Excavator $i'),
        row('job-1', 'Dumpster', method: 'job'),
      ]);

      await openSheet(tester, []);

      for (var i = 0; i < 6; i++) {
        expect(find.byKey(Key('your_rate_row_day-$i')), findsOneWidget);
      }
      expect(find.byKey(const Key('your_rate_row_job-1')), findsNothing);
    });

    testWidgets(
      'a Job rate is listed when the newest rates are all Day rates',
      (tester) async {
        fakeSupabase.reset();
        database.reset();
        fakeSupabase.setRpcResponse(
          DatabaseConstants.getMyCompanyIdRpcFunction,
          'company-1',
        );
        database.seedRows([
          row(
            'job-1',
            'Dumpster',
            method: 'job',
            savedAt: DateTime(2025, 12, 1),
          ),
          for (var i = 0; i < 5; i++)
            row('day-$i', 'Excavator $i', savedAt: DateTime(2026, 1, 1 + i)),
        ]);

        await openSheet(tester, [], method: EquipmentPricingMethod.job);

        expect(find.byKey(const Key('your_rate_row_job-1')), findsOneWidget);
        expect(find.byKey(const Key('your_rates_empty_state')), findsNothing);
      },
    );

    testWidgets('dates each saved rate: Used when added to an estimate, Saved '
        'when never added', (tester) async {
      database.reset();
      database.seedRows([
        row(
          'used-rate',
          'Mini excavator',
          savedAt: DateTime(2025, 12, 1),
          lastUsedAt: DateTime(2026, 1, 8),
        ),
        row('saved-rate', 'Scissor lift', savedAt: DateTime(2026, 1, 12)),
      ]);

      await openSheet(tester, []);

      expect(
        find.descendant(
          of: find.byKey(const Key('your_rate_row_used-rate')),
          matching: find.text('Used last week'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('your_rate_row_saved-rate')),
          matching: find.text('Saved 3 days ago'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('lists a rate used after a newer save above that save', (
      tester,
    ) async {
      database.reset();
      database.seedRows([
        row('saved-later', 'Scissor lift', savedAt: DateTime(2026, 1, 10)),
        row(
          'used-later',
          'Mini excavator',
          savedAt: DateTime(2025, 12, 1),
          lastUsedAt: DateTime(2026, 1, 14),
        ),
      ]);

      await openSheet(tester, []);

      expect(
        tester.getTopLeft(find.byKey(const Key('your_rate_row_used-later'))).dy,
        lessThan(
          tester
              .getTopLeft(find.byKey(const Key('your_rate_row_saved-later')))
              .dy,
        ),
      );
    });

    testWidgets('does not show the sample-rate notice', (tester) async {
      await openSheet(tester, []);

      expect(find.byKey(const Key('your_rates_disclaimer')), findsNothing);
    });
  });

  group('YourRatesLookupSheet – selecting a rate', () {
    testWidgets('shows the Use button for the selected row and returns it', (
      tester,
    ) async {
      final results = <YourRateEntry?>[];
      await openSheet(tester, results);

      await tester.tap(find.byKey(const Key('your_rate_row_rate-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('your_rates_use_button')));
      await tester.pumpAndSettle();

      expect(results.single!.id, 'rate-1');
    });

    testWidgets('announces only the tapped row as selected', (tester) async {
      final semantics = tester.ensureSemantics();
      await openSheet(tester, []);

      await tester.tap(find.byKey(const Key('your_rate_row_rate-1')));
      await tester.pumpAndSettle();

      expect(
        tester
            .getSemantics(find.byKey(const Key('your_rate_row_rate-1')))
            .flagsCollection
            .isSelected,
        Tristate.isTrue,
      );
      expect(
        tester
            .getSemantics(find.byKey(const Key('your_rate_row_rate-0')))
            .flagsCollection
            .isSelected,
        Tristate.isFalse,
      );
      semantics.dispose();
    });

    testWidgets('reads a row as its name, recency and price', (tester) async {
      final semantics = tester.ensureSemantics();
      await openSheet(tester, []);

      final label = tester
          .getSemantics(find.byKey(const Key('your_rate_row_rate-0')))
          .label;

      expect(label, startsWith('Excavator 0. '));
      expect(label, endsWith('\$100.00 ${l10n.yourRatesDaySuffix}'));
      semantics.dispose();
    });

    testWidgets('a Job pick returns a Job entry with its amount', (
      tester,
    ) async {
      fakeSupabase.reset();
      database.reset();
      fakeSupabase.setRpcResponse(
        DatabaseConstants.getMyCompanyIdRpcFunction,
        'company-1',
      );
      database.seedRows([row('job-1', 'Dumpster', method: 'job', amount: 400)]);
      final results = <YourRateEntry?>[];
      await openSheet(tester, results, method: EquipmentPricingMethod.job);

      expect(
        find.text(
          l10n.yourRatesUseButtonLabel('\$400.00', l10n.yourRatesJobSuffix),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('your_rates_use_button')));
      await tester.pumpAndSettle();

      expect(results.single!.equipmentMethod, EquipmentPricingMethod.job);
      expect(results.single!.rate.amount, 400);
    });

    testWidgets('tapping the selected row again deselects it', (tester) async {
      await openSheet(tester, []);

      await tester.tap(find.byKey(const Key('your_rate_row_rate-1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('your_rates_use_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('your_rate_row_rate-1')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('your_rates_use_button')), findsNothing);
    });

    testWidgets('hides the Use button when the selected row is not on screen', (
      tester,
    ) async {
      await openSheet(tester, []);
      expect(find.byKey(const Key('your_rates_use_button')), findsOneWidget);

      await search(tester, '3');

      expect(find.byKey(const Key('your_rate_row_rate-0')), findsNothing);
      expect(find.byKey(const Key('your_rate_row_rate-3')), findsOneWidget);
      expect(find.byKey(const Key('your_rates_use_button')), findsNothing);
    });

    testWidgets('a search with no match shows the line and no Use button', (
      tester,
    ) async {
      await openSheet(tester, []);
      expect(find.byKey(const Key('your_rates_use_button')), findsOneWidget);

      await search(tester, 'stump grinder');

      expect(
        find.text(l10n.yourRatesNoMatchState('stump grinder')),
        findsOneWidget,
      );
      expect(find.text('No matches for “stump grinder”'), findsOneWidget);
      expect(find.byKey(const Key('your_rates_use_button')), findsNothing);
    });

    testWidgets('the clear button has a clear label', (tester) async {
      await openSheet(tester, []);
      await search(tester, 'Excavator');

      expect(
        find.bySemanticsLabel(l10n.yourRatesClearSearchSemanticLabel),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(l10n.yourRatesLookupButton), findsNothing);
    });
  });

  group('YourRatesLookupSheet – height', () {
    const screen = Size(390, 844);
    const homeBar = 34.0;

    void useScreenWithHomeBar(WidgetTester tester) {
      tester.view.physicalSize = screen * 3;
      tester.view.devicePixelRatio = 3;
      tester.view.padding = const FakeViewPadding(bottom: homeBar * 3);
      addTearDown(tester.view.reset);
    }

    double sheetTop(WidgetTester tester) =>
        tester.getTopLeft(find.text(l10n.yourRatesLookupTitle)).dy;

    testWidgets('keeps one tall height while the rows change', (tester) async {
      useScreenWithHomeBar(tester);
      await openSheet(tester, []);
      final topWithFourRows = sheetTop(tester);

      await search(tester, '3');
      final topWithOneRow = sheetTop(tester);
      await search(tester, 'stump grinder');

      expect(topWithOneRow, topWithFourRows);
      expect(sheetTop(tester), topWithFourRows);
      expect(topWithFourRows, lessThan(screen.height * (1 - 0.887) + 48));
    });

    testWidgets('pins the Use button at the foot, above the home bar', (
      tester,
    ) async {
      useScreenWithHomeBar(tester);
      await openSheet(tester, []);
      await search(tester, '3');
      await tester.tap(find.byKey(const Key('your_rate_row_rate-3')));
      await tester.pumpAndSettle();

      expect(
        tester.getBottomLeft(find.byKey(const Key('your_rates_use_button'))).dy,
        screen.height - homeBar - CoreSpacing.space4,
      );
    });
  });

  group('YourRatesLookupSheet – side insets', () {
    testWidgets('lines the search box, heading and Use button 20 dp in and '
        'the rows 12 dp in, as the frame does', (tester) async {
      await openSheet(tester, []);

      final sheetLeft = tester.getRect(find.byType(YourRatesLookupSheet)).left;
      double inset(Finder finder) => tester.getRect(finder).left - sheetLeft;
      expect(
        inset(find.byKey(const Key('your_rates_search_field'))),
        CoreSpacing.space5,
      );
      expect(
        inset(find.text(l10n.yourRatesName.toUpperCase())),
        CoreSpacing.space5,
      );
      expect(
        inset(find.byKey(const Key('your_rates_use_button'))),
        CoreSpacing.space5,
      );
      expect(
        inset(find.byKey(const Key('your_rate_row_rate-0'))),
        CoreSpacing.space3,
      );
    });

    testWidgets('lines the error row 20 dp in', (tester) async {
      database.getAllError = StateError('database locked');
      await openSheet(tester, []);

      final sheetLeft = tester.getRect(find.byType(YourRatesLookupSheet)).left;
      expect(
        tester.getRect(find.byKey(const Key('your_rates_load_error'))).left -
            sheetLeft,
        CoreSpacing.space5,
      );
    });
  });

  group('YourRatesLookupSheet – with the keyboard open', () {
    const screen = Size(320, 568);
    const useButton = Key('your_rates_use_button');

    Future<void> openOnShortPhoneWithRowPicked(
      WidgetTester tester, {
      double textScale = 1,
    }) async {
      tester.view.physicalSize = screen * 3;
      tester.view.devicePixelRatio = 3;
      tester.view.padding = const FakeViewPadding(bottom: 34 * 3);
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openSheet(tester, []);
    }

    Future<void> openKeyboard(WidgetTester tester, double height) async {
      tester.view.padding = FakeViewPadding.zero;
      tester.view.viewInsets = FakeViewPadding(bottom: height * 3);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
    }

    for (final textScale in const [1.0, 2.0]) {
      testWidgets('keeps the Use button 16 dp above a 300 dp keyboard on a '
          '320 x 568 phone, text size $textScale', (tester) async {
        await openOnShortPhoneWithRowPicked(tester, textScale: textScale);

        await openKeyboard(tester, 300);

        expect(tester.takeException(), isNull);
        expect(
          tester.getBottomLeft(find.byKey(useButton)).dy,
          screen.height - 300 - CoreSpacing.space4,
        );
      });
    }

    testWidgets('opens a 360 dp keyboard with no row picked and no Use '
        'button, at text size 2.0', (tester) async {
      tester.view.physicalSize = screen * 3;
      tester.view.devicePixelRatio = 3;
      tester.view.padding = const FakeViewPadding(bottom: 34 * 3);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openSheet(tester, []);
      await tester.ensureVisible(find.byKey(const Key('your_rate_row_rate-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('your_rate_row_rate-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(CoreSearchBox.textFieldKey));
      await tester.pump();

      await openKeyboard(tester, 360);

      expect(tester.takeException(), isNull);
      expect(find.byKey(useButton), findsNothing);
      expect(
        tester
            .getBottomLeft(find.byKey(const Key('your_rates_search_field')))
            .dy,
        lessThanOrEqualTo(screen.height - 360),
      );
    });

    testWidgets('keeps the search box focused while the header moves', (
      tester,
    ) async {
      await openOnShortPhoneWithRowPicked(tester);
      await tester.tap(find.byKey(CoreSearchBox.textFieldKey));
      await tester.pump();

      await openKeyboard(tester, 360);

      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(CoreSearchBox.textFieldKey),
                matching: find.byType(EditableText),
              ),
            )
            .focusNode
            .hasFocus,
        isTrue,
      );
    });

    testWidgets('the title scrolls away with the rows only while the '
        'keyboard is open', (tester) async {
      await openOnShortPhoneWithRowPicked(tester);
      final titleTop = tester
          .getTopLeft(find.text(l10n.yourRatesLookupTitle))
          .dy;

      await openKeyboard(tester, 300);
      await tester.drag(
        find.text(l10n.yourRatesLookupTitle),
        const Offset(0, -60),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text(l10n.yourRatesLookupTitle)).dy,
        lessThan(titleTop),
      );

      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tester.drag(
        find.text(l10n.yourRatesLookupTitle),
        const Offset(0, -60),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text(l10n.yourRatesLookupTitle)).dy,
        titleTop,
      );
    });
  });

  group('YourRatesLookupSheet – what stays in place while typing', () {
    const useButton = Key('your_rates_use_button');
    const searchBox = Key('your_rates_search_field');

    Future<void> openWithKeyboard(
      WidgetTester tester, {
      required Size screen,
      required double keyboard,
      double textScale = 1,
      required List<YourRateEntry?> results,
    }) async {
      tester.view.physicalSize = screen * 3;
      tester.view.devicePixelRatio = 3;
      tester.view.padding = const FakeViewPadding(bottom: 34 * 3);
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openSheet(tester, results);
      await tester.showKeyboard(find.byKey(CoreSearchBox.textFieldKey));
      tester.view.padding = FakeViewPadding.zero;
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 3);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
    }

    double titleTop(WidgetTester tester) =>
        tester.getTopLeft(find.text(l10n.yourRatesLookupTitle)).dy;

    testWidgets('keeps the title and the Use button in place while the rows '
        'scroll on a 390 x 844 phone with a 360 dp keyboard', (tester) async {
      database.seedRows([
        for (var i = 4; i < 12; i++)
          row('rate-$i', 'Excavator $i', savedAt: DateTime(2025, 12, i)),
      ]);
      await openWithKeyboard(
        tester,
        screen: const Size(390, 844),
        keyboard: 360,
        results: [],
      );
      final titleBefore = titleTop(tester);

      await tester.scrollUntilVisible(
        find.byKey(const Key('your_rate_row_rate-11')),
        100,
        scrollable: find.ancestor(
          of: find.byKey(searchBox),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(titleTop(tester), titleBefore);
      expect(
        tester.getBottomLeft(find.byKey(useButton)).dy,
        844 - 360 - CoreSpacing.space4,
      );
    });

    for (final textScale in const [1.0, 2.0]) {
      testWidgets('keeps the search box in view and lets the Use button '
          'scroll when both do not fit above a 360 dp keyboard on a '
          '320 x 568 phone, text size $textScale', (tester) async {
        final results = <YourRateEntry?>[];
        await openWithKeyboard(
          tester,
          screen: const Size(320, 568),
          keyboard: 360,
          textScale: textScale,
          results: results,
        );

        expect(tester.takeException(), isNull);
        expect(
          tester.getBottomLeft(find.byKey(searchBox)).dy,
          lessThanOrEqualTo(568 - 360),
        );
        await tester.ensureVisible(find.byKey(useButton));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(useButton));
        await tester.pumpAndSettle();
        expect(results, [
          isA<YourRateEntry>().having((entry) => entry.id, 'id', 'rate-0'),
        ]);
      });

      testWidgets('opens a 170 dp keyboard on a 568 x 320 phone in landscape '
          'with the search box in view and no overflow, text size '
          '$textScale', (tester) async {
        await openWithKeyboard(
          tester,
          screen: const Size(568, 320),
          keyboard: 170,
          textScale: textScale,
          results: [],
        );

        expect(tester.takeException(), isNull);
        expect(
          tester.getBottomLeft(find.byKey(searchBox)).dy,
          lessThanOrEqualTo(320 - 170),
        );
      });
    }

    testWidgets('keeps the search box in view while a 170 dp keyboard opens '
        'in steps on a 568 x 320 phone, text size 2.0', (tester) async {
      tester.view.physicalSize = const Size(568, 320) * 3;
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.view.resetViewInsets);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openSheet(tester, []);
      await tester.showKeyboard(find.byKey(CoreSearchBox.textFieldKey));
      for (var i = 1; i <= 15; i++) {
        tester.view.viewInsets = FakeViewPadding(bottom: 170 * 3 * i / 15);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        tester.getBottomLeft(find.byKey(searchBox)).dy,
        lessThanOrEqualTo(320 - 170),
      );
    });
  });

  group('YourRatesLookupSheet – YOUR RATES heading', () {
    const headingKey = Key('your_rates_heading');

    testWidgets('sits above the rows, 24 dp under the search box', (
      tester,
    ) async {
      await openSheet(tester, []);

      final heading = tester.getRect(find.byKey(headingKey));
      expect(find.text(l10n.yourRatesName.toUpperCase()), findsOneWidget);
      expect(
        heading.top -
            tester
                .getRect(find.byKey(const Key('your_rates_search_field')))
                .bottom,
        CoreSpacing.space4,
      );
      expect(
        tester.getTopLeft(find.text(l10n.yourRatesName.toUpperCase())).dy -
            tester
                .getRect(find.byKey(const Key('your_rates_search_field')))
                .bottom,
        CoreSpacing.space6,
      );
      expect(
        tester.getRect(find.byKey(const Key('your_rate_row_rate-0'))).top,
        heading.bottom,
      );
    });

    testWidgets('stays above the error row when the saved prices cannot be '
        'read', (tester) async {
      database.getAllError = StateError('database locked');

      await openSheet(tester, []);

      expect(
        tester.getTopLeft(find.byKey(const Key('your_rates_load_error'))).dy -
            tester
                .getBottomLeft(find.text(l10n.yourRatesName.toUpperCase()))
                .dy,
        CoreSpacing.space2 + CoreSpacing.space1,
      );
    });

    testWidgets('stays above the error row while Try again runs', (
      tester,
    ) async {
      database.getAllError = StateError('database locked');
      await openSheet(tester, []);
      database.getAllError = null;
      final gate = Completer<void>();
      database.getAllGate = gate;

      await tester.tap(find.byKey(const Key('your_rates_try_again_button')));
      await tester.pump();

      expect(find.byKey(const Key('your_rates_load_error')), findsOneWidget);
      expect(find.byKey(headingKey), findsOneWidget);

      gate.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('is left out when no rate matches', (tester) async {
      await openSheet(tester, []);

      await search(tester, 'stump grinder');

      expect(
        find.text(l10n.yourRatesNoMatchState('stump grinder')),
        findsOneWidget,
      );
      expect(find.byKey(headingKey), findsNothing);
    });

    testWidgets('comes back with the rows when the search is cleared after '
        'a no-match', (tester) async {
      await openSheet(tester, []);
      await search(tester, 'stump grinder');

      await search(tester, '');

      expect(find.byKey(headingKey), findsOneWidget);
      expect(
        tester.getRect(find.byKey(const Key('your_rate_row_rate-0'))).top,
        tester.getRect(find.byKey(headingKey)).bottom,
      );
    });

    testWidgets('is left out when nothing is saved yet', (tester) async {
      database.reset();

      await openSheet(tester, []);

      expect(find.byKey(const Key('your_rates_empty_state')), findsOneWidget);
      expect(find.byKey(headingKey), findsNothing);
    });

    testWidgets('is left out while the saved prices load', (tester) async {
      final gate = Completer<void>();
      database.getAllGate = gate;
      await tester.pumpWidget(
        MaterialApp(
          theme: CoreTheme.light(),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                key: const Key('open_sheet'),
                onPressed: () => YourRatesLookupSheet.show(
                  context: context,
                  initialQuery: '',
                  method: EquipmentPricingMethod.day,
                  onSwitchMethod: (_) {},
                  clock: clock,
                  blocFactory: () => Modular.get<YourRatesBloc>(),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open_sheet')));
      await tester.pump();
      await tester.pump();

      expect(find.byType(CoreLoadingIndicator), findsOneWidget);
      expect(find.byKey(headingKey), findsNothing);

      gate.complete();
      await tester.pumpAndSettle();
    });
  });

  group('YourRatesLookupSheet – when the saved prices cannot be read', () {
    testWidgets('shows the error row, never the no-saved-rates text', (
      tester,
    ) async {
      database.getAllError = StateError('database locked');

      await openSheet(tester, []);

      expect(find.byKey(const Key('your_rates_load_error')), findsOneWidget);
      expect(find.text(l10n.yourRatesLoadError), findsOneWidget);
      expect(
        find.byKey(const Key('your_rates_try_again_button')),
        findsOneWidget,
      );
      expect(find.text(l10n.yourRatesEmptyState), findsNothing);
      expect(find.byKey(const Key('your_rates_empty_state')), findsNothing);
    });

    testWidgets('Try again searches again and shows the rows when it works', (
      tester,
    ) async {
      database.getAllError = StateError('database locked');
      await openSheet(tester, []);

      database.getAllError = null;
      await tester.tap(find.byKey(const Key('your_rates_try_again_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('your_rates_load_error')), findsNothing);
      expect(find.byKey(const Key('your_rate_row_rate-0')), findsOneWidget);
    });

    testWidgets('a failed search keeps the typed words for Try again', (
      tester,
    ) async {
      await openSheet(tester, []);
      database.getAllError = StateError('database locked');
      await search(tester, '1');
      expect(find.byKey(const Key('your_rates_load_error')), findsOneWidget);

      database.getAllError = null;
      await tester.tap(find.byKey(const Key('your_rates_try_again_button')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('your_rate_row_rate-1')), findsOneWidget);
      expect(find.byKey(const Key('your_rate_row_rate-0')), findsNothing);
    });

    group('while Try again runs', () {
      const tryAgainKey = Key('your_rates_try_again_button');
      const errorKey = Key('your_rates_load_error');

      int yourRatesReads() => database.getAllCalls
          .where((call) => call.sql.contains('your_rates'))
          .length;

      Future<void> openFailedSheetAndHoldRetry(WidgetTester tester) async {
        database.getAllError = StateError('database locked');
        await openSheet(tester, []);
        database.getAllError = null;
        database.getAllGate = Completer<void>();
      }

      testWidgets('the error row and its label stay, with no spinner', (
        tester,
      ) async {
        await openFailedSheetAndHoldRetry(tester);

        await tester.tap(find.byKey(tryAgainKey));
        await tester.pumpAndSettle();

        expect(find.byKey(errorKey), findsOneWidget);
        expect(find.text(l10n.yourRatesLoadError), findsOneWidget);
        expect(find.text(l10n.yourRatesTryAgain), findsOneWidget);
        expect(find.byType(CoreLoadingIndicator), findsNothing);

        database.getAllGate!.complete();
        await tester.pumpAndSettle();
      });

      testWidgets('Try again is disabled and a second tap reads nothing', (
        tester,
      ) async {
        await openFailedSheetAndHoldRetry(tester);
        final readsBefore = yourRatesReads();

        await tester.tap(find.byKey(tryAgainKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(tryAgainKey));
        await tester.pumpAndSettle();

        expect(yourRatesReads(), readsBefore + 1);

        database.getAllGate!.complete();
        await tester.pumpAndSettle();
      });

      testWidgets('Enter on Try again does not move focus into the search '
          'field', (tester) async {
        await openFailedSheetAndHoldRetry(tester);
        bool hasFocus(Key key) => find
            .descendant(
              of: find.byKey(key),
              matching: find.byElementPredicate(
                (element) =>
                    element == FocusManager.instance.primaryFocus!.context,
              ),
            )
            .evaluate()
            .isNotEmpty;
        for (var tabs = 0; tabs < 6 && !hasFocus(tryAgainKey); tabs++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        }
        expect(hasFocus(tryAgainKey), isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(hasFocus(const Key('your_rates_search_field')), isFalse);
        expect(find.byKey(errorKey), findsOneWidget);

        database.getAllGate!.complete();
        await tester.pumpAndSettle();
      });

      testWidgets('the rows replace the error row when the retry works', (
        tester,
      ) async {
        await openFailedSheetAndHoldRetry(tester);
        await tester.tap(find.byKey(tryAgainKey));
        await tester.pumpAndSettle();

        database.getAllGate!.complete();
        await tester.pumpAndSettle();

        expect(find.byKey(errorKey), findsNothing);
        expect(find.byKey(const Key('your_rate_row_rate-0')), findsOneWidget);
      });

      testWidgets('the row stays and Try again works again when the retry '
          'fails', (tester) async {
        await openFailedSheetAndHoldRetry(tester);
        await tester.tap(find.byKey(tryAgainKey));
        await tester.pumpAndSettle();
        expect(find.byKey(errorKey), findsOneWidget);

        database.getAllGate!.completeError(StateError('database locked'));
        await tester.pumpAndSettle();

        expect(find.byKey(errorKey), findsOneWidget);
        database.getAllGate = null;
        await tester.tap(find.byKey(tryAgainKey));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('your_rate_row_rate-0')), findsOneWidget);
      });

      testWidgets('Try again reads the saved prices once while no retry is '
          'running', (tester) async {
        database.getAllError = StateError('database locked');
        await openSheet(tester, []);
        final readsBefore = yourRatesReads();

        await tester.tap(find.byKey(tryAgainKey));
        await tester.pumpAndSettle();

        expect(yourRatesReads(), readsBefore + 1);
      });

      testWidgets('typing a name while the row shows keeps it, with Try again '
          'ignoring taps, until the search ends', (tester) async {
        await openFailedSheetAndHoldRetry(tester);

        await search(tester, '1');
        final readsBefore = yourRatesReads();
        await tester.tap(find.byKey(tryAgainKey));
        await tester.pumpAndSettle();

        expect(find.byKey(errorKey), findsOneWidget);
        expect(find.byType(CoreLoadingIndicator), findsNothing);
        expect(yourRatesReads(), readsBefore);

        database.getAllGate!.complete();
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('your_rate_row_rate-1')), findsOneWidget);
      });

      testWidgets('typing after Try again keeps the row and shows no '
          'spinner', (tester) async {
        await openFailedSheetAndHoldRetry(tester);
        await tester.tap(find.byKey(tryAgainKey));
        await tester.pumpAndSettle();

        await search(tester, '1');

        expect(find.byKey(errorKey), findsOneWidget);
        expect(find.text(l10n.yourRatesTryAgain), findsOneWidget);
        expect(find.byType(CoreLoadingIndicator), findsNothing);

        database.getAllGate!.complete();
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('your_rate_row_rate-1')), findsOneWidget);
      });

      testWidgets('Try again with words typed reads at once and ignores a '
          'second tap, without waiting out the typing debounce', (
        tester,
      ) async {
        await openSheet(tester, []);
        database.getAllError = StateError('database locked');
        await search(tester, '1');
        expect(find.byKey(errorKey), findsOneWidget);
        database.getAllError = null;
        database.getAllGate = Completer<void>();
        final readsBefore = yourRatesReads();

        await tester.tap(find.byKey(tryAgainKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(tryAgainKey));
        await tester.pumpAndSettle();

        expect(yourRatesReads(), readsBefore + 1);

        database.getAllGate!.complete();
        await tester.pumpAndSettle();
      });

      testWidgets('a first load shows the spinner, not the error row', (
        tester,
      ) async {
        database.getAllGate = Completer<void>();
        await tester.pumpWidget(
          MaterialApp(
            theme: CoreTheme.light(),
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  key: const Key('open_sheet'),
                  onPressed: () => YourRatesLookupSheet.show(
                    context: context,
                    initialQuery: '',
                    method: EquipmentPricingMethod.day,
                    onSwitchMethod: (_) {},
                    clock: clock,
                    blocFactory: () => Modular.get<YourRatesBloc>(),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('open_sheet')));
        await tester.pump();
        await tester.pump();

        expect(find.byType(CoreLoadingIndicator), findsOneWidget);
        expect(find.byKey(errorKey), findsNothing);

        database.getAllGate!.complete();
        await tester.pumpAndSettle();
      });
    });
  });

  group('YourRatesLookupSheet – a match under the other pricing method', () {
    const noticeKey = Key('your_rates_other_method_notice');
    const actionKey = Key('your_rates_other_method_action');

    void seed(List<Map<String, dynamic>> rows) {
      database.reset();
      database.seedRows(rows);
    }

    testWidgets(
      'Day active, only a job price matches: says so in place of the plain '
      'no-match line, with the action to show job prices',
      (tester) async {
        seed([row('job-1', 'Dumpster', method: 'job', amount: 340)]);
        await openSheet(tester, []);

        await search(tester, 'dumpster');

        expect(
          find.text(
            'No day rates for “dumpster”. It has a job price of \$340.00.',
          ),
          findsOneWidget,
        );
        expect(find.text(l10n.yourRatesShowJobPrices), findsOneWidget);
        expect(find.byKey(noticeKey), findsOneWidget);
        expect(find.byKey(const Key('your_rates_empty_state')), findsNothing);
        expect(find.byKey(const Key('your_rate_row_job-1')), findsNothing);
      },
    );

    testWidgets('Job active, only a day rate matches: offers the day rates', (
      tester,
    ) async {
      seed([row('day-1', 'Dumpster', amount: 120)]);
      await openSheet(tester, [], method: EquipmentPricingMethod.job);

      await search(tester, 'dumpster');

      expect(
        find.text(
          'No job prices for “dumpster”. It has a day rate of \$120.00.',
        ),
        findsOneWidget,
      );
      expect(find.text(l10n.yourRatesShowDayRates), findsOneWidget);
    });

    testWidgets('several matches give the count and the range', (tester) async {
      seed([
        row('job-1', 'Dumpster 10 yd', method: 'job', amount: 340),
        row('job-2', 'Dumpster 20 yd', method: 'job', amount: 520),
        row('job-3', 'Dumpster 30 yd', method: 'job', amount: 400),
      ]);
      await openSheet(tester, []);

      await search(tester, 'dumpster');

      expect(
        find.text(
          'No day rates for “dumpster”. It has 3 job prices, '
          'from \$340.00 to \$520.00.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('tapping the action switches the caller to the other method '
        'and keeps the typed words', (tester) async {
      seed([row('job-1', 'Dumpster', method: 'job', amount: 340)]);
      final switched = <EquipmentPricingMethod>[];
      await openSheet(tester, [], switchedTo: switched);
      await search(tester, 'dumpster');

      await tester.tap(find.byKey(actionKey));
      await tester.pumpAndSettle();

      expect(switched, [EquipmentPricingMethod.job]);
      expect(find.byKey(noticeKey), findsNothing);
      expect(find.text('dumpster'), findsOneWidget);
    });

    testWidgets('after the switch a lone match is listed as a job price, '
        'selected, with the Use button naming it', (tester) async {
      seed([row('job-1', 'Dumpster', method: 'job', amount: 340)]);
      await openSheet(tester, []);
      await search(tester, 'dumpster');

      await tester.tap(find.byKey(actionKey));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('your_rate_row_job-1')), findsOneWidget);
      expect(
        find.widgetWithText(
          CoreButton,
          l10n.yourRatesUseButtonLabel('\$340.00', 'job'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('after the switch several matches are listed and none is '
        'selected until one is tapped', (tester) async {
      seed([
        row('job-1', 'Dumpster 10 yd', method: 'job', amount: 340),
        row('job-2', 'Dumpster 20 yd', method: 'job', amount: 520),
      ]);
      await openSheet(tester, []);
      await search(tester, 'dumpster');

      await tester.tap(find.byKey(actionKey));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('your_rate_row_job-1')), findsOneWidget);
      expect(find.byKey(const Key('your_rate_row_job-2')), findsOneWidget);
      expect(find.byKey(const Key('your_rates_use_button')), findsNothing);

      await tester.tap(find.byKey(const Key('your_rate_row_job-2')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('your_rates_use_button')), findsOneWidget);
    });

    testWidgets('using the lone match after the switch returns that rate', (
      tester,
    ) async {
      seed([row('job-1', 'Dumpster', method: 'job', amount: 340)]);
      final results = <YourRateEntry?>[];
      await openSheet(tester, results);
      await search(tester, 'dumpster');
      await tester.tap(find.byKey(actionKey));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('your_rates_use_button')));
      await tester.pumpAndSettle();

      expect(
        results.single,
        isA<YourRateEntry>()
            .having((entry) => entry.id, 'id', 'job-1')
            .having(
              (entry) => entry.equipmentMethod,
              'equipmentMethod',
              EquipmentPricingMethod.job,
            ),
      );
    });

    testWidgets('a match under neither method keeps the plain no-match line', (
      tester,
    ) async {
      seed([row('job-1', 'Dumpster', method: 'job')]);
      await openSheet(tester, []);

      await search(tester, 'crane');

      expect(find.text(l10n.yourRatesNoMatchState('crane')), findsOneWidget);
      expect(find.byKey(noticeKey), findsNothing);
    });

    testWidgets(
      'a match under the active method lists it and shows no notice',
      (tester) async {
        seed([
          row('day-1', 'Dumpster', amount: 120),
          row('job-1', 'Dumpster XL', method: 'job', amount: 340),
        ]);
        await openSheet(tester, []);

        await search(tester, 'dumpster');

        expect(find.byKey(const Key('your_rate_row_day-1')), findsOneWidget);
        expect(find.byKey(noticeKey), findsNothing);
      },
    );

    testWidgets('no search typed: the empty list stays plain even when the '
        'other method has rates', (tester) async {
      seed([row('job-1', 'Dumpster', method: 'job')]);

      await openSheet(tester, []);

      expect(find.byKey(const Key('your_rates_empty_state')), findsOneWidget);
      expect(find.byKey(noticeKey), findsNothing);
    });

    testWidgets('a failed read shows the error row, not the notice', (
      tester,
    ) async {
      seed([row('job-1', 'Dumpster', method: 'job')]);
      await openSheet(tester, []);
      database.getAllError = StateError('database locked');

      await search(tester, 'dumpster');

      expect(find.byKey(const Key('your_rates_load_error')), findsOneWidget);
      expect(find.byKey(noticeKey), findsNothing);
    });
  });

  group('YourRatesLookupSheet – opening on the typed name', () {
    const useButton = Key('your_rates_use_button');

    String searchBoxText(WidgetTester tester) => tester
        .widget<EditableText>(
          find.descendant(
            of: find.byKey(CoreSearchBox.textFieldKey),
            matching: find.byType(EditableText),
          ),
        )
        .controller
        .text;

    testWidgets('opens searched on the typed name, with its first row picked', (
      tester,
    ) async {
      database.reset();
      database.seedRows([
        row('mini', 'Mini excavator — 1.5 ton', amount: 150),
        row('lift', 'Scissor lift', amount: 90),
      ]);

      await openSheet(tester, [], initialQuery: 'mini excavator 1.5t');

      expect(searchBoxText(tester), 'mini excavator 1.5t');
      expect(find.byKey(const Key('your_rate_row_mini')), findsOneWidget);
      expect(find.byKey(const Key('your_rate_row_lift')), findsNothing);
      expect(
        find.text(
          l10n.yourRatesUseButtonLabel('\$150.00', l10n.yourRatesDaySuffix),
        ),
        findsOneWidget,
      );
    });

    testWidgets('opens with the newest saved rate picked when no name is '
        'typed', (tester) async {
      final semantics = tester.ensureSemantics();

      await openSheet(tester, []);

      expect(searchBoxText(tester), isEmpty);
      expect(
        tester
            .getSemantics(find.byKey(const Key('your_rate_row_rate-0')))
            .flagsCollection
            .isSelected,
        Tristate.isTrue,
      );
      expect(
        find.text(
          l10n.yourRatesUseButtonLabel('\$100.00', l10n.yourRatesDaySuffix),
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('picks no row when the typed name matches no rate', (
      tester,
    ) async {
      await openSheet(tester, [], initialQuery: 'stump grinder');

      expect(
        find.text(l10n.yourRatesNoMatchState('stump grinder')),
        findsOneWidget,
      );
      expect(find.byKey(useButton), findsNothing);
    });

    testWidgets('a later search keeps the row the user picked, not the first', (
      tester,
    ) async {
      await openSheet(tester, []);
      await tester.tap(find.byKey(const Key('your_rate_row_rate-2')));
      await tester.pumpAndSettle();

      await search(tester, 'Excavator');

      expect(
        find.text(
          l10n.yourRatesUseButtonLabel('\$102.00', l10n.yourRatesDaySuffix),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a later search picks no row after the user cleared the pick', (
      tester,
    ) async {
      await openSheet(tester, []);
      await tester.tap(find.byKey(const Key('your_rate_row_rate-0')));
      await tester.pumpAndSettle();

      await search(tester, '3');

      expect(find.byKey(const Key('your_rate_row_rate-3')), findsOneWidget);
      expect(find.byKey(useButton), findsNothing);
    });

    testWidgets('picks no row when Try again lists the rows after the first '
        'read failed', (tester) async {
      database.getAllError = StateError('database locked');
      await openSheet(tester, []);
      database.getAllError = null;

      await tester.tap(find.byKey(const Key('your_rates_try_again_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('your_rate_row_rate-0')), findsOneWidget);
      expect(find.byKey(useButton), findsNothing);
    });
  });
}
