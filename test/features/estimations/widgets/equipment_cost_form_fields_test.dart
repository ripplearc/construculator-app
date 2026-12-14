import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:construculator/features/estimation/data/data_source/interfaces/your_rate_refusal_data_source.dart';
import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/your_rates_repository.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/equipment_cost_form_bloc/equipment_cost_form_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/your_rates_bloc/your_rates_bloc.dart';
import 'package:construculator/features/estimation/presentation/widgets/choice_chip_toggle.dart';
import 'package:construculator/features/estimation/presentation/widgets/confirmation_dialog.dart';
import 'package:construculator/features/estimation/presentation/widgets/equipment_cost_form_fields.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_surface.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/company/domain/current_company_resolver.dart';
import 'package:construculator/libraries/formatting/display_formatter.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/models/your_rate_refusal_key.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/fake_your_rates_database.dart';
import '../../../utils/start_test_session.dart';
import '../helpers/cost_item_test_data_map_factory.dart';

void main() {
  late AppLocalizations l10n;
  late FakeSupabaseWrapper fakeSupabase;
  late FakeYourRatesDatabase database;

  setUpAll(() {
    CoreToast.disableTimers();
    l10n = lookupAppLocalizations(const Locale('en'));
    database = FakeYourRatesDatabase();
    fakeSupabase = FakeSupabaseWrapper(clock: FakeClockImpl());
    final bootstrap = FakeAppBootstrapFactory.create(
      supabaseWrapper: fakeSupabase,
    );
    Modular.init(EstimationModule(bootstrap));
    startTestSession();
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(database);
  });

  tearDownAll(() {
    Modular.dispose();
    CoreToast.enableTimers();
  });

  setUp(() {
    fakeSupabase.reset();
    fakeSupabase.setCurrentUser(
      FakeUser(id: 'user-1', createdAt: '2026-01-01T00:00:00.000Z'),
    );
    database.reset();
    // CurrentCompanyResolverImpl caches its result for the resolver's own
    // lifetime, which outlives a single test here (it's a lazy singleton
    // shared across this file's setUpAll'd Modular instance) — clear it so
    // each test starts from a fresh, un-resolved session.
    Modular.get<CurrentCompanyResolver>().clearCache();
    fakeSupabase.setRpcResponse(
      DatabaseConstants.getMyCompanyIdRpcFunction,
      'company-1',
    );
  });

  Widget makeWidget({
    bool fromCostFile = false,
    ValueChanged<double>? onTotalChanged,
    ValueChanged<bool>? onSaveEnabledChanged,
    String? estimateId,
    YourRateEntry? initialRateEntry,
    String? initialEquipmentName,
    ThemeData? theme,
  }) {
    return MaterialApp(
      theme: theme ?? CoreTheme.light(),
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: BlocProvider<EquipmentCostFormBloc>(
          create: (_) => Modular.get<EquipmentCostFormBloc>(),
          child: EquipmentCostFormFields(
            fromCostFile: fromCostFile,
            onTotalChanged: onTotalChanged,
            onSaveEnabledChanged: onSaveEnabledChanged,
            estimateId: estimateId,
            yourRatesBlocFactory: () => Modular.get<YourRatesBloc>(),
            clock: FakeClockImpl(),
            initialRateEntry: initialRateEntry,
            initialEquipmentName: initialEquipmentName,
          ),
        ),
      ),
    );
  }

  group('a name typed on the recents search', () {
    testWidgets('the typed name reaches the form bloc', (tester) async {
      await tester.pumpWidget(
        makeWidget(initialEquipmentName: 'mini excavator'),
      );
      await tester.pumpAndSettle();

      final bloc = BlocProvider.of<EquipmentCostFormBloc>(
        tester.element(find.byType(EquipmentCostFormFields)),
      );
      final state = bloc.state as EquipmentCostFormEditing;

      expect(state.data.equipmentType, 'mini excavator');
    });

    testWidgets('fills the equipment name and leaves the rate empty', (
      tester,
    ) async {
      await tester.pumpWidget(
        makeWidget(initialEquipmentName: 'mini excavator'),
      );
      await tester.pumpAndSettle();

      expect(find.text('mini excavator'), findsOneWidget);
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(const Key('rate_field')),
                matching: find.byType(EditableText),
              ),
            )
            .controller
            .text,
        isEmpty,
      );
    });

    testWidgets('is ignored when a saved rate is recalled', (tester) async {
      await tester.pumpWidget(
        makeWidget(
          initialEquipmentName: 'mini excavator',
          initialRateEntry: YourRateEntry(
            id: 'saved',
            companyId: 'company-1',
            itemName: 'Scissor lift',
            category: CostItemType.equipment,
            rate: const Money(amount: 145),
            equipmentMethod: EquipmentPricingMethod.day,
            savedAt: DateTime(2026, 1, 1),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('mini excavator'), findsNothing);
    });
  });

  Future<void> unfocusAll(WidgetTester tester) async {
    final focus = FocusManager.instance.primaryFocus;
    expect(focus, isNotNull);
    focus!.unfocus();
    await tester.pumpAndSettle();
  }

  RateStatus rateStatusOf(WidgetTester tester) {
    final bloc = BlocProvider.of<EquipmentCostFormBloc>(
      tester.element(find.byType(EquipmentCostFormFields)),
    );
    return (bloc.state as EquipmentCostFormEditing).data.rateStatus;
  }

  Future<void> expandDeliveryField(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('delivery_fee_row')));
    await tester.pump();
  }

  Future<void> collapseDeliveryField(
    WidgetTester tester,
    String rowText,
  ) async {
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('delivery_fee_row')),
        matching: find.text(rowText),
      ),
    );
  }

  Future<void> foldDeliveryField(WidgetTester tester) async {
    // Unfocus by tapping something else that doesn't itself steal semantics
    // we care about; the equipment name field is always present.
    await tester.tap(find.byKey(const Key('equipment_name_field')));
    await tester.pumpAndSettle();
  }

  // Stands in for tapping "Add to estimate", which lives outside this widget:
  // the bloc decides whether the submit needs the outsized-fee dialog.
  Future<void> triggerOutsizedFeeCheck(WidgetTester tester) async {
    final nameField = find.byKey(const Key('equipment_name_field'));
    if (tester
        .widget<CoreUnderlineTextField>(nameField)
        .controller!
        .text
        .isEmpty) {
      await tester.enterText(nameField, 'Excavator');
      await tester.pump();
    }
    BlocProvider.of<EquipmentCostFormBloc>(
      tester.element(find.byType(EquipmentCostFormFields)),
    ).add(const EquipmentCostSubmittedEvent(estimateId: 'estimate-1'));
    await tester.pumpAndSettle();
  }

  String deliveryRowText([double? fee]) {
    final value = fee == null
        ? l10n.equipmentDeliveryFeeUnsetText
        : DisplayFormatter.currency.format(fee);
    return '${l10n.equipmentDeliveryRowLabel} $value';
  }

  // Matches the compact header's Subtitle text (e.g. "$145.00 / day · your
  // default") shown once a rate is recalled from Your Rates (CA-1146,
  // Figma nodes 66337:158600/66337:159434).
  String recalledRateSubtitleText(
    double amount,
    EquipmentPricingMethod method,
  ) {
    final unit = method == EquipmentPricingMethod.day
        ? l10n.equipmentRecalledRateDayUnit
        : l10n.yourRatesJobSuffix;
    return l10n.equipmentRecalledRateSubtitle(
      DisplayFormatter.currency.format(amount),
      unit,
    );
  }

  Future<void> fillValidDayFields(WidgetTester tester) async {
    await tester.enterText(
      find.byKey(const Key('equipment_name_field')),
      'Backhoe',
    );
    await tester.pump();
    await tester.enterText(find.byKey(const Key('duration_field')), '2');
    await tester.pump();
    await tester.enterText(find.byKey(const Key('rate_field')), '150');
    await tester.pump();
  }

  group('EquipmentCostFormFields — manually mode', () {
    testWidgets('shows equipment name field', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('equipment_name_field')), findsOneWidget);
    });

    testWidgets('shows Day/Job toggle with Day selected by default', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('day_method_chip')), findsOneWidget);
      expect(find.byKey(const Key('job_method_chip')), findsOneWidget);
      expect(find.byKey(const Key('duration_field')), findsOneWidget);
      expect(find.byKey(const Key('rate_field')), findsOneWidget);
      expect(find.byKey(const Key('amount_field')), findsNothing);
    });

    testWidgets('hides unit price and quantity fields', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('unit_price_field')), findsNothing);
      expect(find.byKey(const Key('quantity_field')), findsNothing);
    });

    testWidgets('shows placeholder text on the empty name, duration and '
        'rate fields', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      expect(find.text(l10n.equipmentNamePlaceholder), findsOneWidget);
      expect(find.text(l10n.equipmentDurationPlaceholder), findsOneWidget);
      expect(find.text(l10n.equipmentRatePlaceholder), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows placeholder text on the empty amount field (Job)', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('job_method_chip')));
      await tester.pumpAndSettle();

      expect(find.text(l10n.equipmentAmountPlaceholder), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows the rate placeholder again after the typed rate, its '
        'status badge and its trailing link are cleared', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('rate_field')), '145');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.enterText(find.byKey(const Key('rate_field')), '');
      await tester.pumpAndSettle();
      expect(find.text(l10n.equipmentRatePlaceholder), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows a Basis label above the Day/Job toggle', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      expect(find.text(l10n.equipmentBasisLabel), findsOneWidget);
    });

    testWidgets('hides cost file field', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('cost_file_field')), findsNothing);
    });

    testWidgets('hides equipment type field', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('equipment_type_field')), findsNothing);
    });
  });

  group('EquipmentCostFormFields — days suffix position', () {
    Future<double> daysLeftAfterTyping(WidgetTester tester, String text) async {
      await tester.enterText(find.byKey(const Key('duration_field')), text);
      await tester.pumpAndSettle();
      return tester.getTopLeft(find.text('days')).dx;
    }

    testWidgets('days follows the typed number to the right and back to the '
        'left', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      final one = await daysLeftAfterTyping(tester, '4');
      final many = await daysLeftAfterTyping(tester, '4444444');
      final backToOne = await daysLeftAfterTyping(tester, '4');

      expect(many, greaterThan(one));
      expect(backToOne, one);
    });

    testWidgets('days is hidden while the duration field is empty', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      expect(find.text('days'), findsNothing);

      await tester.enterText(find.byKey(const Key('duration_field')), '4');
      await tester.pumpAndSettle();
      expect(find.text('days'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('duration_field')), '');
      await tester.pumpAndSettle();
      expect(find.text('days'), findsNothing);
    });

    testWidgets('tapping the empty duration row still focuses the field', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      final field = tester.getRect(find.byKey(const Key('duration_field')));
      await tester.tapAt(Offset(field.right - 8, field.center.dy - 2));
      await tester.pumpAndSettle();

      final focused = tester
          .widget<EditableText>(
            find.descendant(
              of: find.byKey(const Key('duration_field')),
              matching: find.byType(EditableText),
            ),
          )
          .focusNode
          .hasFocus;
      expect(focused, isTrue);
    });

    testWidgets('a very long duration keeps days inside the row without '
        'overflowing', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await daysLeftAfterTyping(tester, '1234567890' * 3);

      expect(tester.takeException(), isNull);
      expect(
        tester.getTopRight(find.text('days')).dx,
        lessThanOrEqualTo(tester.view.physicalSize.width),
      );
    });
  });

  group('EquipmentCostFormFields — Day/Job toggle', () {
    for (final (themeName, theme) in [
      ('light', CoreTheme.light()),
      ('dark', CoreTheme.dark()),
    ]) {
      for (final (chipName, chipKey) in [
        ('Day', const Key('day_method_chip')),
        ('Job', const Key('job_method_chip')),
      ]) {
        testWidgets('in $themeName theme, holding a finger on $chipName draws '
            'the tap splash over the chip fill, clipped to the pill', (
          tester,
        ) async {
          await tester.pumpWidget(makeWidget(theme: theme));
          await tester.pumpAndSettle();
          final chip = find.byKey(chipKey);
          final label = find.descendant(of: chip, matching: find.byType(Text));
          final fill = chipName == 'Day'
              ? theme.coreColors.backgroundBlueLight
              : sheetSurface(tester.element(label));
          final border = chipName == 'Day'
              ? theme.coreColors.textLink
              : theme.coreColors.lineMid;
          final ink = Material.of(tester.element(label)) as RenderBox;
          expect(ink, isNot(paints..clipPath()));

          final gesture = await tester.startGesture(tester.getCenter(chip));
          await tester.pump();

          expect(
            tester.getCenter(chip),
            ink.localToGlobal(ink.size.center(Offset.zero)),
          );
          expect(
            ink,
            paints
              ..rrect(color: fill)
              ..drrect(color: border)
              ..clipPath()
              ..rect(rect: Offset.zero & ink.size),
          );
          await gesture.up();
          await tester.pumpAndSettle();
        });
      }
    }

    testWidgets('a press on Job dragged off the chip before lifting keeps '
        'Day selected', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      final job = find.byKey(const Key('job_method_chip'));

      final gesture = await tester.startGesture(tester.getCenter(job));
      await tester.pump();
      await gesture.moveBy(const Offset(0, 200));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('duration_field')), findsOneWidget);
      expect(find.byKey(const Key('amount_field')), findsNothing);
    });

    testWidgets('tapping Job swaps duration+rate for a single amount field', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('job_method_chip')));
      await tester.pump();

      expect(find.byKey(const Key('duration_field')), findsNothing);
      expect(find.byKey(const Key('rate_field')), findsNothing);
      expect(find.byKey(const Key('amount_field')), findsOneWidget);
    });

    testWidgets('chips follow a method change that does not come from a tap', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      final bloc = BlocProvider.of<EquipmentCostFormBloc>(
        tester.element(find.byType(EquipmentCostFormFields)),
      );

      bloc.add(const EquipmentMethodSwitchedEvent(EquipmentPricingMethod.job));
      await tester.pump();

      expect(
        tester
            .widget<ChoiceChipToggle>(find.byKey(const Key('job_method_chip')))
            .selected
            .value,
        isTrue,
      );
      expect(
        tester
            .widget<ChoiceChipToggle>(find.byKey(const Key('day_method_chip')))
            .selected
            .value,
        isFalse,
      );
    });

    testWidgets('tapping Day after Job restores duration+rate fields', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('job_method_chip')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('day_method_chip')));
      await tester.pump();

      expect(find.byKey(const Key('duration_field')), findsOneWidget);
      expect(find.byKey(const Key('rate_field')), findsOneWidget);
      expect(find.byKey(const Key('amount_field')), findsNothing);
    });

    testWidgets('switching method preserves the equipment name field value', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        'Backhoe',
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('job_method_chip')));
      await tester.pump();

      expect(find.text('Backhoe'), findsOneWidget);
    });

    testWidgets('re-tapping the already-active Day chip is a no-op', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('day_method_chip')));
      await tester.pump();

      expect(find.byKey(const Key('duration_field')), findsOneWidget);
      expect(find.byKey(const Key('rate_field')), findsOneWidget);
      expect(find.byKey(const Key('amount_field')), findsNothing);
      expect(
        tester.widget<ChoiceChipToggle>(
          find.byKey(const Key('day_method_chip')),
        ),
        isA<ChoiceChipToggle>().having(
          (c) => c.selected.value,
          'selected',
          true,
        ),
      );
      expect(
        tester.widget<ChoiceChipToggle>(
          find.byKey(const Key('job_method_chip')),
        ),
        isA<ChoiceChipToggle>().having(
          (c) => c.selected.value,
          'selected',
          false,
        ),
      );
    });

    testWidgets('re-tapping the already-active Job chip is a no-op', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('job_method_chip')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('job_method_chip')));
      await tester.pump();

      expect(find.byKey(const Key('amount_field')), findsOneWidget);
      expect(
        tester.widget<ChoiceChipToggle>(
          find.byKey(const Key('job_method_chip')),
        ),
        isA<ChoiceChipToggle>().having(
          (c) => c.selected.value,
          'selected',
          true,
        ),
      );
      expect(
        tester.widget<ChoiceChipToggle>(
          find.byKey(const Key('day_method_chip')),
        ),
        isA<ChoiceChipToggle>().having(
          (c) => c.selected.value,
          'selected',
          false,
        ),
      );
    });

    testWidgets(
      'switching to Job and back to Day preserves the previously entered duration/rate',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(const Key('duration_field')), '3');
        await tester.pump();
        await tester.enterText(find.byKey(const Key('rate_field')), '75');
        await tester.pump();

        await tester.tap(find.byKey(const Key('job_method_chip')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('day_method_chip')));
        await tester.pump();

        expect(find.text('3'), findsOneWidget);
        expect(find.text('75'), findsOneWidget);
      },
    );
  });

  group('EquipmentCostFormFields — no errors on untouched fields', () {
    testWidgets('tapping Job on a fresh form shows no error text', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('job_method_chip')));
      await tester.pumpAndSettle();

      final nameField = tester.widget<CoreUnderlineTextField>(
        find.byKey(const Key('equipment_name_field')),
      );
      expect(nameField.errorText, isNull);
      expect(find.text(l10n.equipmentAmountOutOfRangeError), findsNothing);
    });

    testWidgets(
      'typing only a name in Day mode shows no Duration or Rate error',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('equipment_name_field')),
          'Backhoe',
        );
        await tester.pumpAndSettle();

        expect(find.text(l10n.equipmentDurationNotPositiveError), findsNothing);
        expect(find.text(l10n.equipmentRateOutOfRangeError), findsNothing);
      },
    );
  });

  group('EquipmentCostFormFields — equipment name field', () {
    // The equipment name field never carries an error list at all (no
    // required-field error exists for it; the disabled Add button names what
    // is missing instead). This guards against that wiring being re-added.
    testWidgets('never carries an error list, regardless of content', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        'Backhoe',
      );
      await tester.pump();
      expect(
        tester
            .widget<CoreUnderlineTextField>(
              find.byKey(const Key('equipment_name_field')),
            )
            .errorText,
        isNull,
      );

      await tester.enterText(find.byKey(const Key('equipment_name_field')), '');
      await tester.pump();
      expect(
        tester
            .widget<CoreUnderlineTextField>(
              find.byKey(const Key('equipment_name_field')),
            )
            .errorText,
        isNull,
      );
    });
  });

  group('EquipmentCostFormFields — Day validation errors', () {
    testWidgets('shows no duration error while the user is still typing', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('duration_field')), '0');
      await tester.pump();

      expect(find.text(l10n.equipmentDurationNotPositiveError), findsNothing);
    });

    testWidgets('shows the duration error when the field loses focus with 0', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('duration_field')), '0');
      await tester.pump();
      await unfocusAll(tester);

      expect(find.text(l10n.equipmentDurationNotPositiveError), findsOneWidget);
    });

    testWidgets(
      'keeps the duration error after switching to Job and back to Day',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('duration_field')), '0');
        await tester.pump();
        await unfocusAll(tester);

        await tester.tap(find.byKey(const Key('job_method_chip')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('day_method_chip')));
        await tester.pumpAndSettle();

        expect(
          find.text(l10n.equipmentDurationNotPositiveError),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'shows no duration error when Job removes the focused field and Day brings it back',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('duration_field')), '0');
        await tester.pump();

        await tester.tap(find.byKey(const Key('job_method_chip')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('day_method_chip')));
        await tester.pumpAndSettle();

        expect(find.text(l10n.equipmentDurationNotPositiveError), findsNothing);
      },
    );

    testWidgets(
      'shows the half-day error when the field loses focus with 1.3',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(const Key('duration_field')), '1.3');
        await tester.pump();
        await unfocusAll(tester);

        expect(
          find.text(l10n.equipmentDurationNotHalfDayError),
          findsOneWidget,
        );
        expect(find.text(l10n.equipmentDurationNotPositiveError), findsNothing);
      },
    );

    testWidgets(
      'shows the too-large error when the field loses focus above the limit',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('duration_field')),
          '100000000',
        );
        await tester.pump();
        await unfocusAll(tester);

        expect(find.text(l10n.equipmentDurationTooLargeError), findsOneWidget);
      },
    );

    testWidgets('turns the Duration label red once the error shows', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      final colors = AppColorsExtension.of(
        tester.element(find.byKey(const Key('duration_field'))),
      );
      Color? labelColor() => tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const Key('duration_field')),
              matching: find.text(l10n.equipmentDurationLabel),
            ),
          )
          .style!
          .color;

      expect(labelColor(), colors.textBody);

      await tester.enterText(find.byKey(const Key('duration_field')), '0');
      await tester.pump();
      expect(labelColor(), colors.textBody);

      await unfocusAll(tester);

      expect(labelColor(), colors.textError);
    });

    testWidgets(
      'after the first blur the error follows every key and goes away as soon '
      'as the value is valid',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(const Key('duration_field')), '0');
        await tester.pump();
        await unfocusAll(tester);
        expect(
          find.text(l10n.equipmentDurationNotPositiveError),
          findsOneWidget,
        );

        await tester.enterText(find.byKey(const Key('duration_field')), '1.3');
        await tester.pump();
        expect(
          find.text(l10n.equipmentDurationNotHalfDayError),
          findsOneWidget,
        );

        await tester.enterText(find.byKey(const Key('duration_field')), '2');
        await tester.pump();
        expect(find.text(l10n.equipmentDurationNotHalfDayError), findsNothing);
        expect(find.text(l10n.equipmentDurationNotPositiveError), findsNothing);
      },
    );

    testWidgets('never shows an error for an empty field', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('duration_field')), '0');
      await tester.pump();
      await unfocusAll(tester);
      await tester.enterText(find.byKey(const Key('duration_field')), '');
      await tester.pump();

      expect(find.text(l10n.equipmentDurationNotPositiveError), findsNothing);
    });

    testWidgets(
      'shows the rate out-of-range error when the field loses focus above the bound',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(const Key('rate_field')), '1000000');
        await tester.pump();
        expect(find.text(l10n.equipmentRateOutOfRangeError), findsNothing);

        await unfocusAll(tester);

        expect(find.text(l10n.equipmentRateOutOfRangeError), findsOneWidget);
      },
    );
  });

  group('EquipmentCostFormFields — Job validation errors', () {
    testWidgets(
      'shows the amount out-of-range error when the field loses focus above the bound',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('job_method_chip')));
        await tester.pump();

        await tester.enterText(
          find.byKey(const Key('amount_field')),
          '1000000',
        );
        await tester.pump();
        expect(find.text(l10n.equipmentAmountOutOfRangeError), findsNothing);

        await unfocusAll(tester);

        expect(find.text(l10n.equipmentAmountOutOfRangeError), findsOneWidget);
      },
    );

    testWidgets('clears the amount error as soon as a valid amount is typed', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('job_method_chip')));
      await tester.pump();

      await tester.enterText(find.byKey(const Key('amount_field')), '1000000');
      await tester.pump();
      await unfocusAll(tester);
      expect(find.text(l10n.equipmentAmountOutOfRangeError), findsOneWidget);

      await tester.enterText(find.byKey(const Key('amount_field')), '500');
      await tester.pump();

      expect(find.text(l10n.equipmentAmountOutOfRangeError), findsNothing);
    });
  });

  group('EquipmentCostFormFields — from cost file mode', () {
    testWidgets('shows cost file dropdown placeholder', (tester) async {
      await tester.pumpWidget(makeWidget(fromCostFile: true));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('cost_file_field')), findsOneWidget);
    });

    testWidgets('shows equipment type dropdown placeholder', (tester) async {
      await tester.pumpWidget(makeWidget(fromCostFile: true));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('equipment_type_field')), findsOneWidget);
    });

    testWidgets('shows quantity field', (tester) async {
      await tester.pumpWidget(makeWidget(fromCostFile: true));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('quantity_field')), findsOneWidget);
    });

    testWidgets('hides equipment name field', (tester) async {
      await tester.pumpWidget(makeWidget(fromCostFile: true));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('equipment_name_field')), findsNothing);
    });

    testWidgets('hides Day/Job toggle', (tester) async {
      await tester.pumpWidget(makeWidget(fromCostFile: true));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('day_method_chip')), findsNothing);
      expect(find.byKey(const Key('job_method_chip')), findsNothing);
    });
  });

  group('EquipmentCostFormFields — save enabled', () {
    testWidgets('calls onSaveEnabledChanged(false) initially', (tester) async {
      bool? captured;
      await tester.pumpWidget(
        makeWidget(onSaveEnabledChanged: (v) => captured = v),
      );
      await tester.pumpAndSettle();

      expect(captured, isNull);
    });

    testWidgets('stays disabled when only the equipment name is filled (Day)', (
      tester,
    ) async {
      bool? captured;
      await tester.pumpWidget(
        makeWidget(onSaveEnabledChanged: (v) => captured = v),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        'Backhoe',
      );
      await tester.pump();

      expect(captured, isFalse);
    });

    testWidgets(
      'becomes enabled once name, duration, and rate are all valid (Day)',
      (tester) async {
        bool? captured;
        await tester.pumpWidget(
          makeWidget(onSaveEnabledChanged: (v) => captured = v),
        );
        await tester.pumpAndSettle();

        await fillValidDayFields(tester);

        expect(captured, isTrue);
      },
    );

    testWidgets('becomes enabled once name and amount are valid (Job)', (
      tester,
    ) async {
      bool? captured;
      await tester.pumpWidget(
        makeWidget(onSaveEnabledChanged: (v) => captured = v),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('job_method_chip')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        'Backhoe',
      );
      await tester.pump();
      await tester.enterText(find.byKey(const Key('amount_field')), '500');
      await tester.pump();

      expect(captured, isTrue);
    });

    testWidgets(
      'becomes disabled again after switching from a valid Day form to Job with no amount',
      (tester) async {
        bool? captured;
        await tester.pumpWidget(
          makeWidget(onSaveEnabledChanged: (v) => captured = v),
        );
        await tester.pumpAndSettle();

        await fillValidDayFields(tester);
        expect(captured, isTrue);

        await tester.tap(find.byKey(const Key('job_method_chip')));
        await tester.pump();

        expect(captured, isFalse);
      },
    );

    testWidgets('does not call onSaveEnabledChanged in from cost file mode', (
      tester,
    ) async {
      bool? captured;
      await tester.pumpWidget(
        makeWidget(
          fromCostFile: true,
          onSaveEnabledChanged: (v) => captured = v,
        ),
      );
      await tester.pumpAndSettle();

      expect(captured, isNull);
    });

    testWidgets(
      'calls onSaveEnabledChanged(false) when switching to from cost file mode after filling a valid Day form',
      (tester) async {
        bool? captured;
        await tester.pumpWidget(
          makeWidget(onSaveEnabledChanged: (v) => captured = v),
        );
        await tester.pumpAndSettle();

        await fillValidDayFields(tester);
        expect(captured, isTrue);

        await tester.pumpWidget(
          makeWidget(
            fromCostFile: true,
            onSaveEnabledChanged: (v) => captured = v,
          ),
        );
        await tester.pump();

        expect(captured, isFalse);
      },
    );
  });

  group('EquipmentCostFormFields — real-time total', () {
    testWidgets('calls onTotalChanged with duration × rate under Day', (
      tester,
    ) async {
      double? capturedTotal;
      await tester.pumpWidget(
        makeWidget(onTotalChanged: (total) => capturedTotal = total),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('duration_field')), '3');
      await tester.pump();
      await tester.enterText(find.byKey(const Key('rate_field')), '200');
      await tester.pump();

      expect(capturedTotal, 600.0);
    });

    testWidgets('calls onTotalChanged with the amount under Job', (
      tester,
    ) async {
      double? capturedTotal;
      await tester.pumpWidget(
        makeWidget(onTotalChanged: (total) => capturedTotal = total),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('job_method_chip')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('amount_field')), '750');
      await tester.pump();

      expect(capturedTotal, 750.0);
    });

    testWidgets(
      'resets total to 0 immediately when switching from Day to Job',
      (tester) async {
        double? capturedTotal;
        await tester.pumpWidget(
          makeWidget(onTotalChanged: (total) => capturedTotal = total),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(const Key('duration_field')), '3');
        await tester.pump();
        await tester.enterText(find.byKey(const Key('rate_field')), '200');
        await tester.pump();
        expect(capturedTotal, 600.0);

        await tester.tap(find.byKey(const Key('job_method_chip')));
        await tester.pump();

        expect(capturedTotal, 0.0);
      },
    );

    testWidgets(
      'calls onTotalChanged with 0 (not the raw product) when duration is '
      'not a half-day step',
      (tester) async {
        double? capturedTotal;
        await tester.pumpWidget(
          makeWidget(onTotalChanged: (total) => capturedTotal = total),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(const Key('duration_field')), '3');
        await tester.pump();
        await tester.enterText(find.byKey(const Key('rate_field')), '200');
        await tester.pump();
        expect(capturedTotal, 600.0);

        await tester.enterText(find.byKey(const Key('duration_field')), '1.3');
        await tester.pump();

        expect(capturedTotal, 0.0);
      },
    );

    testWidgets(
      'calls onTotalChanged with 0 (not a negative product) when the rate '
      'is out of range',
      (tester) async {
        double? capturedTotal;
        await tester.pumpWidget(
          makeWidget(onTotalChanged: (total) => capturedTotal = total),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(const Key('duration_field')), '3');
        await tester.pump();
        await tester.enterText(find.byKey(const Key('rate_field')), '-200');
        await tester.pump();

        expect(capturedTotal, 0.0);
      },
    );

    testWidgets('calls onTotalChanged with 0 when duration is empty', (
      tester,
    ) async {
      double? capturedTotal;
      await tester.pumpWidget(
        makeWidget(onTotalChanged: (total) => capturedTotal = total),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('rate_field')), '200');
      await tester.pump();

      expect(capturedTotal, 0.0);
    });

    testWidgets('calls onTotalChanged with 0 in fromCostFile mode', (
      tester,
    ) async {
      double? capturedTotal;
      await tester.pumpWidget(
        makeWidget(
          fromCostFile: true,
          onTotalChanged: (total) => capturedTotal = total,
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('quantity_field')), '5');
      await tester.pump();

      expect(capturedTotal, 0.0);
    });

    testWidgets(
      'resets total to 0 when fromCostFile flips on a mounted widget',
      (tester) async {
        double? capturedTotal;
        await tester.pumpWidget(
          makeWidget(onTotalChanged: (total) => capturedTotal = total),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(const Key('duration_field')), '3');
        await tester.pump();
        await tester.enterText(find.byKey(const Key('rate_field')), '200');
        await tester.pump();

        await tester.pumpWidget(
          makeWidget(
            fromCostFile: true,
            onTotalChanged: (total) => capturedTotal = total,
          ),
        );
        await tester.pump();

        expect(capturedTotal, 0.0);
      },
    );
  });

  group('EquipmentCostFormFields — delivery fee row display states', () {
    testWidgets('shows a dash when no delivery fee has been entered', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      expect(find.text(deliveryRowText()), findsOneWidget);
    });

    testWidgets('formats to two decimals once folded', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      await fillValidDayFields(
        tester,
      ); // base cost 300, well above the fee below

      await expandDeliveryField(tester);
      await tester.enterText(find.byKey(const Key('delivery_fee_field')), '85');
      await tester.pump();
      await foldDeliveryField(tester);

      expect(find.text(deliveryRowText(85)), findsOneWidget);
    });

    testWidgets('typed 0 folds to a distinct \$0.00, never a dash', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await expandDeliveryField(tester);
      await tester.enterText(find.byKey(const Key('delivery_fee_field')), '0');
      await tester.pump();
      await foldDeliveryField(tester);

      expect(find.text(deliveryRowText(0)), findsOneWidget);
      expect(find.text(deliveryRowText()), findsNothing);
    });

    testWidgets('shows raw typed digits in the field while open, unformatted', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await expandDeliveryField(tester);
      await tester.enterText(find.byKey(const Key('delivery_fee_field')), '85');
      await tester.pump();

      expect(find.text('85'), findsOneWidget);
      expect(find.text('\$85.00'), findsNothing);
      expect(
        find.text('${l10n.equipmentDeliveryRowLabel} \$85'),
        findsOneWidget,
      );
      expect(
        find.text('${l10n.equipmentDeliveryRowLabel} \$85.00'),
        findsNothing,
      );
    });
  });

  group('EquipmentCostFormFields — delivery fee never colors the field', () {
    // Per the storyboard: "Every digit is accepted. The app asks about a
    // large amount on Add to estimate, and never refuses a keypress or
    // colours the field." Range validity is enforced by the bloc (gates
    // Save/Submit, see equipment_cost_form_bloc_test.dart), not by a red
    // field error here.
    testWidgets(
      'an out-of-range delivery fee never shows a red field error, even '
      'once folded',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await expandDeliveryField(tester);
        await tester.enterText(
          find.byKey(const Key('delivery_fee_field')),
          '5000000',
        );
        await tester.pump();
        await foldDeliveryField(tester);

        expect(
          tester
              .widget<CoreUnderlineTextField>(
                find.byKey(const Key('delivery_fee_field')),
              )
              .errorText,
          isNull,
        );
      },
    );

    testWidgets(
      'a delivery fee of exactly 0 never shows a red field error, since '
      "it's a distinct, valid confirmed-free value",
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await expandDeliveryField(tester);
        await tester.enterText(
          find.byKey(const Key('delivery_fee_field')),
          '0',
        );
        await tester.pump();
        await foldDeliveryField(tester);

        expect(
          tester
              .widget<CoreUnderlineTextField>(
                find.byKey(const Key('delivery_fee_field')),
              )
              .errorText,
          isNull,
        );
      },
    );
  });

  group('EquipmentCostFormFields — delivery fee has no status', () {
    testWidgets(
      'a typed fee shows no badge or Confirm link once folded, per the '
      'storyboard: a typed fee is final immediately',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await fillValidDayFields(
          tester,
        ); // base cost 300, well above the fee below

        await expandDeliveryField(tester);
        await tester.enterText(
          find.byKey(const Key('delivery_fee_field')),
          '85',
        );
        await tester.pump();
        await foldDeliveryField(tester);

        expect(
          find.byKey(const Key('delivery_fee_estimated_badge')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('delivery_fee_confirm_link')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'a typed \$0.00 fee also shows no badge or link, per the storyboard: '
      'a confirmed-free fee has no tag',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await expandDeliveryField(tester);
        await tester.enterText(
          find.byKey(const Key('delivery_fee_field')),
          '0',
        );
        await tester.pump();
        await foldDeliveryField(tester);

        expect(
          find.byKey(const Key('delivery_fee_estimated_badge')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('delivery_fee_confirm_link')),
          findsNothing,
        );
      },
    );

    testWidgets('shows no badge when unset', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('delivery_fee_estimated_badge')),
        findsNothing,
      );
    });
  });

  group('EquipmentCostFormFields — outsized delivery-fee dialog', () {
    testWidgets(
      'does not open on delivery-field focus loss, even for an outsized fee',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(const Key('duration_field')), '4');
        await tester.pump();
        await tester.enterText(find.byKey(const Key('rate_field')), '145');
        await tester.pump();

        await expandDeliveryField(tester);
        await tester.enterText(
          find.byKey(const Key('delivery_fee_field')),
          '8500',
        );
        await tester.pump();
        await foldDeliveryField(tester);

        // Folding the field alone must not trigger the dialog — only the
        // "Add to estimate" hook (stood in for by triggerOutsizedFeeCheck
        // in the tests below) does, per the fix to S1.
        expect(
          find.byKey(const Key('outsized_fee_dialog_title')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'opens when the delivery fee exceeds the Day base cost (duration × rate)',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(const Key('duration_field')), '4');
        await tester.pump();
        await tester.enterText(find.byKey(const Key('rate_field')), '145');
        await tester.pump();

        await expandDeliveryField(tester);
        await tester.enterText(
          find.byKey(const Key('delivery_fee_field')),
          '8500',
        );
        await tester.pump();
        await foldDeliveryField(tester);
        await triggerOutsizedFeeCheck(tester);

        expect(
          find.byKey(const Key('outsized_fee_dialog_title')),
          findsOneWidget,
        );
      },
    );

    testWidgets('opens when the delivery fee exceeds the Job amount', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('job_method_chip')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('amount_field')), '500');
      await tester.pump();

      await expandDeliveryField(tester);
      await tester.enterText(
        find.byKey(const Key('delivery_fee_field')),
        '600',
      );
      await tester.pump();
      await foldDeliveryField(tester);
      await triggerOutsizedFeeCheck(tester);

      expect(
        find.byKey(const Key('outsized_fee_dialog_title')),
        findsOneWidget,
      );
    });

    testWidgets('does not open when the fee is at or below the base cost', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('duration_field')), '4');
      await tester.pump();
      await tester.enterText(find.byKey(const Key('rate_field')), '145');
      await tester.pump();

      await expandDeliveryField(tester);
      await tester.enterText(
        find.byKey(const Key('delivery_fee_field')),
        '580',
      );
      await tester.pump();
      await foldDeliveryField(tester);
      await triggerOutsizedFeeCheck(tester);

      expect(find.byKey(const Key('outsized_fee_dialog_title')), findsNothing);
    });

    testWidgets(
      'does not open when duration/rate are not entered yet (base cost is 0)',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        // Duration/rate are left empty; entering the delivery fee first
        // must not compare it against an unset $0 base cost.
        await expandDeliveryField(tester);
        await tester.enterText(
          find.byKey(const Key('delivery_fee_field')),
          '5',
        );
        await tester.pump();
        await foldDeliveryField(tester);
        await triggerOutsizedFeeCheck(tester);

        expect(
          find.byKey(const Key('outsized_fee_dialog_title')),
          findsNothing,
        );
      },
    );

    testWidgets('names the duration and equipment in the Day-priced body', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        'excavator',
      );
      await tester.pump();
      await tester.enterText(find.byKey(const Key('duration_field')), '4');
      await tester.pump();
      await tester.enterText(find.byKey(const Key('rate_field')), '145');
      await tester.pump();

      await expandDeliveryField(tester);
      await tester.enterText(
        find.byKey(const Key('delivery_fee_field')),
        '8500',
      );
      await tester.pump();
      await foldDeliveryField(tester);
      await triggerOutsizedFeeCheck(tester);

      expect(
        find.text(
          l10n.equipmentDeliveryFeeOutsizedDialogBodyDay(
            DisplayFormatter.currency.format(8500),
            DisplayFormatter.currency.format(580),
            l10n.equipmentDeliveryFeeOutsizedDialogDurationDays('4'),
            'excavator',
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('says "one day", not "one days", for a one-day duration', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        'excavator',
      );
      await tester.pump();
      await tester.enterText(find.byKey(const Key('duration_field')), '1');
      await tester.pump();
      await tester.enterText(find.byKey(const Key('rate_field')), '145');
      await tester.pump();

      await expandDeliveryField(tester);
      await tester.enterText(
        find.byKey(const Key('delivery_fee_field')),
        '500',
      );
      await tester.pump();
      await foldDeliveryField(tester);
      await triggerOutsizedFeeCheck(tester);

      expect(
        find.text(
          l10n.equipmentDeliveryFeeOutsizedDialogBodyDay(
            DisplayFormatter.currency.format(500),
            DisplayFormatter.currency.format(145),
            l10n.equipmentDeliveryFeeOutsizedDialogOneDay,
            'excavator',
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('omits the time period from the Job-priced body', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('job_method_chip')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('amount_field')), '500');
      await tester.pump();

      await expandDeliveryField(tester);
      await tester.enterText(
        find.byKey(const Key('delivery_fee_field')),
        '600',
      );
      await tester.pump();
      await foldDeliveryField(tester);
      await triggerOutsizedFeeCheck(tester);

      expect(
        find.text(
          l10n.equipmentDeliveryFeeOutsizedDialogBody(
            DisplayFormatter.currency.format(600),
            DisplayFormatter.currency.format(500),
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('"Go back" dismisses the dialog and preserves the typed fee', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('duration_field')), '4');
      await tester.pump();
      await tester.enterText(find.byKey(const Key('rate_field')), '145');
      await tester.pump();

      await expandDeliveryField(tester);
      await tester.enterText(
        find.byKey(const Key('delivery_fee_field')),
        '8500',
      );
      await tester.pump();
      await foldDeliveryField(tester);
      await triggerOutsizedFeeCheck(tester);

      await tester.tap(
        find.byKey(const Key('outsized_fee_dialog_go_back_button')),
      );
      await tester.pumpAndSettle();
      // The focus/selection request runs in the microtask continuation
      // after the dialog's own pop future resolves — pumpAndSettle already
      // flushes this, but one more explicit pump removes any doubt.
      await tester.pump();

      expect(find.byKey(const Key('outsized_fee_dialog_title')), findsNothing);
      expect(
        find.text('${l10n.equipmentDeliveryRowLabel} \$8500'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextField, '8500'), findsOneWidget);
      // Per the storyboard ("the fee is selected and the pad is up"), focus
      // returns to the field with its value selected, ready to retype.
      final field = tester.widget<TextField>(
        find.widgetWithText(TextField, '8500'),
      );
      expect(field.focusNode!.hasFocus, isTrue);
      expect(
        field.controller!.selection,
        const TextSelection(baseOffset: 0, extentOffset: 4),
      );
    });

    testWidgets('"Go back" opens a folded Delivery panel and selects the fee', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('duration_field')), '4');
      await tester.pump();
      await tester.enterText(find.byKey(const Key('rate_field')), '145');
      await tester.pump();

      await expandDeliveryField(tester);
      await tester.enterText(
        find.byKey(const Key('delivery_fee_field')),
        '8500',
      );
      await tester.pump();
      await collapseDeliveryField(
        tester,
        '${l10n.equipmentDeliveryRowLabel} \$8500',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('delivery_fee_field')), findsNothing);
      await triggerOutsizedFeeCheck(tester);

      await tester.tap(
        find.byKey(const Key('outsized_fee_dialog_go_back_button')),
      );
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(
        find.widgetWithText(TextField, '8500'),
      );
      expect(field.focusNode!.hasFocus, isTrue);
      expect(
        field.controller!.selection,
        const TextSelection(baseOffset: 0, extentOffset: 4),
      );
    });

    testWidgets(
      'tapping outside the dialog behaves like "Go back": preserves the fee',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(const Key('duration_field')), '4');
        await tester.pump();
        await tester.enterText(find.byKey(const Key('rate_field')), '145');
        await tester.pump();

        await expandDeliveryField(tester);
        await tester.enterText(
          find.byKey(const Key('delivery_fee_field')),
          '8500',
        );
        await tester.pump();
        await foldDeliveryField(tester);
        await triggerOutsizedFeeCheck(tester);

        // Tap the barrier, well outside the dialog's own 340-wide card.
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('outsized_fee_dialog_title')),
          findsNothing,
        );
        expect(
          find.text('${l10n.equipmentDeliveryRowLabel} \$8500'),
          findsOneWidget,
        );
      },
    );

    testWidgets('"Add it" closes the dialog and keeps the fee as entered', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget(estimateId: 'estimate-1'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('duration_field')), '4');
      await tester.pump();
      await tester.enterText(find.byKey(const Key('rate_field')), '145');
      await tester.pump();

      await expandDeliveryField(tester);
      await tester.enterText(
        find.byKey(const Key('delivery_fee_field')),
        '8500',
      );
      await tester.pump();
      await foldDeliveryField(tester);
      await triggerOutsizedFeeCheck(tester);

      await tester.tap(
        find.byKey(const Key('outsized_fee_dialog_add_it_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('outsized_fee_dialog_title')), findsNothing);
      expect(find.text(deliveryRowText(8500)), findsOneWidget);
    });
  });

  group('EquipmentCostFormFields — delivery fee in the total', () {
    testWidgets('adds the delivery fee to the Day total after the base cost', (
      tester,
    ) async {
      double? capturedTotal;
      await tester.pumpWidget(
        makeWidget(onTotalChanged: (total) => capturedTotal = total),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('duration_field')), '2');
      await tester.pump();
      await tester.enterText(find.byKey(const Key('rate_field')), '200');
      await tester.pump();

      await expandDeliveryField(tester);
      await tester.enterText(find.byKey(const Key('delivery_fee_field')), '50');
      await tester.pump();

      expect(capturedTotal, 450.0);
    });

    testWidgets('adds the delivery fee to the Job total', (tester) async {
      double? capturedTotal;
      await tester.pumpWidget(
        makeWidget(onTotalChanged: (total) => capturedTotal = total),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('job_method_chip')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('amount_field')), '750');
      await tester.pump();

      await expandDeliveryField(tester);
      await tester.enterText(find.byKey(const Key('delivery_fee_field')), '25');
      await tester.pump();

      expect(capturedTotal, 775.0);
    });

    testWidgets('a delivery fee above the accepted bound is left out of the '
        'total', (tester) async {
      double? capturedTotal;
      await tester.pumpWidget(
        makeWidget(onTotalChanged: (total) => capturedTotal = total),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('duration_field')), '2');
      await tester.pump();
      await tester.enterText(find.byKey(const Key('rate_field')), '200');
      await tester.pump();
      await expandDeliveryField(tester);
      await tester.enterText(
        find.byKey(const Key('delivery_fee_field')),
        '5000000',
      );
      await tester.pump();

      expect(capturedTotal, 400.0);
    });

    group('delivery fee limit', () {
      Finder deliveryField() => find.byKey(const Key('delivery_fee_field'));
      Finder limitHint() => find.byKey(const Key('delivery_fee_limit_hint'));

      String typedDelivery(WidgetTester tester) => tester
          .widget<TextField>(
            find.descendant(
              of: deliveryField(),
              matching: find.byType(TextField),
            ),
          )
          .controller!
          .text;

      testWidgets('refuses a digit that would go above the largest fee and '
          'says why', (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await expandDeliveryField(tester);
        await tester.enterText(deliveryField(), '999999.99');
        await tester.pump();
        expect(limitHint(), findsNothing);

        await tester.enterText(deliveryField(), '9999999.99');
        await tester.pump();

        expect(typedDelivery(tester), '999999.99');
        expect(
          find.text('The largest delivery fee is \$999,999.99.'),
          findsOneWidget,
        );
      });

      testWidgets('refuses a third decimal and says why', (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await expandDeliveryField(tester);
        await tester.enterText(deliveryField(), '85.50');
        await tester.pump();
        expect(limitHint(), findsNothing);

        await tester.enterText(deliveryField(), '85.505');
        await tester.pump();

        expect(typedDelivery(tester), '85.50');
        expect(
          find.text('The largest delivery fee is \$999,999.99.'),
          findsOneWidget,
        );
      });

      testWidgets('refuses letters and a second decimal point', (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await expandDeliveryField(tester);
        await tester.enterText(deliveryField(), '85');
        await tester.pump();

        await tester.enterText(deliveryField(), '85a');
        await tester.pump();
        expect(typedDelivery(tester), '85');

        await tester.enterText(deliveryField(), '8.5');
        await tester.pump();
        await tester.enterText(deliveryField(), '8.5.');
        await tester.pump();
        expect(typedDelivery(tester), '8.5');
      });

      Future<void> showLimitHint(WidgetTester tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await expandDeliveryField(tester);
        await tester.enterText(deliveryField(), '100000');
        await tester.pump();
        await tester.enterText(deliveryField(), '1000000');
        await tester.pump();
        expect(limitHint(), findsOneWidget);
      }

      testWidgets('the hint goes away when a digit is deleted', (tester) async {
        await showLimitHint(tester);

        await tester.enterText(deliveryField(), '10000');
        await tester.pump();

        expect(limitHint(), findsNothing);
      });

      testWidgets('the hint stays when a longer value is accepted', (
        tester,
      ) async {
        await showLimitHint(tester);

        await tester.enterText(deliveryField(), '100000.');
        await tester.pump();

        expect(typedDelivery(tester), '100000.');
        expect(limitHint(), findsOneWidget);
      });

      testWidgets('the hint stays when only the cursor moves', (tester) async {
        await showLimitHint(tester);
        final controller = tester
            .widget<TextField>(
              find.descendant(
                of: deliveryField(),
                matching: find.byType(TextField),
              ),
            )
            .controller!;

        controller.selection = const TextSelection.collapsed(offset: 2);
        await tester.pump();

        expect(limitHint(), findsOneWidget);
      });

      testWidgets('the hint goes away when the user leaves the field', (
        tester,
      ) async {
        await showLimitHint(tester);

        await tester.tap(find.byKey(const Key('delivery_note_field')));
        await tester.pumpAndSettle();

        expect(limitHint(), findsNothing);
      });

      testWidgets('the hint has the info icon, like the Rate hint', (
        tester,
      ) async {
        await showLimitHint(tester);

        expect(
          find.descendant(
            of: limitHint(),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is CoreIconWidget && widget.icon == CoreIcons.info,
            ),
          ),
          findsOneWidget,
        );
      });

      testWidgets('a lone decimal point counts as no fee in the total', (
        tester,
      ) async {
        double? capturedTotal;
        await tester.pumpWidget(
          makeWidget(onTotalChanged: (total) => capturedTotal = total),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('duration_field')), '2');
        await tester.pump();
        await tester.enterText(find.byKey(const Key('rate_field')), '200');
        await tester.pump();
        await expandDeliveryField(tester);
        await tester.enterText(deliveryField(), '.5');
        await tester.pump();
        expect(capturedTotal, 400.5);

        await tester.enterText(deliveryField(), '.');
        await tester.pump();

        expect(typedDelivery(tester), '.');
        expect(capturedTotal, 400.0);
      });
    });

    testWidgets('an unset delivery fee does not affect the total', (
      tester,
    ) async {
      double? capturedTotal;
      await tester.pumpWidget(
        makeWidget(onTotalChanged: (total) => capturedTotal = total),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('duration_field')), '2');
      await tester.pump();
      await tester.enterText(find.byKey(const Key('rate_field')), '200');
      await tester.pump();

      expect(capturedTotal, 400.0);
    });
  });

  group('EquipmentCostFormFields — delivery panel open/close', () {
    testWidgets(
      'stays open across a fold, unlike the old collapse-on-blur behavior',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await expandDeliveryField(tester);
        await tester.enterText(
          find.byKey(const Key('delivery_fee_field')),
          '85',
        );
        await tester.pump();
        await foldDeliveryField(tester);

        expect(find.byKey(const Key('delivery_fee_field')), findsOneWidget);
        expect(find.byKey(const Key('delivery_note_field')), findsOneWidget);
      },
    );

    testWidgets('closes only when the header is tapped again', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await expandDeliveryField(tester);
      expect(find.byKey(const Key('delivery_fee_field')), findsOneWidget);

      await collapseDeliveryField(tester, deliveryRowText());
      await tester.pump();

      expect(find.byKey(const Key('delivery_fee_field')), findsNothing);
      expect(find.byKey(const Key('delivery_note_field')), findsNothing);
    });
  });

  group('EquipmentCostFormFields — Note field', () {
    testWidgets('"Add note" opens the panel focused on the Note field', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('delivery_note_field')), findsNothing);

      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('delivery_fee_row')),
          matching: find.text(l10n.equipmentDeliveryAddNoteLink),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('delivery_note_field')), findsOneWidget);
    });

    testWidgets('typed note text is retained in the field', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await expandDeliveryField(tester);
      await tester.enterText(
        find.byKey(const Key('delivery_note_field')),
        'Leave at the gate',
      );
      await tester.pump();

      expect(find.text('Leave at the gate'), findsOneWidget);
    });
  });

  group('EquipmentCostFormFields — Rate/Amount status badge', () {
    testWidgets('shows no badge before a rate is entered (Day)', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('rate_status_badge')), findsNothing);
    });

    testWidgets(
      'shows no badge once a daily rate is typed (ownRateUnconfirmed)',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        // A non-empty equipment name is required for "Save as my rate" to
        // offer itself (B5) — filled here so this test can also cover that
        // link, not just the badge.
        await tester.enterText(
          find.byKey(const Key('equipment_name_field')),
          'Backhoe',
        );
        await tester.pump();
        await tester.enterText(find.byKey(const Key('rate_field')), '150');
        await tester.pump();

        expect(find.byKey(const Key('rate_status_badge')), findsNothing);
        expect(find.text(l10n.equipmentRateStatusYourRateBadge), findsNothing);
        expect(find.byKey(const Key('save_as_my_rate_link')), findsOneWidget);
      },
    );

    testWidgets(
      'shows no badge once a job amount is typed (ownRateUnconfirmed)',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('job_method_chip')));
        await tester.pump();
        await tester.enterText(find.byKey(const Key('amount_field')), '500');
        await tester.pump();

        expect(find.byKey(const Key('rate_status_badge')), findsNothing);
        expect(find.text(l10n.equipmentRateStatusYourRateBadge), findsNothing);
      },
    );
  });

  group('EquipmentCostFormFields — look up a rate', () {
    Future<YourRateEntry> seedRate({
      required String itemName,
      required double amount,
      required EquipmentPricingMethod method,
    }) async {
      final repository = Modular.get<YourRatesRepository>();
      final saveResult = await repository.save(
        YourRateEntry(
          id: '',
          companyId: 'company-1',
          itemName: itemName,
          category: CostItemType.equipment,
          rate: Money(amount: amount),
          savedAt: DateTime(2026, 1, 1),
          equipmentMethod: method,
        ),
      );
      saveResult.fold((f) => throw StateError('seed save failed: $f'), (_) {});
      final searchResult = await repository.search(
        itemName,
        category: CostItemType.equipment,
        companyId: 'company-1',
      );
      return searchResult.fold(
        (_) => throw StateError('seed search failed'),
        (entries) => entries.firstWhere((e) => e.itemName == itemName),
      );
    }

    testWidgets('shows a search button when the rate is empty (Day)', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('lookup_rate_button')), findsOneWidget);
    });

    for (final dy in const [-20.0, 20.0]) {
      testWidgets('a tap 20 dp ${dy < 0 ? 'above' : 'below'} the search '
          'button centre opens Look up a rate', (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        final button = find.byKey(const Key('lookup_rate_button'));

        await tester.tapAt(tester.getCenter(button) + Offset(0, dy));
        await tester.pumpAndSettle();

        expect(find.text(l10n.yourRatesLookupTitle), findsOneWidget);
      });
    }

    for (final edge in const ['top', 'bottom']) {
      for (final (dy, opens) in const [(2.0, true), (-2.0, false)]) {
        testWidgets('a tap 2 dp ${opens ? 'inside' : 'outside'} the search '
            "button's $edge edge ${opens ? 'opens' : 'does not open'} Look "
            'up a rate', (tester) async {
          await tester.pumpWidget(makeWidget());
          await tester.pumpAndSettle();
          final button = tester.getRect(
            find.byKey(const Key('lookup_rate_button')),
          );

          await tester.tapAt(
            Offset(
              button.center.dx,
              edge == 'top' ? button.top + dy : button.bottom - dy,
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.text(l10n.yourRatesLookupTitle),
            opens ? findsOneWidget : findsNothing,
          );
        });
      }
    }

    testWidgets('hides the search button once a rate is typed', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('rate_field')), '150');
      await tester.pump();

      expect(find.byKey(const Key('lookup_rate_button')), findsNothing);
    });

    testWidgets(
      'picking a Your-rates entry keeps the full form: name field, Day and '
      'Job buttons, no saved-rate title, no tag and no link',
      (tester) async {
        await seedRate(
          itemName: 'Mini excavator',
          amount: 145,
          method: EquipmentPricingMethod.day,
        );
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('lookup_rate_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('your_rates_use_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('equipment_name_field')), findsOneWidget);
        expect(find.byKey(const Key('day_method_chip')), findsOneWidget);
        expect(find.byKey(const Key('job_method_chip')), findsOneWidget);
        expect(find.byKey(const Key('recalled_rate_title')), findsNothing);
        expect(find.text(l10n.equipmentRateStatusYourRateBadge), findsNothing);
        expect(find.byKey(const Key('save_as_my_rate_link')), findsNothing);
        expect(find.text('145'), findsOneWidget);
      },
    );

    testWidgets('picking a Your-rates entry keeps the name already typed', (
      tester,
    ) async {
      await seedRate(
        itemName: 'Mini excavator — 1.5 ton',
        amount: 145,
        method: EquipmentPricingMethod.day,
      );
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        'mini excavator 1.5t',
      );

      await tester.tap(find.byKey(const Key('lookup_rate_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('your_rates_use_button')));
      await tester.pumpAndSettle();

      expect(find.text('mini excavator 1.5t'), findsOneWidget);
      expect(find.text('Mini excavator — 1.5 ton'), findsNothing);
      expect(find.text('145'), findsOneWidget);
    });

    testWidgets('opens the look-up searched on the typed name, with the '
        'first matching rate picked', (tester) async {
      await seedRate(
        itemName: 'Mini excavator — 1.5 ton',
        amount: 150,
        method: EquipmentPricingMethod.day,
      );
      await seedRate(
        itemName: 'Scissor lift',
        amount: 90,
        method: EquipmentPricingMethod.day,
      );
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        'mini excavator 1.5t',
      );

      await tester.tap(find.byKey(const Key('lookup_rate_button')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(CoreSearchBox.textFieldKey),
                matching: find.byType(EditableText),
              ),
            )
            .controller
            .text,
        'mini excavator 1.5t',
      );
      expect(find.text('Mini excavator — 1.5 ton'), findsOneWidget);
      expect(find.text('Scissor lift'), findsNothing);
      expect(
        find.text(
          l10n.yourRatesUseButtonLabel('\$150.00', l10n.yourRatesDaySuffix),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'a picked rate stays editable with no tag, and clearing it brings the '
      'look-up button back',
      (tester) async {
        await seedRate(
          itemName: 'Scissor lift',
          amount: 145,
          method: EquipmentPricingMethod.day,
        );
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('lookup_rate_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('your_rates_use_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('rate_status_badge')), findsNothing);
        expect(find.byKey(const Key('lookup_rate_button')), findsNothing);

        await tester.enterText(find.byKey(const Key('rate_field')), '999');
        await tester.pump();
        expect(find.text('999'), findsOneWidget);

        await tester.enterText(find.byKey(const Key('rate_field')), '');
        await tester.pump();
        expect(find.byKey(const Key('lookup_rate_button')), findsOneWidget);
      },
    );

    Future<void> pickRate(WidgetTester tester, String itemName) async {
      await tester.tap(find.byKey(const Key('lookup_rate_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('your_rates_use_button')));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'tapping the picked Day rate and leaving it without typing keeps the '
      'rate saved, with no link',
      (tester) async {
        await seedRate(
          itemName: 'Mini excavator',
          amount: 145,
          method: EquipmentPricingMethod.day,
        );
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await pickRate(tester, 'Mini excavator');

        await tester.tap(find.byKey(const Key('rate_field')));
        await tester.pump();
        await unfocusAll(tester);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('save_as_my_rate_link')), findsNothing);
        expect(rateStatusOf(tester), RateStatus.ownRateConfirmed);
      },
    );

    testWidgets(
      'tapping the picked Job amount and leaving it without typing keeps the '
      'rate saved, with no link',
      (tester) async {
        await seedRate(
          itemName: 'Site cabin',
          amount: 900,
          method: EquipmentPricingMethod.job,
        );
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('job_method_chip')));
        await tester.pumpAndSettle();
        await pickRate(tester, 'Site cabin');

        await tester.tap(find.byKey(const Key('amount_field')));
        await tester.pump();
        await unfocusAll(tester);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('save_as_my_rate_link')), findsNothing);
        expect(rateStatusOf(tester), RateStatus.ownRateConfirmed);
      },
    );

    testWidgets('changing the text of a picked Day rate brings the link back', (
      tester,
    ) async {
      await seedRate(
        itemName: 'Mini excavator',
        amount: 145,
        method: EquipmentPricingMethod.day,
      );
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      await pickRate(tester, 'Mini excavator');

      await tester.enterText(find.byKey(const Key('rate_field')), '150');
      await tester.pump();

      expect(find.byKey(const Key('save_as_my_rate_link')), findsOneWidget);
      expect(rateStatusOf(tester), RateStatus.ownRateUnconfirmed);
    });

    testWidgets(
      'changing the text of a picked Job amount brings the link back',
      (tester) async {
        await seedRate(
          itemName: 'Site cabin',
          amount: 900,
          method: EquipmentPricingMethod.job,
        );
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('job_method_chip')));
        await tester.pumpAndSettle();
        await pickRate(tester, 'Site cabin');

        await tester.enterText(find.byKey(const Key('amount_field')), '950');
        await tester.pump();

        expect(find.byKey(const Key('save_as_my_rate_link')), findsOneWidget);
        expect(rateStatusOf(tester), RateStatus.ownRateUnconfirmed);
      },
    );

    testWidgets('a Job-priced entry never appears while Day is active', (
      tester,
    ) async {
      await seedRate(
        itemName: 'Dumpster',
        amount: 400,
        method: EquipmentPricingMethod.job,
      );
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('lookup_rate_button')));
      await tester.pumpAndSettle();

      expect(find.text('Dumpster'), findsNothing);
      expect(find.byKey(const Key('your_rates_empty_state')), findsOneWidget);
    });

    testWidgets(
      'Show job prices switches the form to Job behind the sheet, and using '
      'the lone job price fills the Amount field',
      (tester) async {
        await seedRate(
          itemName: 'Dumpster',
          amount: 400,
          method: EquipmentPricingMethod.job,
        );
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('lookup_rate_button')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(CoreSearchBox.textFieldKey),
          'dumpster',
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('your_rates_other_method_action')),
        );
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<ChoiceChipToggle>(
                find.byKey(const Key('job_method_chip')),
              )
              .selected
              .value,
          isTrue,
        );
        await tester.tap(find.byKey(const Key('your_rates_use_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('amount_field')), findsOneWidget);
        expect(find.text('400'), findsOneWidget);
      },
    );
  });

  testWidgets('manual entry keeps the "Duration" label', (tester) async {
    await tester.pumpWidget(makeWidget());
    await tester.pumpAndSettle();

    expect(find.text(l10n.equipmentDurationLabel), findsOneWidget);
    expect(find.text(l10n.equipmentRecalledDaysLabel), findsNothing);
  });

  // CA-1146: CUJ 6 Sub-flows B (saved day rate) and C (saved job price).
  // Figma's actual B2/C2 confirmation screens (nodes 66337:158600 and
  // 66337:159434) replace the full entry form with a compact Title/Subtitle
  // header plus a single editable field — not the full form with a
  // read-only Rate field.
  //
  // Sub-flow D (switching pricing methods) stays covered by the generic
  // 'Day/Job toggle' group above: that toggle only ever appears on an
  // unsaved draft (RateStatus other than ownRateConfirmed) — Figma's B2/C2
  // have no toggle at all, so once a rate is recalled there is no UI path
  // left to switch methods on that line. That absence is asserted directly
  // below ("hides the equipment-name field, Day/Job toggle, ...").
  group('EquipmentCostFormFields — recalled rate (Sub-flows B, C)', () {
    Future<YourRateEntry> seedRate({
      required String itemName,
      required double amount,
      required EquipmentPricingMethod method,
      String? entryLabel,
    }) async {
      final repository = Modular.get<YourRatesRepository>();
      final saveResult = await repository.save(
        YourRateEntry(
          id: '',
          companyId: 'company-1',
          itemName: itemName,
          category: CostItemType.equipment,
          rate: Money(amount: amount),
          savedAt: DateTime(2026, 1, 1),
          equipmentMethod: method,
          entryLabel: entryLabel,
        ),
      );
      saveResult.fold((f) => throw StateError('seed save failed: $f'), (_) {});
      final searchResult = await repository.search(
        itemName,
        category: CostItemType.equipment,
        companyId: 'company-1',
      );
      return searchResult.fold(
        (_) => throw StateError('seed search failed'),
        (entries) => entries.firstWhere((e) => e.itemName == itemName),
      );
    }

    Future<void> recallRate(
      WidgetTester tester,
      String itemName, {
      ValueChanged<double>? onTotalChanged,
      ValueChanged<bool>? onSaveEnabledChanged,
    }) async {
      final repository = Modular.get<YourRatesRepository>();
      final entries = (await repository.search(
        itemName,
        category: CostItemType.equipment,
        companyId: 'company-1',
      )).fold((_) => throw StateError('search failed'), (found) => found);
      final entry = entries.firstWhere((e) => e.itemName == itemName);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        makeWidget(
          initialRateEntry: entry,
          onTotalChanged: onTotalChanged,
          onSaveEnabledChanged: onSaveEnabledChanged,
        ),
      );
      await tester.pumpAndSettle();
    }

    // Widgets that only ever belong to the full, not-yet-recalled form —
    // none of these appear in Figma's B2/C2 confirmation header.
    void expectFullFormChromeAbsent(WidgetTester tester) {
      expect(find.byKey(const Key('equipment_name_field')), findsNothing);
      expect(find.byKey(const Key('day_method_chip')), findsNothing);
      expect(find.byKey(const Key('job_method_chip')), findsNothing);
      expect(find.byKey(const Key('rate_status_badge')), findsNothing);
      expect(find.byKey(const Key('lookup_rate_button')), findsNothing);
    }

    group('Sub-flow B: saved day rate', () {
      testWidgets(
        'an entry saved without a pricing method opens as a Day line',
        (tester) async {
          await tester.pumpWidget(
            makeWidget(
              initialRateEntry: YourRateEntry(
                id: 'no-method',
                companyId: 'company-1',
                itemName: 'Scissor lift',
                category: CostItemType.equipment,
                rate: const Money(amount: 145),
                savedAt: DateTime(2026, 1, 1),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byKey(const Key('duration_field')), findsOneWidget);
          expect(find.byKey(const Key('amount_field')), findsNothing);
          expect(
            find.text(
              recalledRateSubtitleText(145, EquipmentPricingMethod.day),
            ),
            findsOneWidget,
          );
        },
      );

      testWidgets('shows the equipment name as a Title and the saved rate as a '
          'Subtitle, with Duration as the only field', (tester) async {
        await seedRate(
          itemName: 'Scissor lift',
          amount: 145,
          method: EquipmentPricingMethod.day,
        );
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await recallRate(tester, 'Scissor lift');

        expect(find.text('Scissor lift'), findsOneWidget);
        expect(
          find.text(recalledRateSubtitleText(145, EquipmentPricingMethod.day)),
          findsOneWidget,
        );
        expect(find.byKey(const Key('rate_field')), findsNothing);
        expect(find.byKey(const Key('duration_field')), findsOneWidget);
      });

      testWidgets('labels the duration field "How many days?"', (tester) async {
        await seedRate(
          itemName: 'Scissor lift',
          amount: 145,
          method: EquipmentPricingMethod.day,
        );
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await recallRate(tester, 'Scissor lift');

        expect(find.text(l10n.equipmentRecalledDaysLabel), findsOneWidget);
        expect(find.text(l10n.equipmentDurationLabel), findsNothing);
      });

      testWidgets(
        'hides the equipment-name field, Day/Job toggle, rate-status badge, '
        'and save-as-my-rate link/magnifier',
        (tester) async {
          await seedRate(
            itemName: 'Scissor lift',
            amount: 145,
            method: EquipmentPricingMethod.day,
          );
          await tester.pumpWidget(makeWidget());
          await tester.pumpAndSettle();

          await recallRate(tester, 'Scissor lift');
          expect(find.byKey(const Key('lookup_rate_button')), findsNothing);

          expectFullFormChromeAbsent(tester);
        },
      );

      testWidgets(
        'delivery is still offered and stays unpriced after recalling a day '
        'rate',
        (tester) async {
          await seedRate(
            itemName: 'Scissor lift',
            amount: 145,
            method: EquipmentPricingMethod.day,
          );
          await tester.pumpWidget(makeWidget());
          await tester.pumpAndSettle();

          await recallRate(tester, 'Scissor lift');

          expect(find.byKey(const Key('delivery_fee_row')), findsOneWidget);
          expect(find.text(deliveryRowText()), findsOneWidget);
        },
      );

      testWidgets('Add to estimate stays disabled until Duration is entered', (
        tester,
      ) async {
        await seedRate(
          itemName: 'Scissor lift',
          amount: 145,
          method: EquipmentPricingMethod.day,
        );
        var saveEnabled = true;
        await recallRate(
          tester,
          'Scissor lift',
          onSaveEnabledChanged: (enabled) => saveEnabled = enabled,
        );
        expect(saveEnabled, isFalse);

        await tester.enterText(find.byKey(const Key('duration_field')), '3');
        await tester.pump();
        expect(saveEnabled, isTrue);
      });

      testWidgets(
        'the total is duration × the recalled rate, same as the full form',
        (tester) async {
          await seedRate(
            itemName: 'Scissor lift',
            amount: 145,
            method: EquipmentPricingMethod.day,
          );
          double? total;
          await recallRate(
            tester,
            'Scissor lift',
            onTotalChanged: (value) => total = value,
          );
          await tester.enterText(find.byKey(const Key('duration_field')), '3');
          await tester.pump();

          expect(total, 435.0);
        },
      );
    });

    group('Sub-flow B: fractional saved rate', () {
      testWidgets(
        'a fractional saved rate renders as a two-decimal currency amount in '
        'the subtitle',
        (tester) async {
          await seedRate(
            itemName: 'Skid steer',
            amount: 132.5,
            method: EquipmentPricingMethod.day,
          );

          await recallRate(tester, 'Skid steer');

          expect(
            find.text(
              recalledRateSubtitleText(132.5, EquipmentPricingMethod.day),
            ),
            findsOneWidget,
          );
        },
      );
    });

    group('Sub-flow C: saved job price', () {
      testWidgets(
        'typing a new amount keeps the compact screen: still no name field '
        'and no Day or Job buttons',
        (tester) async {
          await seedRate(
            itemName: 'Dumpster',
            amount: 400,
            method: EquipmentPricingMethod.job,
          );
          await recallRate(tester, 'Dumpster');
          expectFullFormChromeAbsent(tester);

          await tester.enterText(find.byKey(const Key('amount_field')), '450');
          await tester.pumpAndSettle();

          expectFullFormChromeAbsent(tester);
          expect(find.byKey(const Key('recalled_rate_title')), findsOneWidget);
          expect(find.text('Dumpster'), findsOneWidget);
        },
      );

      testWidgets(
        'tapping the amount field does not bring the full form back',
        (tester) async {
          await seedRate(
            itemName: 'Dumpster',
            amount: 400,
            method: EquipmentPricingMethod.job,
          );
          await recallRate(tester, 'Dumpster');

          await tester.tap(find.byKey(const Key('amount_field')));
          await tester.pumpAndSettle();

          expectFullFormChromeAbsent(tester);
        },
      );

      testWidgets('shows the equipment name as a Title, the saved price as a '
          'Subtitle, and Amount pre-filled and editable', (tester) async {
        await seedRate(
          itemName: 'Dumpster',
          amount: 400,
          method: EquipmentPricingMethod.job,
        );
        var saveEnabled = false;
        await recallRate(
          tester,
          'Dumpster',
          onSaveEnabledChanged: (enabled) => saveEnabled = enabled,
        );

        expect(find.text('Dumpster'), findsOneWidget);
        expect(
          find.text(recalledRateSubtitleText(400, EquipmentPricingMethod.job)),
          findsOneWidget,
        );
        // A confirmation, not a form: nothing else to fill in before Add
        // is available.
        expect(saveEnabled, isTrue);

        await tester.enterText(find.byKey(const Key('amount_field')), '450');
        await tester.pump();
        expect(find.text('450'), findsOneWidget);
      });

      testWidgets(
        'hides the equipment-name field, Day/Job toggle, rate-status badge, '
        'and save-as-my-rate link/magnifier',
        (tester) async {
          await seedRate(
            itemName: 'Dumpster',
            amount: 400,
            method: EquipmentPricingMethod.job,
          );
          await tester.pumpWidget(makeWidget());
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('job_method_chip')));
          await tester.pump();

          await recallRate(tester, 'Dumpster');

          expectFullFormChromeAbsent(tester);
        },
      );

      testWidgets(
        'the line total is the job amount alone — no quantity or per-unit '
        'rate multiplier',
        (tester) async {
          await seedRate(
            itemName: 'Dumpster',
            amount: 400,
            method: EquipmentPricingMethod.job,
          );
          double? total;
          await recallRate(
            tester,
            'Dumpster',
            onTotalChanged: (value) => total = value,
          );

          expect(total, 400.0);
        },
      );
    });

    testWidgets(
      'tapping the recalled Job amount and leaving it without typing offers '
      'no save and keeps the rate saved',
      (tester) async {
        await seedRate(
          itemName: 'Dumpster',
          amount: 400,
          method: EquipmentPricingMethod.job,
        );
        await recallRate(tester, 'Dumpster');

        await tester.tap(find.byKey(const Key('amount_field')));
        await tester.pump();
        await unfocusAll(tester);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('save_as_my_rate_link')), findsNothing);
        expect(find.byKey(const Key('recalled_amount_hint')), findsNothing);
        expect(
          find.byKey(const Key('save_recalled_amount_button')),
          findsNothing,
        );
        expect(rateStatusOf(tester), RateStatus.ownRateConfirmed);
      },
    );

    group('re-saving an edited Job amount as the new default', () {
      Future<void> recallDumpster(WidgetTester tester) async {
        await seedRate(
          itemName: 'Dumpster',
          amount: 400,
          method: EquipmentPricingMethod.job,
        );
        await recallRate(tester, 'Dumpster');
      }

      Future<void> typeAmount(WidgetTester tester, String amount) async {
        await tester.enterText(find.byKey(const Key('amount_field')), amount);
        await tester.pump();
      }

      Future<void> editAmount(WidgetTester tester, String amount) async {
        await typeAmount(tester, amount);
        FocusManager.instance.primaryFocus!.unfocus();
        await tester.pumpAndSettle();
      }

      Future<void> tapSave(WidgetTester tester) async {
        await tester.tap(find.byKey(const Key('save_recalled_amount_button')));
        await tester.pumpAndSettle();
      }

      Future<void> answerReplaceDialog(
        WidgetTester tester,
        Key answerKey,
      ) async {
        await tester.tap(find.byKey(answerKey));
        await tester.pumpAndSettle();
      }

      Future<List<double>> savedDumpsterPrices() async {
        final saved = await Modular.get<YourRatesRepository>().search(
          'Dumpster',
          category: CostItemType.equipment,
          companyId: 'company-1',
        );
        return saved.fold(
          (_) => <double>[],
          (entries) => entries.map((e) => e.rate.amount).toList()..sort(),
        );
      }

      testWidgets('shows neither the hint nor the button before an edit', (
        tester,
      ) async {
        await recallDumpster(tester);

        expect(find.byKey(const Key('recalled_amount_hint')), findsNothing);
        expect(
          find.byKey(const Key('save_recalled_amount_button')),
          findsNothing,
        );
      });

      testWidgets(
        'while a save runs the Save button is disabled and a second tap '
        'starts no second save',
        (tester) async {
          await recallDumpster(tester);
          await editAmount(tester, '450');
          final button = find.byKey(const Key('save_recalled_amount_button'));
          expect(
            tester.getSemantics(button).flagsCollection.isEnabled,
            Tristate.isTrue,
          );
          final gate = database.getAllGate = Completer();

          await tester.tap(button);
          await tester.pump();
          await tester.tap(button);
          await tester.pump();

          expect(
            tester.getSemantics(button).flagsCollection.isEnabled,
            Tristate.isFalse,
          );
          gate.complete();
          await tester.pumpAndSettle();
          expect(find.text(l10n.replaceSavedRateDialogTitle), findsOneWidget);
        },
      );

      testWidgets(
        'shows the used-on-this-line hint and a Save button with the edited '
        'amount once the amount differs',
        (tester) async {
          await recallDumpster(tester);

          await editAmount(tester, '450');

          expect(
            find.text(l10n.equipmentRecalledAmountUsedOnceHint('\$400.00')),
            findsOneWidget,
          );
          expect(
            find.text(l10n.equipmentRecalledAmountSaveButton('\$450.00')),
            findsOneWidget,
          );
          expect(
            tester
                .getSize(find.byKey(const Key('save_recalled_amount_button')))
                .height,
            greaterThanOrEqualTo(48),
          );
        },
      );

      testWidgets('hides the hint and the button after typing the saved price '
          'back', (tester) async {
        await recallDumpster(tester);
        await editAmount(tester, '450');

        await editAmount(tester, '400');

        expect(find.byKey(const Key('recalled_amount_hint')), findsNothing);
        expect(
          find.byKey(const Key('save_recalled_amount_button')),
          findsNothing,
        );
      });

      testWidgets('shows neither the hint nor the button for a zero amount', (
        tester,
      ) async {
        await recallDumpster(tester);

        await editAmount(tester, '0');

        expect(find.byKey(const Key('recalled_amount_hint')), findsNothing);
        expect(
          find.byKey(const Key('save_recalled_amount_button')),
          findsNothing,
        );
      });

      testWidgets('shows neither the hint nor the button for an empty amount', (
        tester,
      ) async {
        await recallDumpster(tester);

        await editAmount(tester, '');

        expect(find.byKey(const Key('recalled_amount_hint')), findsNothing);
        expect(
          find.byKey(const Key('save_recalled_amount_button')),
          findsNothing,
        );
      });

      testWidgets('hides the hint and the button while the amount is being '
          'typed and shows them once the field is left', (tester) async {
        await recallDumpster(tester);

        await typeAmount(tester, '450');

        expect(find.byKey(const Key('recalled_amount_hint')), findsNothing);
        expect(
          find.byKey(const Key('save_recalled_amount_button')),
          findsNothing,
        );

        FocusManager.instance.primaryFocus!.unfocus();
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('recalled_amount_hint')), findsOneWidget);
        expect(
          find.byKey(const Key('save_recalled_amount_button')),
          findsOneWidget,
        );
      });

      testWidgets(
        'saving asks to replace the saved rate, naming both prices, before '
        'anything is written',
        (tester) async {
          await recallDumpster(tester);
          await editAmount(tester, '450');

          await tapSave(tester);

          expect(find.text(l10n.replaceSavedRateDialogTitle), findsOneWidget);
          expect(
            find.text(
              l10n.replaceSavedRateDialogBody(
                'Dumpster',
                '\$400.00 ${l10n.yourRatesJobSuffix}',
                '\$450.00 ${l10n.yourRatesJobSuffix}',
              ),
              findRichText: true,
            ),
            findsOneWidget,
          );
          expect(await savedDumpsterPrices(), [400.0]);
          expect(find.byKey(const Key('entry_label_field')), findsNothing);
        },
      );

      testWidgets(
        'Go back keeps the saved price, saves nothing and leaves the button',
        (tester) async {
          await recallDumpster(tester);
          await editAmount(tester, '450');
          await tapSave(tester);

          await answerReplaceDialog(
            tester,
            ConfirmationDialog.secondaryButtonKey,
          );

          expect(find.text(l10n.replaceSavedRateDialogTitle), findsNothing);
          expect(await savedDumpsterPrices(), [400.0]);
          expect(
            find.byKey(const Key('save_recalled_amount_button')),
            findsOneWidget,
          );
          expect(
            find.text(l10n.equipmentRecalledAmountSavedHint('\$450.00')),
            findsNothing,
          );
        },
      );

      testWidgets('tapping outside the question counts as Go back', (
        tester,
      ) async {
        await recallDumpster(tester);
        await editAmount(tester, '450');
        await tapSave(tester);

        await tester.tapAt(const Offset(1, 1));
        await tester.pumpAndSettle();

        expect(find.text(l10n.replaceSavedRateDialogTitle), findsNothing);
        expect(await savedDumpsterPrices(), [400.0]);
      });

      testWidgets(
        'Replace tapped after the form left the screen writes nothing',
        (tester) async {
          final dumpster = await seedRate(
            itemName: 'Dumpster',
            amount: 400,
            method: EquipmentPricingMethod.job,
          );
          final showForm = ValueNotifier(true);
          addTearDown(showForm.dispose);
          await tester.pumpWidget(
            MaterialApp(
              theme: CoreTheme.light(),
              locale: const Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: ValueListenableBuilder<bool>(
                  valueListenable: showForm,
                  builder: (_, isShown, _) => isShown
                      ? BlocProvider<EquipmentCostFormBloc>(
                          create: (_) => Modular.get<EquipmentCostFormBloc>(),
                          child: EquipmentCostFormFields(
                            fromCostFile: false,
                            yourRatesBlocFactory: () =>
                                Modular.get<YourRatesBloc>(),
                            clock: FakeClockImpl(),
                            initialRateEntry: dumpster,
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await editAmount(tester, '450');
          await tapSave(tester);

          showForm.value = false;
          await tester.pump();
          await answerReplaceDialog(
            tester,
            ConfirmationDialog.primaryButtonKey,
          );

          expect(tester.takeException(), isNull);
          expect(await savedDumpsterPrices(), [400.0]);
        },
      );

      testWidgets(
        'Replace writes the new price over the saved one and makes it the '
        'default in the header and the hint',
        (tester) async {
          await recallDumpster(tester);
          await editAmount(tester, '450');
          await tapSave(tester);

          await answerReplaceDialog(
            tester,
            ConfirmationDialog.primaryButtonKey,
          );

          expect(await savedDumpsterPrices(), [450.0]);
          expect(
            find.text(l10n.equipmentRecalledAmountSavedHint('\$450.00')),
            findsOneWidget,
          );
          expect(
            find.text(
              recalledRateSubtitleText(450, EquipmentPricingMethod.job),
            ),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('save_recalled_amount_button')),
            findsNothing,
          );
          expect(find.byKey(const Key('recalled_amount_hint')), findsNothing);
        },
      );

      testWidgets(
        'a further edit after replacing is compared with the new default',
        (tester) async {
          await recallDumpster(tester);
          await editAmount(tester, '450');
          await tapSave(tester);
          await answerReplaceDialog(
            tester,
            ConfirmationDialog.primaryButtonKey,
          );

          await editAmount(tester, '500');

          expect(
            find.text(l10n.equipmentRecalledAmountUsedOnceHint('\$450.00')),
            findsOneWidget,
          );
          expect(
            find.text(l10n.equipmentRecalledAmountSaveButton('\$500.00')),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        'a saved row that is gone when Replace is tapped says the default '
        'was not saved and keeps the button',
        (tester) async {
          await recallDumpster(tester);
          await editAmount(tester, '450');
          database.reset();
          await seedRate(
            itemName: 'Dumpster',
            amount: 300,
            method: EquipmentPricingMethod.job,
            entryLabel: 'Other supplier',
          );
          await tapSave(tester);

          await answerReplaceDialog(
            tester,
            ConfirmationDialog.primaryButtonKey,
          );

          expect(
            find.text(l10n.equipmentRecalledAmountSaveFailedError),
            findsOneWidget,
          );
          expect(await savedDumpsterPrices(), [300.0]);
          expect(
            find.byKey(const Key('save_recalled_amount_button')),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        'tapping the button again after the saved row was gone takes the '
        'name-this-rate path and the price is saved',
        (tester) async {
          await recallDumpster(tester);
          await editAmount(tester, '450');
          database.reset();
          await seedRate(
            itemName: 'Dumpster',
            amount: 300,
            method: EquipmentPricingMethod.job,
            entryLabel: 'Other supplier',
          );
          await tapSave(tester);
          await answerReplaceDialog(
            tester,
            ConfirmationDialog.primaryButtonKey,
          );

          await tapSave(tester);

          expect(find.byKey(ConfirmationDialog.bodyKey), findsNothing);
          expect(
            find.byKey(const Key('entry_label_dialog_title')),
            findsOneWidget,
          );
          await tester.enterText(
            find.byKey(const Key('entry_label_field')),
            'Big skip',
          );
          await tester.tap(
            find.byKey(const Key('entry_label_dialog_save_button')),
          );
          await tester.pumpAndSettle();

          expect(await savedDumpsterPrices(), unorderedEquals([300.0, 450.0]));
        },
      );

      testWidgets(
        'a failed replace says the default was not saved, under the button, '
        'and the saved price stays',
        (tester) async {
          await recallDumpster(tester);
          await editAmount(tester, '450');
          await tapSave(tester);
          database.executeError = StateError('disk full');
          await answerReplaceDialog(
            tester,
            ConfirmationDialog.primaryButtonKey,
          );
          database.executeError = null;

          expect(await savedDumpsterPrices(), [400.0]);
          expect(
            find.text(l10n.equipmentRecalledAmountSavedHint('\$450.00')),
            findsNothing,
          );
          expect(
            find.text(l10n.equipmentRecalledAmountSaveFailedError),
            findsOneWidget,
          );
          expect(find.text(l10n.yourRatesSaveFailedError), findsNothing);
          expect(
            tester
                .getTopLeft(find.byKey(const Key('save_as_my_rate_error')))
                .dy,
            greaterThanOrEqualTo(
              tester
                  .getBottomLeft(
                    find.byKey(const Key('save_recalled_amount_button')),
                  )
                  .dy,
            ),
          );
          expect(
            find.byKey(const Key('save_recalled_amount_button')),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        'the question bolds the equipment name and both prices, even when '
        'the name is a short word that also appears in the sentence',
        (tester) async {
          await seedRate(
            itemName: 'In',
            amount: 400,
            method: EquipmentPricingMethod.job,
          );
          await recallRate(tester, 'In');
          await editAmount(tester, '450');

          await tapSave(tester);

          final body = tester.widget<Text>(
            find.byKey(ConfirmationDialog.bodyKey),
          );
          final boldParts = (body.textSpan! as TextSpan).children!
              .whereType<TextSpan>()
              .where((span) => span.style != null)
              .map((span) => span.text)
              .toList();
          expect(boldParts, [
            'In',
            '\$400.00 ${l10n.yourRatesJobSuffix}',
            '\$450.00 ${l10n.yourRatesJobSuffix}',
          ]);
        },
      );

      testWidgets(
        'a price saved with no clash becomes the new default in the header',
        (tester) async {
          await tester.pumpWidget(
            makeWidget(
              initialRateEntry: YourRateEntry(
                id: '',
                companyId: 'company-1',
                itemName: 'Dumpster',
                category: CostItemType.equipment,
                rate: Money(amount: 400),
                savedAt: DateTime(2026, 1, 1),
                equipmentMethod: EquipmentPricingMethod.job,
              ),
            ),
          );
          await tester.pumpAndSettle();
          await editAmount(tester, '450');

          await tester.tap(
            find.byKey(const Key('save_recalled_amount_button')),
          );
          await tester.pumpAndSettle();

          expect(
            find.text(l10n.equipmentRecalledAmountSavedHint('\$450.00')),
            findsOneWidget,
          );
          expect(
            find.text(
              recalledRateSubtitleText(450, EquipmentPricingMethod.job),
            ),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        'an amount edited while the default saves keeps the saved amount as '
        'the default and on the grey button',
        (tester) async {
          await tester.pumpWidget(
            makeWidget(
              initialRateEntry: YourRateEntry(
                id: '',
                companyId: 'company-1',
                itemName: 'Dumpster',
                category: CostItemType.equipment,
                rate: Money(amount: 400),
                savedAt: DateTime(2026, 1, 1),
                equipmentMethod: EquipmentPricingMethod.job,
              ),
            ),
          );
          await tester.pumpAndSettle();
          await editAmount(tester, '450');
          final gate = database.getAllGate = Completer();

          await tester.tap(
            find.byKey(const Key('save_recalled_amount_button')),
          );
          await tester.pump();
          await editAmount(tester, '500');

          expect(
            find.text(l10n.equipmentRecalledAmountSaveButton('\$450.00')),
            findsOneWidget,
          );

          gate.complete();
          await tester.pumpAndSettle();

          expect(
            find.text(
              recalledRateSubtitleText(450, EquipmentPricingMethod.job),
            ),
            findsOneWidget,
          );
        },
      );

      testWidgets('a recalled Day rate has no hint and no button', (
        tester,
      ) async {
        await seedRate(
          itemName: 'Mini excavator',
          amount: 145,
          method: EquipmentPricingMethod.day,
        );
        await recallRate(tester, 'Mini excavator');

        expect(find.byKey(const Key('recalled_amount_hint')), findsNothing);
        expect(
          find.byKey(const Key('save_recalled_amount_button')),
          findsNothing,
        );
      });
    });
  });

  group('EquipmentCostFormFields — save as my rate', () {
    Future<YourRateEntry> seedRate({
      required String itemName,
      required double amount,
      required EquipmentPricingMethod method,
      String? entryLabel,
    }) async {
      final repository = Modular.get<YourRatesRepository>();
      // TODO: [CA-1180] seeded at '' to match the widget's current
      // _currentCompanyId stub, not a real company id — restore to a
      // non-empty value once the widget resolves a real one.
      await repository.save(
        YourRateEntry(
          id: '',
          companyId: 'company-1',
          itemName: itemName,
          category: CostItemType.equipment,
          rate: Money(amount: amount),
          savedAt: DateTime(2026, 1, 1),
          equipmentMethod: method,
          entryLabel: entryLabel,
        ),
      );
      final saved = await repository.search(
        itemName,
        category: CostItemType.equipment,
        companyId: 'company-1',
      );
      return saved.fold(
        (_) => throw StateError('seed search failed'),
        (entries) => entries.first,
      );
    }

    Future<void> typeSavableRate(
      WidgetTester tester, {
      String name = 'Backhoe',
      String rate = '150',
    }) async {
      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        name,
      );
      await tester.pump();
      await tester.enterText(find.byKey(const Key('rate_field')), rate);
      await tester.pump();
    }

    String hintText(WidgetTester tester) {
      final hint = find.descendant(
        of: find.byKey(const Key('save_as_my_rate_helper_text')),
        matching: find.byType(Text),
      );
      return tester.widget<Text>(hint).textSpan!.toPlainText();
    }

    for (final dy in const [-20.0, 20.0]) {
      testWidgets('a tap 20 dp ${dy < 0 ? 'above' : 'below'} the link centre '
          'saves the rate', (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await typeSavableRate(tester);
        final link = find.byKey(const Key('save_as_my_rate_link'));

        await tester.tapAt(tester.getCenter(link) + Offset(0, dy));
        await tester.pumpAndSettle();

        final saved = await Modular.get<YourRatesRepository>().search(
          'Backhoe',
          category: CostItemType.equipment,
          companyId: 'company-1',
        );
        expect(saved.fold((_) => null, (e) => e.single.rate.amount), 150);
      });
    }

    for (final edge in const ['top', 'bottom']) {
      for (final (dy, saves) in const [(2.0, true), (-2.0, false)]) {
        testWidgets('a tap 2 dp ${saves ? 'inside' : 'outside'} the link '
            "$edge edge ${saves ? 'saves' : 'does not save'} the rate", (
          tester,
        ) async {
          await tester.pumpWidget(makeWidget());
          await tester.pumpAndSettle();
          await typeSavableRate(tester);
          final link = tester.getRect(
            find.byKey(const Key('save_as_my_rate_link')),
          );

          await tester.tapAt(
            Offset(
              link.center.dx,
              edge == 'top' ? link.top + dy : link.bottom - dy,
            ),
          );
          await tester.pumpAndSettle();

          final saved = await Modular.get<YourRatesRepository>().search(
            'Backhoe',
            category: CostItemType.equipment,
            companyId: 'company-1',
          );
          expect(
            saved.fold((_) => null, (e) => e.map((r) => r.rate.amount)),
            saves ? [150] : isEmpty,
          );
        });
      }
    }

    testWidgets('saving a new rate succeeds without a label prompt', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        'Backhoe',
      );
      await tester.pump();
      await tester.enterText(find.byKey(const Key('rate_field')), '150');
      await tester.pump();

      await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('entry_label_dialog_title')), findsNothing);

      final repository = Modular.get<YourRatesRepository>();
      final saved = await repository.search(
        'Backhoe',
        category: CostItemType.equipment,
        companyId: 'company-1',
      );
      expect(saved.fold((_) => null, (e) => e.length), 1);
      expect(saved.fold((_) => null, (e) => e.single.rate.amount), 150);
      expect(
        saved.fold((_) => null, (e) => e.single.equipmentMethod),
        EquipmentPricingMethod.day,
      );
    });

    testWidgets(
      'saving a second rate for the same equipment prompts for a label',
      (tester) async {
        await seedRate(
          itemName: 'Backhoe',
          amount: 100,
          method: EquipmentPricingMethod.day,
          entryLabel: 'Supplier A',
        );
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('equipment_name_field')),
          'Backhoe',
        );
        await tester.pump();
        await tester.enterText(find.byKey(const Key('rate_field')), '150');
        await tester.pump();

        await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('entry_label_dialog_title')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const Key('entry_label_dialog_save_button')),
        );
        await tester.pump();
        expect(
          find.text(l10n.yourRatesEntryLabelRequiredError),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const Key('entry_label_field')),
          'Supplier B',
        );
        await tester.tap(
          find.byKey(const Key('entry_label_dialog_save_button')),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('entry_label_dialog_title')), findsNothing);
        final repository = Modular.get<YourRatesRepository>();
        final saved = await repository.search(
          'Backhoe',
          category: CostItemType.equipment,
          companyId: 'company-1',
        );
        expect(saved.fold((_) => null, (e) => e.length), 2);
      },
    );

    testWidgets(
      'a name typed with other capitals and extra spaces still asks for a '
      'label and keeps the saved price',
      (tester) async {
        await seedRate(
          itemName: 'Mini excavator',
          amount: 145,
          method: EquipmentPricingMethod.day,
        );
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await typeSavableRate(tester, name: '  mini   EXCAVATOR ', rate: '160');

        await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('entry_label_dialog_title')),
          findsOneWidget,
        );
        final saved = await Modular.get<YourRatesRepository>().search(
          'Mini excavator',
          category: CostItemType.equipment,
          companyId: 'company-1',
        );
        expect(saved.fold((_) => null, (e) => e.single.rate.amount), 145);
      },
    );

    testWidgets(
      'a name with an unlabeled and a labeled price asks for a label and '
      'keeps both prices',
      (tester) async {
        await seedRate(
          itemName: 'Backhoe',
          amount: 100,
          method: EquipmentPricingMethod.day,
        );
        await seedRate(
          itemName: 'Backhoe',
          amount: 120,
          method: EquipmentPricingMethod.day,
          entryLabel: 'Supplier A',
        );
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await typeSavableRate(tester);

        await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('entry_label_dialog_title')),
          findsOneWidget,
        );
        final saved = await Modular.get<YourRatesRepository>().search(
          'Backhoe',
          category: CostItemType.equipment,
          companyId: 'company-1',
        );
        expect(
          saved.fold(
            (_) => null,
            (e) => e.map((entry) => entry.rate.amount).toSet(),
          ),
          {100, 120},
        );
      },
    );

    Future<void> saveBackhoeUnderLabel(
      WidgetTester tester,
      String label,
    ) async {
      await seedRate(
        itemName: 'Backhoe',
        amount: 100,
        method: EquipmentPricingMethod.day,
        entryLabel: 'Supplier A',
      );
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      await typeSavableRate(tester);
      await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('entry_label_field')), label);
      await tester.tap(find.byKey(const Key('entry_label_dialog_save_button')));
      await tester.pumpAndSettle();
    }

    Future<List<double>> savedBackhoePrices() async {
      final saved = await Modular.get<YourRatesRepository>().search(
        'Backhoe',
        category: CostItemType.equipment,
        companyId: 'company-1',
      );
      return saved.fold(
        (_) => <double>[],
        (entries) => entries.map((e) => e.rate.amount).toList()..sort(),
      );
    }

    testWidgets(
      'a label the name already uses asks to replace that saved price',
      (tester) async {
        await saveBackhoeUnderLabel(tester, 'supplier   a');

        expect(find.text(l10n.replaceSavedRateDialogTitle), findsOneWidget);
        expect(
          find.text(
            l10n.replaceSavedRateDialogBody(
              'Backhoe',
              '\$100.00 ${l10n.yourRatesDaySuffix}',
              '\$150.00 ${l10n.yourRatesDaySuffix}',
            ),
            findRichText: true,
          ),
          findsOneWidget,
        );
        expect(await savedBackhoePrices(), [100.0]);
      },
    );

    testWidgets(
      'Go back on that question keeps the label dialog open with the label '
      'taken line and replaces nothing',
      (tester) async {
        await saveBackhoeUnderLabel(tester, 'supplier   a');

        await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
        await tester.pumpAndSettle();

        expect(find.text(l10n.replaceSavedRateDialogTitle), findsNothing);
        expect(
          find.byKey(const Key('entry_label_dialog_title')),
          findsOneWidget,
        );
        expect(find.text(l10n.yourRatesEntryLabelTakenError), findsOneWidget);
        expect(await savedBackhoePrices(), [100.0]);

        await tester.enterText(
          find.byKey(const Key('entry_label_field')),
          'Supplier B',
        );
        await tester.tap(
          find.byKey(const Key('entry_label_dialog_save_button')),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('entry_label_dialog_title')), findsNothing);
        expect(await savedBackhoePrices(), [100.0, 150.0]);
      },
    );

    testWidgets(
      'Replace writes the new price over the row with that label and closes '
      'both dialogs',
      (tester) async {
        await saveBackhoeUnderLabel(tester, 'supplier   a');

        await tester.tap(find.byKey(ConfirmationDialog.primaryButtonKey));
        await tester.pumpAndSettle();

        expect(find.text(l10n.replaceSavedRateDialogTitle), findsNothing);
        expect(find.byKey(const Key('entry_label_dialog_title')), findsNothing);
        expect(await savedBackhoePrices(), [150.0]);
        expect(find.byKey(const Key('save_as_my_rate_link')), findsNothing);
      },
    );

    testWidgets('Replace leaves the other labeled prices of the name alone', (
      tester,
    ) async {
      await seedRate(
        itemName: 'Backhoe',
        amount: 90,
        method: EquipmentPricingMethod.day,
      );
      await saveBackhoeUnderLabel(tester, 'Supplier A');

      await tester.tap(find.byKey(ConfirmationDialog.primaryButtonKey));
      await tester.pumpAndSettle();

      expect(await savedBackhoePrices(), [90.0, 150.0]);
    });

    testWidgets(
      'a label whose saved row cannot be read keeps the label dialog open '
      'with the taken line and asks nothing',
      (tester) async {
        await seedRate(
          itemName: 'Backhoe',
          amount: 100,
          method: EquipmentPricingMethod.day,
          entryLabel: 'Supplier A',
        );
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await typeSavableRate(tester);
        await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('entry_label_field')),
          'Supplier A',
        );
        database.failYourRatesReadNumber(3);

        await tester.tap(
          find.byKey(const Key('entry_label_dialog_save_button')),
        );
        await tester.pumpAndSettle();

        expect(find.text(l10n.replaceSavedRateDialogTitle), findsNothing);
        expect(
          find.byKey(const Key('entry_label_dialog_title')),
          findsOneWidget,
        );
        expect(find.text(l10n.yourRatesEntryLabelTakenError), findsOneWidget);
        expect(await savedBackhoePrices(), [100.0]);
      },
    );

    testWidgets(
      'a saved row that is gone when Replace is tapped closes both dialogs '
      'and saves the price as a new row',
      (tester) async {
        await saveBackhoeUnderLabel(tester, 'Supplier A');
        database.reset();

        await tester.tap(find.byKey(ConfirmationDialog.primaryButtonKey));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('entry_label_dialog_title')), findsNothing);
        expect(find.byKey(const Key('save_as_my_rate_error')), findsNothing);
        expect(await savedBackhoePrices(), [150.0]);
      },
    );

    testWidgets(
      'after a successful save the link is gone and the hint says it is saved',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await typeSavableRate(tester);

        await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('save_as_my_rate_link')), findsNothing);
        expect(
          hintText(tester),
          l10n.equipmentSavedToYourRatesHint(
            l10n.yourRatesName,
            'a',
            'backhoe',
          ),
        );
        expect(find.byKey(const Key('save_as_my_rate_error')), findsNothing);
      },
    );

    testWidgets(
      'when the account has no company the form shows the same error line and '
      'keeps the link',
      (tester) async {
        fakeSupabase.setRpcResponse(
          DatabaseConstants.getMyCompanyIdRpcFunction,
          null,
        );
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await typeSavableRate(tester);

        await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
        await tester.pumpAndSettle();

        expect(find.text(l10n.yourRatesSaveFailedError), findsOneWidget);
        expect(find.byKey(const Key('save_as_my_rate_link')), findsOneWidget);
      },
    );

    testWidgets(
      'when saving fails the error line shows under the Rate row and the '
      'link stays',
      (tester) async {
        database.executeError = StateError('disk full');
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await typeSavableRate(tester);

        await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
        await tester.pumpAndSettle();

        expect(find.text(l10n.yourRatesSaveFailedError), findsOneWidget);
        expect(find.byKey(const Key('save_as_my_rate_link')), findsOneWidget);
        expect(
          find.byKey(const Key('save_as_my_rate_helper_text')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'tapping the link again removes the error line while it runs and shows '
      'the saved hint when it works',
      (tester) async {
        database.executeError = StateError('disk full');
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await typeSavableRate(tester);
        await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('save_as_my_rate_error')), findsOneWidget);

        database.executeError = null;
        database.getAllGate = Completer();
        await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
        await tester.pump();
        expect(find.byKey(const Key('save_as_my_rate_error')), findsNothing);

        database.getAllGate!.complete();
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('save_as_my_rate_link')), findsNothing);
        expect(hintText(tester), startsWith('Saved to ${l10n.yourRatesName}'));
      },
    );

    testWidgets(
      'while a save runs the link is disabled and a second tap starts no '
      'second save',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await typeSavableRate(tester);
        final link = find.byKey(const Key('save_as_my_rate_link'));
        expect(
          tester.getSemantics(link).flagsCollection.isEnabled,
          Tristate.isTrue,
        );
        final gate = database.getAllGate = Completer();

        await tester.tap(link);
        await tester.pump();
        await tester.tap(link);
        await tester.pump();

        expect(link, findsOneWidget);
        expect(
          tester.getSemantics(link).flagsCollection.isEnabled,
          Tristate.isFalse,
        );
        gate.complete();
        await tester.pumpAndSettle();
        expect(database.insertedRows, hasLength(1));
      },
    );

    testWidgets(
      'editing the rate while a save runs keeps the link disabled, and the '
      'result does not mark the edited rate as saved',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await typeSavableRate(tester);
        final link = find.byKey(const Key('save_as_my_rate_link'));
        final gate = database.getAllGate = Completer();
        await tester.tap(link);
        await tester.pump();

        await tester.enterText(find.byKey(const Key('rate_field')), '160');
        await tester.pump();

        expect(
          tester.getSemantics(link).flagsCollection.isEnabled,
          Tristate.isFalse,
        );
        gate.complete();
        await tester.pumpAndSettle();

        expect(link, findsOneWidget);
        expect(
          tester.getSemantics(link).flagsCollection.isEnabled,
          Tristate.isTrue,
        );
      },
    );

    testWidgets(
      'editing the rate while a save runs that then fails shows no error '
      'line for the edited rate',
      (tester) async {
        database.executeError = StateError('disk full');
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await typeSavableRate(tester);
        final gate = database.getAllGate = Completer();
        await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
        await tester.pump();

        await tester.enterText(find.byKey(const Key('rate_field')), '160');
        await tester.pump();
        gate.complete();
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('save_as_my_rate_error')), findsNothing);
        expect(find.byKey(const Key('save_as_my_rate_link')), findsOneWidget);
      },
    );

    testWidgets(
      'a second failure removes the error line while it runs and shows it '
      'again when it ends',
      (tester) async {
        database.executeError = StateError('disk full');
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await typeSavableRate(tester);
        final link = find.byKey(const Key('save_as_my_rate_link'));
        await tester.tap(link);
        await tester.pumpAndSettle();
        final gate = database.getAllGate = Completer();

        await tester.tap(link);
        await tester.pump();
        expect(find.byKey(const Key('save_as_my_rate_error')), findsNothing);
        gate.complete();
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('save_as_my_rate_error')), findsOneWidget);
      },
    );

    testWidgets('the link works again after the label prompt is cancelled', (
      tester,
    ) async {
      await seedRate(
        itemName: 'Backhoe',
        amount: 100,
        method: EquipmentPricingMethod.day,
        entryLabel: 'Supplier A',
      );
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        'Backhoe',
      );
      await tester.pump();
      await tester.enterText(find.byKey(const Key('rate_field')), '150');
      await tester.pump();
      final link = find.byKey(const Key('save_as_my_rate_link'));
      await tester.tap(link);
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('entry_label_dialog_cancel_button')),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(link).flagsCollection.isEnabled,
        Tristate.isTrue,
      );
    });

    testWidgets('the link works again after a label that is already taken', (
      tester,
    ) async {
      await seedRate(
        itemName: 'Backhoe',
        amount: 100,
        method: EquipmentPricingMethod.day,
        entryLabel: 'Supplier A',
      );
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        'Backhoe',
      );
      await tester.pump();
      await tester.enterText(find.byKey(const Key('rate_field')), '150');
      await tester.pump();
      final link = find.byKey(const Key('save_as_my_rate_link'));
      await tester.tap(link);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('entry_label_field')),
        'Supplier A',
      );

      await tester.tap(find.byKey(const Key('entry_label_dialog_save_button')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('entry_label_dialog_cancel_button')),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(link).flagsCollection.isEnabled,
        Tristate.isTrue,
      );
    });

    testWidgets(
      'changing the rate after a save brings the link back, and a second '
      'save asks for a label and keeps the saved price',
      (tester) async {
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await typeSavableRate(tester);
        await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('save_as_my_rate_link')), findsNothing);

        await tester.enterText(find.byKey(const Key('rate_field')), '160');
        await tester.pump();
        expect(find.byKey(const Key('save_as_my_rate_link')), findsOneWidget);

        await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('entry_label_dialog_title')),
          findsOneWidget,
        );
        final repository = Modular.get<YourRatesRepository>();
        final beforeLabel = await repository.search(
          'Backhoe',
          category: CostItemType.equipment,
          companyId: 'company-1',
        );
        expect(beforeLabel.fold((_) => null, (e) => e.single.rate.amount), 150);

        await tester.enterText(
          find.byKey(const Key('entry_label_field')),
          'Supplier B',
        );
        await tester.tap(
          find.byKey(const Key('entry_label_dialog_save_button')),
        );
        await tester.pumpAndSettle();

        final afterLabel = await repository.search(
          'Backhoe',
          category: CostItemType.equipment,
          companyId: 'company-1',
        );
        expect(
          afterLabel.fold(
            (_) => null,
            (e) => e.map((entry) => entry.rate.amount).toSet(),
          ),
          {150, 160},
        );
      },
    );

    testWidgets('the hint before a save names the rate and the equipment', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      await typeSavableRate(tester, name: 'Excavator');

      expect(
        hintText(tester),
        l10n.equipmentSaveAsMyRateHelperText(
          '\$150.00',
          l10n.yourRatesDaySuffix,
          l10n.yourRatesName,
          'an',
          'excavator',
        ),
      );
    });

    testWidgets('a Day rate of 0 offers no save link or hint', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await typeSavableRate(tester, rate: '0');

      expect(find.byKey(const Key('save_as_my_rate_link')), findsNothing);
      expect(
        find.byKey(const Key('save_as_my_rate_helper_text')),
        findsNothing,
      );
    });

    testWidgets('a Job amount of 0 offers no save link or hint', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('job_method_chip')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        'Dumpster',
      );
      await tester.pump();

      await tester.enterText(find.byKey(const Key('amount_field')), '0');
      await tester.pump();

      expect(find.byKey(const Key('save_as_my_rate_link')), findsNothing);
      expect(
        find.byKey(const Key('save_as_my_rate_helper_text')),
        findsNothing,
      );
    });

    testWidgets('saves the equipment name without the spaces around it', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      await typeSavableRate(tester, name: '  backhoe ');

      await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
      await tester.pumpAndSettle();

      final saved = await Modular.get<YourRatesRepository>().search(
        'backhoe',
        category: CostItemType.equipment,
        companyId: 'company-1',
      );
      expect(saved.fold((_) => null, (e) => e.single.itemName), 'backhoe');
    });

    testWidgets('saving a Job-priced rate succeeds without a label prompt', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('job_method_chip')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        'Dumpster',
      );
      await tester.pump();
      await tester.enterText(find.byKey(const Key('amount_field')), '500');
      await tester.pump();

      await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('entry_label_dialog_title')), findsNothing);
      expect(find.byKey(const Key('save_as_my_rate_link')), findsNothing);

      final repository = Modular.get<YourRatesRepository>();
      final saved = await repository.search(
        'Dumpster',
        category: CostItemType.equipment,
        companyId: 'company-1',
      );
      expect(
        saved.fold((_) => null, (e) => e.single.equipmentMethod),
        EquipmentPricingMethod.job,
      );
      expect(saved.fold((_) => null, (e) => e.single.rate.amount), 500);
    });

    testWidgets('Cancel dismisses the entry-label dialog without saving', (
      tester,
    ) async {
      await seedRate(
        itemName: 'Backhoe',
        amount: 100,
        method: EquipmentPricingMethod.day,
        entryLabel: 'Supplier A',
      );
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        'Backhoe',
      );
      await tester.pump();
      await tester.enterText(find.byKey(const Key('rate_field')), '150');
      await tester.pump();

      await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('entry_label_dialog_title')), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('entry_label_dialog_cancel_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('entry_label_dialog_title')), findsNothing);
      expect(find.byKey(const Key('save_as_my_rate_error')), findsNothing);
      expect(find.byKey(const Key('save_as_my_rate_link')), findsOneWidget);

      final repository = Modular.get<YourRatesRepository>();
      final saved = await repository.search(
        'Backhoe',
        category: CostItemType.equipment,
        companyId: 'company-1',
      );
      // Still just the one seeded row — the cancelled retry never reached
      // the repository.
      expect(saved.fold((_) => null, (e) => e.length), 1);
    });

    testWidgets('a double tap on "Save as my rate" only produces one save '
        '(droppable transformer)', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        'Backhoe',
      );
      await tester.pump();
      await tester.enterText(find.byKey(const Key('rate_field')), '150');
      await tester.pump();

      database.getAllGate = Completer();

      // Both taps fire before the first save's (delayed) repository call
      // resolves, so the second must be dropped by YourRatesBloc's
      // _droppable() transformer rather than queued or restarted.
      await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
      await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
      await tester.pump();

      database.getAllGate!.complete();
      await tester.pumpAndSettle();

      expect(database.insertedRows, hasLength(1));
      expect(find.byKey(const Key('save_as_my_rate_link')), findsNothing);

      final repository = Modular.get<YourRatesRepository>();
      final saved = await repository.search(
        'Backhoe',
        category: CostItemType.equipment,
        companyId: 'company-1',
      );
      expect(saved.fold((_) => null, (e) => e.length), 1);
    });

    testWidgets('hides "Save as my rate" when the equipment name is empty', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('rate_field')), '150');
      await tester.pump();

      expect(find.byKey(const Key('save_as_my_rate_link')), findsNothing);
      expect(
        find.byKey(const Key('save_as_my_rate_helper_text')),
        findsNothing,
      );
    });
  });

  group('EquipmentCostFormFields — pasted amounts and decimal commas', () {
    const rateField = 'rate_field';
    const amountField = 'amount_field';
    const deliveryField = 'delivery_fee_field';

    final moneyFields = <String, Future<void> Function(WidgetTester)>{
      rateField: (tester) async {},
      amountField: (tester) async {
        await tester.tap(find.byKey(const Key('job_method_chip')));
        await tester.pump();
      },
      deliveryField: expandDeliveryField,
    };

    String fieldText(WidgetTester tester, String fieldKey) => tester
        .widget<CoreUnderlineTextField>(find.byKey(Key(fieldKey)))
        .controller!
        .text;

    Finder limitHint(String fieldKey) => fieldKey == deliveryField
        ? find.byKey(const Key('delivery_fee_limit_hint'))
        : find.byKey(const Key('rate_decimals_limit_hint'));

    Future<void> openField(WidgetTester tester, String fieldKey) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      await moneyFields[fieldKey]!(tester);
    }

    Future<void> paste(
      WidgetTester tester,
      String fieldKey,
      String pasted,
    ) async {
      await tester.enterText(find.byKey(Key(fieldKey)), pasted);
      await tester.pump();
    }

    testWidgets('the rate hint is announced when it appears', (tester) async {
      final semantics = tester.ensureSemantics();
      await openField(tester, rateField);

      await paste(tester, rateField, '85.555');

      final node = tester.getSemantics(limitHint(rateField));
      expect(node.flagsCollection.isLiveRegion, isTrue);
      expect(node.label, contains(l10n.equipmentRateDecimalsLimitHint));
      semantics.dispose();
    });

    for (final fieldKey in [rateField, amountField]) {
      testWidgets('$fieldKey refuses a pasted 12,50 and shows the hint', (
        tester,
      ) async {
        await openField(tester, fieldKey);

        await paste(tester, fieldKey, '12,50');

        expect(fieldText(tester, fieldKey), '');
        expect(limitHint(fieldKey), findsOneWidget);
      });
    }

    testWidgets('delivery refuses a pasted 12,50 and says what it takes', (
      tester,
    ) async {
      await openField(tester, deliveryField);

      await paste(tester, deliveryField, '12,50');

      expect(fieldText(tester, deliveryField), '');
      expect(
        find.byKey(const Key('delivery_fee_refused_hint')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('delivery_fee_limit_hint')), findsNothing);
      expect(find.text(l10n.equipmentDeliveryRefusedKeyHint), findsOneWidget);
    });

    testWidgets('delivery keeps the largest-fee hint above the limit', (
      tester,
    ) async {
      await openField(tester, deliveryField);

      await paste(tester, deliveryField, '1000000');

      expect(find.byKey(const Key('delivery_fee_limit_hint')), findsOneWidget);
      expect(find.byKey(const Key('delivery_fee_refused_hint')), findsNothing);
    });

    testWidgets('the hint names the field it is under', (tester) async {
      await openField(tester, rateField);
      await paste(tester, rateField, '85.555');
      expect(find.text(l10n.equipmentRateDecimalsLimitHint), findsOneWidget);

      await openField(tester, amountField);
      await paste(tester, amountField, '85.555');
      expect(find.text(l10n.equipmentAmountDecimalsLimitHint), findsOneWidget);
    });

    testWidgets('the rate takes an amount above the delivery ceiling', (
      tester,
    ) async {
      await openField(tester, rateField);

      await paste(tester, rateField, '1000000');

      expect(fieldText(tester, rateField), '1000000');
      expect(limitHint(rateField), findsNothing);
    });

    for (final fieldKey in moneyFields.keys) {
      group(fieldKey, () {
        testWidgets(r'pasting $1,250.00 fills 1250.00', (tester) async {
          await openField(tester, fieldKey);

          await paste(tester, fieldKey, r'$1,250.00');

          expect(fieldText(tester, fieldKey), '1250.00');
          expect(limitHint(fieldKey), findsNothing);
        });

        testWidgets('pasting 1,250.00 fills 1250.00', (tester) async {
          await openField(tester, fieldKey);

          await paste(tester, fieldKey, '1,250.00');

          expect(fieldText(tester, fieldKey), '1250.00');
        });

        testWidgets('pasting a value with a leading space fills 85', (
          tester,
        ) async {
          await openField(tester, fieldKey);

          await paste(tester, fieldKey, ' 85');

          expect(fieldText(tester, fieldKey), '85');
        });

        testWidgets('pasting 85.555 is refused and shows the hint', (
          tester,
        ) async {
          await openField(tester, fieldKey);
          await paste(tester, fieldKey, '85');

          await paste(tester, fieldKey, '85.555');

          expect(fieldText(tester, fieldKey), '85');
          expect(limitHint(fieldKey), findsOneWidget);
        });

        testWidgets('the hint goes when the user deletes a digit', (
          tester,
        ) async {
          await openField(tester, fieldKey);
          await paste(tester, fieldKey, '85.55');
          await paste(tester, fieldKey, '85.555');
          expect(limitHint(fieldKey), findsOneWidget);

          await paste(tester, fieldKey, '85.5');

          expect(limitHint(fieldKey), findsNothing);
        });

        testWidgets('the hint goes when the field loses focus', (tester) async {
          await openField(tester, fieldKey);
          await tester.tap(find.byKey(Key(fieldKey)));
          await tester.pump();
          await paste(tester, fieldKey, '85.555');
          expect(limitHint(fieldKey), findsOneWidget);

          await tester.tap(find.byKey(const Key('equipment_name_field')));
          await tester.pumpAndSettle();

          expect(limitHint(fieldKey), findsNothing);
        });

        testWidgets('on a decimal-comma phone, typing 8,50 gives 8.50', (
          tester,
        ) async {
          tester.platformDispatcher.localeTestValue = const Locale('de', 'DE');
          addTearDown(tester.platformDispatcher.clearLocaleTestValue);
          await openField(tester, fieldKey);

          await paste(tester, fieldKey, '8,50');

          expect(fieldText(tester, fieldKey), '8.50');
          expect(limitHint(fieldKey), findsNothing);
        });

        testWidgets(
          'on a decimal-comma phone, 1.250,00 is read as 1250.00 and 8,555 '
          'is refused with the hint',
          (tester) async {
            tester.platformDispatcher.localeTestValue = const Locale(
              'de',
              'DE',
            );
            addTearDown(tester.platformDispatcher.clearLocaleTestValue);
            await openField(tester, fieldKey);

            await paste(tester, fieldKey, '1.250,00');
            expect(fieldText(tester, fieldKey), '1250.00');

            await paste(tester, fieldKey, '8,555');
            expect(fieldText(tester, fieldKey), '1250.00');
            expect(limitHint(fieldKey), findsOneWidget);
          },
        );
      });
    }
  });

  group('EquipmentCostFormFields — Not kept message', () {
    const itemName = 'Mini excavator';
    const userId = 'user-1';
    const companyId = 'company-1';
    final refusalId = YourRateRefusalKey.of(
      userId: userId,
      companyId: companyId,
      category: 'equipment',
      itemName: itemName,
      equipmentMethod: 'job',
    );

    void refuse({double? accepted = 400.0}) {
      database.seedRefusal({
        'id': refusalId,
        'user_id': userId,
        'company_id': companyId,
        'category': 'equipment',
        'refused_row_id': 'refused-row',
        'item_name': itemName,
        'equipment_method': 'job',
        'refused_amount': 450.0,
        'accepted_amount': accepted,
        'shown_at': null,
      });
    }

    void keepOnLine() {
      fakeSupabase.addTableData(DatabaseConstants.costItemsTable, [
        {
          ...CostItemTestDataMapFactory.createEquipmentItemData(
            itemName: itemName,
            pricingMethod: 'job',
            jobAmount: 450.0,
          ),
          'cost_estimates': {
            'estimate_name': 'Bedroom 2',
            'projects': {'owning_company_id': 'company-1'},
          },
        },
      ]);
    }

    Future<void> pickItemOnJob(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('job_method_chip')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        itemName,
      );
      await tester.pumpAndSettle();
    }

    String noticeText(WidgetTester tester) => tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(const Key('refused_default_notice')),
            matching: find.byType(Text),
          ),
        )
        .data!;

    testWidgets('names the refused price, the default and the estimate', (
      tester,
    ) async {
      refuse();
      keepOnLine();
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await pickItemOnJob(tester);

      expect(
        noticeText(tester),
        'Your new default, \$450.00, was not saved. '
        'Your default is still \$400.00. Bedroom 2 still uses \$450.00.',
      );
    });

    testWidgets('leaves out the last sentence when no line keeps the price', (
      tester,
    ) async {
      refuse();
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await pickItemOnJob(tester);

      expect(
        noticeText(tester),
        'Your new default, \$450.00, was not saved. '
        'Your default is still \$400.00.',
      );
    });

    testWidgets('leaves out the middle sentence when the server never '
        'accepted a price', (tester) async {
      refuse(accepted: null);
      keepOnLine();
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await pickItemOnJob(tester);

      expect(
        noticeText(tester),
        'Your new default, \$450.00, was not saved. '
        'Bedroom 2 still uses \$450.00.',
      );
    });

    testWidgets('shows nothing for an item the server did not refuse', (
      tester,
    ) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await pickItemOnJob(tester);

      expect(find.byKey(const Key('refused_default_notice')), findsNothing);
    });

    testWidgets('takes the place of the save hint but keeps the save link', (
      tester,
    ) async {
      refuse();
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await pickItemOnJob(tester);
      await tester.enterText(find.byKey(const Key('amount_field')), '500');
      await tester.pump();

      expect(find.byKey(const Key('refused_default_notice')), findsOneWidget);
      expect(
        find.byKey(const Key('save_as_my_rate_helper_text')),
        findsNothing,
      );
      expect(find.byKey(const Key('save_as_my_rate_link')), findsOneWidget);
    });

    testWidgets('appears at once when the server refuses while the form is '
        'open', (tester) async {
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      await pickItemOnJob(tester);
      expect(find.byKey(const Key('refused_default_notice')), findsNothing);

      refuse();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('refused_default_notice')), findsOneWidget);
    });

    testWidgets('stays while the form is open after it was shown', (
      tester,
    ) async {
      refuse();
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      await pickItemOnJob(tester);

      await tester.enterText(find.byKey(const Key('amount_field')), '500');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('refused_default_notice')), findsOneWidget);
    });

    testWidgets('shows once per item, also on the next form', (tester) async {
      refuse();
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      await pickItemOnJob(tester);
      expect(find.byKey(const Key('refused_default_notice')), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      await pickItemOnJob(tester);

      expect(find.byKey(const Key('refused_default_notice')), findsNothing);
    });

    testWidgets('is recorded as shown once it is drawn', (tester) async {
      refuse();
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();

      await pickItemOnJob(tester);

      expect(database.refusalRow(refusalId)!['shown_at'], isNotNull);
    });

    testWidgets('on a recalled rate, sits 8 dp under the saved rate header', (
      tester,
    ) async {
      refuse();
      await tester.pumpWidget(
        makeWidget(
          initialRateEntry: YourRateEntry(
            id: 'rate-1',
            companyId: 'company-1',
            itemName: itemName,
            category: CostItemType.equipment,
            rate: const Money(amount: 400),
            savedAt: DateTime(2026, 1, 1),
            equipmentMethod: EquipmentPricingMethod.job,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final subtitleBottom = tester
          .getBottomLeft(find.byKey(const Key('recalled_rate_subtitle')))
          .dy;
      final noticeTop = tester
          .getTopLeft(find.byKey(const Key('refused_default_notice')))
          .dy;
      expect(noticeTop - subtitleBottom, CoreSpacing.space2);
    });

    testWidgets(
      'is not recorded as shown when the estimate lookup then fails',
      (tester) async {
        refuse();
        keepOnLine();
        await Modular.get<CurrentCompanyResolver>().resolve();
        fakeSupabase
          ..shouldDelayOperations = true
          ..completer = Completer<void>();
        await tester.pumpWidget(makeWidget());
        await tester.pumpAndSettle();
        await pickItemOnJob(tester);
        expect(find.byKey(const Key('refused_default_notice')), findsOneWidget);

        fakeSupabase.shouldThrowOnSelectMatch = true;
        fakeSupabase.completer!.complete();
        await tester.pumpAndSettle();

        expect(database.refusalRow(refusalId)!['shown_at'], isNull);
      },
    );

    testWidgets('goes when a new default is saved for the item', (
      tester,
    ) async {
      refuse();
      await tester.pumpWidget(makeWidget());
      await tester.pumpAndSettle();
      await pickItemOnJob(tester);

      await Modular.get<YourRateRefusalDataSource>().deleteRefusalByItem(
        userId: userId,
        companyId: companyId,
        category: 'equipment',
        itemName: itemName,
        equipmentMethod: 'job',
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('refused_default_notice')), findsNothing);
    });
  });
}
