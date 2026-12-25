import 'dart:async';

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/sample_rate_row.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/widgets/material_rate_lookup_sheet.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/company/domain/current_company_resolver.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/fake_your_rates_database.dart';
import '../../../utils/start_test_session.dart';
import '../../../utils/your_rates_bloc_without_debounce.dart';
import '../helpers/sheet_fill_tests.dart';

void main() {
  late FakeSupabaseWrapper fakeSupabase;
  late FakeYourRatesDatabase database;
  late FakeClockImpl clock;
  late AppLocalizations l10n;
  MaterialLookupPick? result;
  List<SampleRateRow> sampleRows = const [];
  var closed = false;

  const useButton = Key('material_lookup_use_button');
  final searchField = find.descendant(
    of: find.byKey(const Key('your_rates_search_field')),
    matching: find.byType(EditableText),
  );

  setUpAll(() async {
    clock = FakeClockImpl(DateTime(2026, 1, 15));
    database = FakeYourRatesDatabase();
    fakeSupabase = FakeSupabaseWrapper(clock: clock);
    Modular.init(
      EstimationModule(
        FakeAppBootstrapFactory.create(supabaseWrapper: fakeSupabase),
      ),
    );
    startTestSession();
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(database);
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });

  tearDownAll(Modular.dispose);

  Map<String, Object?> materialRow(
    String id,
    String name,
    double rate, {
    String? unit = 'liters',
  }) => {
    'id': id,
    'company_id': 'company-1',
    'category': 'material',
    'item_name': name,
    'rate_amount': rate,
    'rate_currency': 'USD',
    'unit': unit,
    'saved_at': clock.now().toIso8601String(),
  };

  setUp(() {
    result = null;
    closed = false;
    sampleRows = const [];
    database.reset();
    Modular.get<CurrentCompanyResolver>().clearCache();
    fakeSupabase.setRpcResponse(
      DatabaseConstants.getMyCompanyIdRpcFunction,
      'company-1',
    );
    database.seedRows([
      materialRow('proclassic', 'Interior paint ProClassic', 52),
      materialRow('signature', 'Interior paint Signature', 45),
      materialRow('screws', 'Drywall screws', 18, unit: 'boxes'),
      {
        ...materialRow('lift', 'Interior paint lift', 120, unit: null),
        'category': 'equipment',
        'equipment_method': 'day',
      },
    ]);
  });

  tearDown(() {
    fakeSupabase.reset();
    database.reset();
  });

  Future<void> openSheet(
    WidgetTester tester, {
    String initialQuery = 'interior paint',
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
                  result = await MaterialRateLookupSheet.show(
                    context: context,
                    initialQuery: initialQuery,
                    clock: clock,
                    blocFactory: yourRatesBlocWithoutDebounce,
                    sampleRatesFor: (_) => sampleRows,
                  );
                  closed = true;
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

  Future<void> typeQuery(WidgetTester tester, String query) async {
    await tester.enterText(searchField, query);
    await tester.pumpAndSettle();
  }

  CoreButton useButtonWidget(WidgetTester tester) =>
      tester.widget<CoreButton>(find.byKey(useButton));

  testSheetFillInEachTheme(
    'the material look-up sheet',
    (tester, theme) => openSheet(tester, theme: theme),
  );

  group('MaterialRateLookupSheet – opening', () {
    testWidgets('opens on the material name, already searched', (tester) async {
      await openSheet(tester);

      expect(find.text('interior paint'), findsOneWidget);
      expect(find.text(l10n.yourRatesLookupTitle), findsOneWidget);
      expect(find.text('YOUR RATES'), findsOneWidget);
      expect(find.byKey(const Key('your_rate_row_proclassic')), findsOneWidget);
      expect(find.byKey(const Key('your_rate_row_signature')), findsOneWidget);
      expect(find.byKey(const Key('your_rate_row_screws')), findsNothing);
    });

    testWidgets('starts the search box and the YOUR RATES heading 20 dp from '
        'the sheet edge, as the frame does', (tester) async {
      await openSheet(tester);

      final sheetLeft = tester
          .getRect(find.byType(MaterialRateLookupSheet))
          .left;
      expect(
        tester.getRect(find.byKey(const Key('your_rates_search_field'))).left -
            sheetLeft,
        CoreSpacing.space5,
      );
      expect(
        tester.getRect(find.text(l10n.yourRatesName.toUpperCase())).left -
            sheetLeft,
        CoreSpacing.space5,
      );
    });

    testWidgets('lists only material rates, never equipment ones', (
      tester,
    ) async {
      await openSheet(tester);

      expect(find.byKey(const Key('your_rate_row_lift')), findsNothing);
    });

    testWidgets('prices each row per its unit', (tester) async {
      await openSheet(tester, initialQuery: 'screws');

      expect(
        find.descendant(
          of: find.byKey(const Key('your_rate_row_screws')),
          matching: find.text('\$18.00 /bx', findRichText: true),
        ),
        findsOneWidget,
      );
    });

    testWidgets('shows a rate saved with no unit as its price alone', (
      tester,
    ) async {
      database.seedRows([materialRow('primer', 'PVA primer', 9.5, unit: null)]);
      await openSheet(tester, initialQuery: 'primer');

      expect(
        find.descendant(
          of: find.byKey(const Key('your_rate_row_primer')),
          matching: find.text('\$9.50', findRichText: true),
        ),
        findsOneWidget,
      );
    });

    testWidgets('clearing the box lists every saved material rate', (
      tester,
    ) async {
      await openSheet(tester);

      await typeQuery(tester, '');

      expect(find.byKey(const Key('your_rate_row_screws')), findsOneWidget);
      expect(find.byKey(const Key('your_rate_row_proclassic')), findsOneWidget);
    });

    testWidgets('leaves out the YOUR RATES heading when no rate matches', (
      tester,
    ) async {
      await openSheet(tester);

      await typeQuery(tester, 'epoxy grout');

      expect(find.text('YOUR RATES'), findsNothing);
      expect(find.byKey(const Key('your_rate_row_proclassic')), findsNothing);
    });
  });

  group('MaterialRateLookupSheet – picking', () {
    testWidgets('the button is greyed out as "Use rate" until a row is '
        'picked', (tester) async {
      await openSheet(tester);

      expect(useButtonWidget(tester).isDisabled, isTrue);
      expect(useButtonWidget(tester).label, l10n.materialLookupUseRateButton);
    });

    testWidgets('picking a row only selects it, and the button names its '
        'price', (tester) async {
      await openSheet(tester);

      await tester.tap(find.byKey(const Key('your_rate_row_proclassic')));
      await tester.pumpAndSettle();

      expect(closed, isFalse);
      expect(useButtonWidget(tester).isDisabled, isFalse);
      expect(useButtonWidget(tester).label, r'Use $52.00 /l');
    });

    testWidgets('the button returns the picked rate and closes the sheet', (
      tester,
    ) async {
      await openSheet(tester);

      await tester.tap(find.byKey(const Key('your_rate_row_signature')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(useButton));
      await tester.pumpAndSettle();

      expect(closed, isTrue);
      expect(
        result,
        isA<MaterialLookupYourRate>().having(
          (pick) => pick.entry.id,
          'id',
          'signature',
        ),
      );
    });

    testWidgets('tapping the picked row again unpicks it', (tester) async {
      await openSheet(tester);
      final row = find.byKey(const Key('your_rate_row_proclassic'));

      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();

      expect(useButtonWidget(tester).isDisabled, isTrue);
    });

    testWidgets('a search that drops the picked row greys the button again', (
      tester,
    ) async {
      await openSheet(tester);
      await tester.tap(find.byKey(const Key('your_rate_row_proclassic')));
      await tester.pumpAndSettle();

      await typeQuery(tester, 'signature');

      expect(useButtonWidget(tester).isDisabled, isTrue);
    });

    testWidgets('a pick hidden by a search does not come back when the row '
        'shows again', (tester) async {
      await openSheet(tester);
      await tester.tap(find.byKey(const Key('your_rate_row_proclassic')));
      await tester.pumpAndSettle();

      await typeQuery(tester, 'signature');
      await typeQuery(tester, 'interior paint');

      expect(useButtonWidget(tester).isDisabled, isTrue);
      expect(useButtonWidget(tester).label, l10n.materialLookupUseRateButton);
    });

    testWidgets('closing the sheet without the button returns nothing', (
      tester,
    ) async {
      await openSheet(tester);
      await tester.tap(find.byKey(const Key('your_rate_row_proclassic')));
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(closed, isTrue);
      expect(result, isNull);
    });
  });

  group('MaterialRateLookupSheet – height', () {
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
      await openSheet(tester);
      final topWithTwoRows = sheetTop(tester);

      await typeQuery(tester, 'proclassic');

      expect(sheetTop(tester), topWithTwoRows);
      expect(topWithTwoRows, lessThan(screen.height * (1 - 0.887) + 48));
    });

    testWidgets('lines the button and the picked row up with the frame: '
        'button 20 dp in, row 12 dp in', (tester) async {
      await openSheet(tester);
      await tester.tap(find.byKey(const Key('your_rate_row_proclassic')));
      await tester.pumpAndSettle();

      final sheetLeft = tester
          .getRect(find.byType(MaterialRateLookupSheet))
          .left;
      expect(
        tester.getRect(find.byKey(useButton)).left - sheetLeft,
        CoreSpacing.space5,
      );
      expect(
        tester.getRect(find.byKey(const Key('your_rate_row_proclassic'))).left -
            sheetLeft,
        CoreSpacing.space3,
      );
    });

    testWidgets('pins the button at the foot, above the home bar', (
      tester,
    ) async {
      useScreenWithHomeBar(tester);
      await openSheet(tester, initialQuery: 'proclassic');

      expect(
        tester.getBottomLeft(find.byKey(useButton)).dy,
        screen.height - homeBar - CoreSpacing.space4,
      );
    });
  });

  group('MaterialRateLookupSheet – searching', () {
    testWidgets('keeps the previous rows on screen while a search runs, '
        'with no spinner', (tester) async {
      await openSheet(tester);
      final gate = Completer<void>();
      database.getAllGate = gate;

      await tester.enterText(searchField, 'drywall');
      await tester.pump();

      expect(find.byKey(const Key('your_rate_row_proclassic')), findsOneWidget);
      expect(find.byType(CoreLoadingIndicator), findsNothing);

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('your_rate_row_screws')), findsOneWidget);
      expect(find.byKey(const Key('your_rate_row_proclassic')), findsNothing);
    });

    testWidgets('a search with no match shows one line, no rows, no button '
        'and no way to create an entry', (tester) async {
      await openSheet(tester);

      await typeQuery(tester, 'epoxy grout');

      expect(
        find.text(l10n.yourRatesNoMatchState('epoxy grout')),
        findsOneWidget,
      );
      expect(find.text('YOUR RATES'), findsNothing);
      expect(find.byKey(useButton), findsNothing);
      expect(find.textContaining('Create'), findsNothing);
    });

    testWidgets('puts the no-match line 36 dp under the search box, as the '
        'frame does', (tester) async {
      await openSheet(tester);

      await typeQuery(tester, 'epoxy grout');

      final noMatchLine = find.text(l10n.yourRatesNoMatchState('epoxy grout'));
      final searchBox = find.byKey(const Key('your_rates_search_field'));
      expect(
        tester.getTopLeft(noMatchLine).dy - tester.getBottomLeft(searchBox).dy,
        CoreSpacing.space6 + CoreSpacing.space3,
      );
    });
  });

  group('MaterialRateLookupSheet – saved prices cannot be read', () {
    testWidgets('shows the error row instead of saying nothing is saved', (
      tester,
    ) async {
      database.getAllError = StateError('database locked');
      await openSheet(tester);

      expect(find.byKey(const Key('your_rates_load_error')), findsOneWidget);
      expect(find.byKey(const Key('material_lookup_no_match')), findsNothing);
      expect(find.byKey(useButton), findsNothing);
    });

    testWidgets('Try again lists the rates once the read works', (
      tester,
    ) async {
      database.getAllError = StateError('database locked');
      await openSheet(tester);

      database.getAllError = null;
      await tester.tap(find.byKey(const Key('your_rates_try_again_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('your_rates_load_error')), findsNothing);
      expect(find.byKey(const Key('your_rate_row_proclassic')), findsOneWidget);
      expect(find.byKey(const Key('your_rate_row_screws')), findsNothing);
    });

    testWidgets('a failed search replaces the rows of the last one with the '
        'error row', (tester) async {
      await openSheet(tester);
      expect(find.byKey(const Key('your_rate_row_proclassic')), findsOneWidget);

      database.getAllError = StateError('database locked');
      await typeQuery(tester, 'interior');

      expect(find.byKey(const Key('your_rates_load_error')), findsOneWidget);
      expect(find.byKey(const Key('your_rate_row_proclassic')), findsNothing);
      expect(find.byKey(useButton), findsNothing);
    });

    testWidgets('keeps the YOUR RATES heading above the error row', (
      tester,
    ) async {
      database.getAllError = StateError('database locked');
      await openSheet(tester);

      final heading = find.text(l10n.yourRatesName.toUpperCase());
      expect(heading, findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(const Key('your_rates_load_error'))).dy -
            tester.getBottomLeft(heading).dy,
        CoreSpacing.space2 + CoreSpacing.space1,
      );
    });

    testWidgets('a retry that fails again brings back Try again, active', (
      tester,
    ) async {
      database.getAllError = StateError('database locked');
      await openSheet(tester);

      await tester.tap(find.byKey(const Key('your_rates_try_again_button')));
      await tester.pumpAndSettle();

      final row = tester.widget<CoreInlineErrorRow>(
        find.byKey(const Key('your_rates_load_error')),
      );
      expect(row.isActionDisabled, isFalse);
    });

    testWidgets('Try again keeps the error row with its action disabled '
        'while the read runs, and reads only once', (tester) async {
      database.getAllError = StateError('database locked');
      await openSheet(tester);
      final readsBefore = database.getAllCalls.length;
      final gate = Completer<void>();
      database.getAllGate = gate;
      addTearDown(() {
        if (!gate.isCompleted) gate.complete();
      });

      await tester.tap(find.byKey(const Key('your_rates_try_again_button')));
      await tester.pump();
      await tester.tap(
        find.byKey(const Key('your_rates_try_again_button')),
        warnIfMissed: false,
      );
      await tester.pump();

      final row = tester.widget<CoreInlineErrorRow>(
        find.byKey(const Key('your_rates_load_error')),
      );
      expect(row.isActionDisabled, isTrue);
      expect(find.text(l10n.yourRatesName.toUpperCase()), findsOneWidget);
      expect(find.byKey(const Key('your_rate_row_proclassic')), findsNothing);

      gate.complete();
      await tester.pumpAndSettle();
      expect(database.getAllCalls.length, readsBefore + 1);
    });
  });

  group('MaterialRateLookupSheet – nothing saved', () {
    testWidgets('an empty box with no saved rates shows no no-match line', (
      tester,
    ) async {
      database.reset();
      await openSheet(tester, initialQuery: 'primer');
      expect(find.text(l10n.yourRatesNoMatchState('primer')), findsOneWidget);

      await typeQuery(tester, '');

      expect(find.byKey(const Key('material_lookup_no_match')), findsNothing);
      expect(find.textContaining('No matches'), findsNothing);
    });
  });

  group('MaterialRateLookupSheet – sample cost file', () {
    SampleRateRow paint(
      String id,
      double rate, {
      double? coverage = 400,
      Unit coverageUnit = Unit.squareMeters,
    }) => SampleRateRow(
      id: id,
      productName: 'Paint $id',
      rate: Money(amount: rate),
      unit: Unit.liters,
      coverage: coverage,
      coverageUnit: coverageUnit,
    );

    final sampleGroup = find.byKey(const Key('material_lookup_sample_group'));
    final notice = find.byKey(const Key('material_lookup_sample_notice'));
    final footnote = find.byKey(
      const Key('material_lookup_price_per_unit_footnote'),
    );

    testWidgets('lists the sample rates under FROM SAMPLE COST FILE, below '
        'YOUR RATES, with the notice directly under the heading', (
      tester,
    ) async {
      sampleRows = [paint('a', 52)];
      await openSheet(tester);

      expect(find.text('FROM SAMPLE COST FILE'), findsOneWidget);
      expect(
        find.descendant(
          of: notice,
          matching: find.text(l10n.materialLookupSampleNotice),
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.text('YOUR RATES')).dy,
        lessThan(tester.getTopLeft(find.text('FROM SAMPLE COST FILE')).dy),
      );
      expect(
        tester.getTopLeft(notice).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const Key('sample_rate_row_a'))).dy,
        ),
      );
    });

    testWidgets('spaces the sample rows like the YOUR RATES rows', (
      tester,
    ) async {
      // A details line, as the saved rows' "Saved …" line, so both rows
      // are the same height.
      SampleRateRow withDetails(SampleRateRow row) => SampleRateRow(
        id: row.id,
        productName: row.productName,
        rate: row.rate,
        unit: row.unit,
        details: 'Satin, white',
      );
      sampleRows = [withDetails(paint('a', 52)), withDetails(paint('b', 38))];
      await openSheet(tester);

      double topOf(String key) => tester.getTopLeft(find.byKey(Key(key))).dy;
      expect(
        topOf('sample_rate_row_b') - topOf('sample_rate_row_a'),
        topOf('your_rate_row_signature') - topOf('your_rate_row_proclassic'),
      );
    });

    testWidgets('a new search lists the sample rates for the new words', (
      tester,
    ) async {
      sampleRows = [paint('a', 52)];
      await openSheet(tester);

      sampleRows = [paint('b', 38)];
      await typeQuery(tester, 'premium');

      expect(find.byKey(const Key('sample_rate_row_b')), findsOneWidget);
      expect(find.byKey(const Key('sample_rate_row_a')), findsNothing);
    });

    testWidgets('shows no sample heading and no notice without sample rates', (
      tester,
    ) async {
      await openSheet(tester);

      expect(sampleGroup, findsNothing);
      expect(find.text(l10n.materialLookupSampleNotice), findsNothing);
    });

    testWidgets('shows the sample group alone, without a YOUR RATES heading, '
        'when no saved rate matches', (tester) async {
      sampleRows = [paint('a', 52)];
      await openSheet(tester, initialQuery: 'epoxy grout');

      expect(sampleGroup, findsOneWidget);
      expect(find.text('YOUR RATES'), findsNothing);
      expect(find.byKey(const Key('material_lookup_no_match')), findsNothing);
      expect(find.byKey(useButton), findsOneWidget);
    });

    testWidgets('keeps the sample group when Your rates cannot be read', (
      tester,
    ) async {
      sampleRows = [paint('a', 52)];
      database.getAllError = StateError('database locked');
      await openSheet(tester);

      expect(find.byKey(const Key('your_rates_load_error')), findsOneWidget);
      expect(notice, findsOneWidget);
    });

    testWidgets('the notice uses Body Small text with 12 dp above and below '
        'and 16 dp at the sides', (tester) async {
      sampleRows = [paint('a', 52)];
      await openSheet(tester);

      final text = find.descendant(of: notice, matching: find.byType(Text));
      final box = tester.getRect(notice);
      final textRect = tester.getRect(text);
      const border = 1;
      expect(textRect.top - box.top, CoreSpacing.space3 + border);
      expect(box.bottom - textRect.bottom, CoreSpacing.space3 + border);
      expect(textRect.left - box.left, CoreSpacing.space4 + border);
      final style = tester.widget<Text>(text).style!;
      final bodySmall = tester.element(notice).textTheme.bodySmallRegular;
      expect(style.fontSize, bodySmall.fontSize);
      expect(style.height, bodySmall.height);
    });

    testWidgets('the sample heading sits as far under the search box as '
        'YOUR RATES does when it comes first', (tester) async {
      sampleRows = [paint('a', 52)];
      double gapUnderSearch(String heading) =>
          tester.getRect(find.text(heading)).top -
          tester
              .getRect(find.byKey(const Key('your_rates_search_field')))
              .bottom;

      await openSheet(tester);
      final yourRatesGap = gapUnderSearch(l10n.yourRatesName.toUpperCase());

      await typeQuery(tester, 'no saved rate matches this');
      final sampleGap = gapUnderSearch(
        l10n.materialLookupSampleHeading.toUpperCase(),
      );

      expect(sampleGap, yourRatesGap);
    });

    testWidgets('a picked sample rate is returned as a sample rate, and the '
        'button names its price', (tester) async {
      sampleRows = [paint('a', 52)];
      await openSheet(tester);

      await tester.ensureVisible(find.byKey(const Key('sample_rate_row_a')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sample_rate_row_a')));
      await tester.pumpAndSettle();
      expect(useButtonWidget(tester).label, r'Use $52.00 /l');
      await tester.tap(find.byKey(useButton));
      await tester.pumpAndSettle();

      expect(
        result,
        isA<MaterialLookupSampleRate>().having(
          (pick) => pick.row.id,
          'id',
          'a',
        ),
      );
    });

    testWidgets('picking a second sample rate moves the pick to it', (
      tester,
    ) async {
      sampleRows = [paint('a', 52), paint('b', 38)];
      await openSheet(tester);

      for (final id in ['a', 'b']) {
        final row = find.byKey(Key('sample_rate_row_$id'));
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await tester.tap(row);
        await tester.pumpAndSettle();
      }

      expect(useButtonWidget(tester).label, r'Use $38.00 /l');
    });

    testWidgets('a saved row and a sample row with the same id are two '
        'picks: picking the sample row unpicks the saved one', (tester) async {
      sampleRows = [paint('proclassic', 38)];
      await openSheet(tester);
      bool isPicked(String key) =>
          tester.widget<CoreListRow>(find.byKey(Key(key))).selected;

      await tester.tap(find.byKey(const Key('your_rate_row_proclassic')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('sample_rate_row_proclassic')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sample_rate_row_proclassic')));
      await tester.pumpAndSettle();

      expect(isPicked('your_rate_row_proclassic'), isFalse);
      expect(isPicked('sample_rate_row_proclassic'), isTrue);
      expect(useButtonWidget(tester).label, r'Use $38.00 /l');
      await tester.tap(find.byKey(useButton));
      await tester.pumpAndSettle();
      expect(result, isA<MaterialLookupSampleRate>());
    });

    testWidgets('the button names the picked row as it is shown now, after a '
        'search brings it back with a new price', (tester) async {
      sampleRows = [paint('a', 52)];
      await openSheet(tester);
      await tester.ensureVisible(find.byKey(const Key('sample_rate_row_a')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sample_rate_row_a')));
      await tester.pumpAndSettle();

      sampleRows = [paint('a', 60)];
      await typeQuery(tester, 'interior');
      await tester.tap(find.byKey(useButton));
      await tester.pumpAndSettle();

      expect(
        result,
        isA<MaterialLookupSampleRate>().having(
          (pick) => pick.row.rate.amount,
          'rate',
          60,
        ),
      );
    });

    testWidgets('a sample pick hidden by a search does not come back when the '
        'row shows again', (tester) async {
      sampleRows = [paint('a', 52)];
      await openSheet(tester);
      await tester.ensureVisible(find.byKey(const Key('sample_rate_row_a')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sample_rate_row_a')));
      await tester.pumpAndSettle();

      sampleRows = const [];
      await typeQuery(tester, 'drywall');
      sampleRows = [paint('a', 52)];
      await typeQuery(tester, 'interior paint');

      expect(useButtonWidget(tester).isDisabled, isTrue);
      expect(useButtonWidget(tester).label, l10n.materialLookupUseRateButton);
    });

    testWidgets('shows each price per the shared takeoff unit, with the '
        'footnote, when every row states its coverage', (tester) async {
      sampleRows = [paint('a', 52), paint('b', 38, coverage: 250)];
      await openSheet(tester);

      expect(
        find.descendant(
          of: footnote,
          matching: find.text(
            l10n.materialLookupPricePerUnitFootnote(
              l10n.unitSymbolSquareMeters,
            ),
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('sample_rate_row_a')),
          matching: find.textContaining(r'$0.13/sqm'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('sample_rate_row_b')),
          matching: find.textContaining(r'$0.15/sqm'),
        ),
        findsOneWidget,
      );
    });

    for (final (reason, rows) in [
      (
        'a row has no coverage',
        [paint('a', 52), paint('b', 38, coverage: null)],
      ),
      (
        'the rows mix takeoff units',
        [paint('a', 52), paint('b', 38, coverageUnit: Unit.meters)],
      ),
    ]) {
      testWidgets('shows neither the price per unit nor the footnote when '
          '$reason', (tester) async {
        sampleRows = rows;
        await openSheet(tester);

        expect(footnote, findsNothing);
        expect(find.textContaining('/sqm'), findsNothing);
        expect(find.textContaining('/m'), findsNothing);
      });
    }

    testWidgets('the price-per-unit footnote leaves 8 dp between its icon '
        'and its text', (tester) async {
      sampleRows = [paint('a', 52)];
      await openSheet(tester);

      final icon = tester.getRect(
        find.descendant(of: footnote, matching: find.byType(CoreIconWidget)),
      );
      final text = tester.getRect(
        find.descendant(of: footnote, matching: find.byType(Text)),
      );
      expect(text.left - icon.right, CoreSpacing.space2);
    });
  });
}
