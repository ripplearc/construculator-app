import 'dart:async';
import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/your_rates_repository.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/equipment_cost_form_bloc/equipment_cost_form_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/your_rates_bloc/your_rates_bloc.dart';
import 'package:construculator/features/estimation/presentation/widgets/confirmation_dialog.dart';
import 'package:construculator/features/estimation/presentation/widgets/equipment_cost_form_fields.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/company/domain/current_company_resolver.dart';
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

import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/fake_your_rates_database.dart';
import '../../../utils/screenshot/font_loader.dart';
import '../../../utils/start_test_session.dart';
import '../helpers/cost_item_test_data_map_factory.dart';

void main() {
  const size = Size(390.0, 600.0);
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSupabaseWrapper fakeSupabase;
  late FakeYourRatesDatabase database;

  setUpAll(() {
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
  });

  setUp(() async {
    fakeSupabase.reset();
    fakeSupabase.setCurrentUser(
      FakeUser(id: 'user-1', createdAt: '2026-01-01T00:00:00.000Z'),
    );
    database.reset();
    Modular.get<CurrentCompanyResolver>().clearCache();
    fakeSupabase.setRpcResponse(
      DatabaseConstants.getMyCompanyIdRpcFunction,
      'company-1',
    );
    await loadAppFontsAll();
  });

  Future<void> pumpWidget({
    required WidgetTester tester,
    required ThemeData theme,
    bool fromCostFile = false,
    YourRateEntry? initialRateEntry,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: BlocProvider<EquipmentCostFormBloc>(
            create: (_) => Modular.get<EquipmentCostFormBloc>(),
            child: EquipmentCostFormFields(
              fromCostFile: fromCostFile,
              yourRatesBlocFactory: () => Modular.get<YourRatesBloc>(),
              clock: FakeClockImpl(),
              initialRateEntry: initialRateEntry,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  YourRateEntry savedRate(
    String name,
    double amount,
    EquipmentPricingMethod method,
  ) => YourRateEntry(
    id: 'rate-1',
    companyId: 'company-1',
    itemName: name,
    category: CostItemType.equipment,
    rate: Money(amount: amount),
    savedAt: DateTime(2026, 1, 1),
    equipmentMethod: method,
  );

  screenshotThemeGroups('EquipmentCostFormFields Screenshot Tests', (
    theme,
    suffix,
  ) {
    testWidgets('renders manually mode with Day selected by default', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(tester: tester, theme: theme);
      await expectLater(
        find.byType(EquipmentCostFormFields),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/${size.width}x${size.height}/manually_day$suffix.png',
        ),
      );
    });

    testWidgets('renders manually mode with Job selected', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(tester: tester, theme: theme);
      await tester.tap(find.byKey(const Key('job_method_chip')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(EquipmentCostFormFields),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/${size.width}x${size.height}/manually_job$suffix.png',
        ),
      );
    });

    testWidgets('renders the Not kept message above the amount', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      database.seedRefusal({
        'id': YourRateRefusalKey.of(
          userId: 'user-1',
          companyId: 'company-1',
          category: 'equipment',
          itemName: 'Dumpster — 30 yd',
          equipmentMethod: 'job',
        ),
        'user_id': 'user-1',
        'company_id': 'company-1',
        'category': 'equipment',
        'refused_row_id': 'refused-row',
        'item_name': 'Dumpster — 30 yd',
        'equipment_method': 'job',
        'refused_amount': 450.0,
        'accepted_amount': 400.0,
        'shown_at': null,
      });
      database.seedRows([
        {
          'id': 'rate-1',
          'company_id': 'company-1',
          'category': 'equipment',
          'item_name': 'Dumpster — 30 yd',
          'rate_amount': 400,
          'rate_currency': 'USD',
          'equipment_method': 'job',
          'saved_at': DateTime(2026, 1, 1).toIso8601String(),
        },
      ]);
      fakeSupabase.addTableData(DatabaseConstants.costItemsTable, [
        {
          ...CostItemTestDataMapFactory.createEquipmentItemData(
            itemName: 'Dumpster — 30 yd',
            pricingMethod: 'job',
            jobAmount: 450.0,
          ),
          'cost_estimates': {
            'estimate_name': 'Bedroom 2',
            'projects': {'owning_company_id': 'company-1'},
          },
        },
      ]);
      await pumpWidget(
        tester: tester,
        theme: theme,
        initialRateEntry: savedRate(
          'Dumpster — 30 yd',
          400.0,
          EquipmentPricingMethod.job,
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(EquipmentCostFormFields),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/${size.width}x${size.height}/refused_default_notice$suffix.png',
        ),
      );
    });

    testWidgets('renders the days suffix right next to a typed duration', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(tester: tester, theme: theme);
      await tester.enterText(find.byKey(const Key('duration_field')), '4');
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(EquipmentCostFormFields),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/${size.width}x${size.height}/manually_duration_typed$suffix.png',
        ),
      );
    });

    testWidgets('renders a very long duration without overflowing', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(tester: tester, theme: theme);
      await tester.enterText(
        find.byKey(const Key('duration_field')),
        '1234567890' * 3,
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(EquipmentCostFormFields),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/${size.width}x${size.height}/manually_duration_long$suffix.png',
        ),
      );
    });

    Future<void> expectFieldsGolden(
      WidgetTester tester,
      String name,
      suffix,
    ) => expectLater(
      find.byType(EquipmentCostFormFields),
      matchesGoldenFile(
        'goldens/equipment_cost_form_fields/${size.width}x${size.height}/$name$suffix.png',
      ),
    );

    testWidgets('renders the Delivery panel open with a fee typed', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(tester: tester, theme: theme);
      await tester.tap(find.byKey(const Key('delivery_fee_row')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('delivery_fee_field')), '85');
      await tester.pumpAndSettle();
      await expectFieldsGolden(tester, 'delivery_open_fee', suffix);
    });

    testWidgets('renders the Delivery fee at the limit with its hint', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(tester: tester, theme: theme);
      await tester.tap(find.byKey(const Key('delivery_fee_row')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('delivery_fee_field')),
        '100000',
      );
      await tester.enterText(
        find.byKey(const Key('delivery_fee_field')),
        '1000000',
      );
      await tester.pumpAndSettle();
      await expectFieldsGolden(tester, 'delivery_limit_hint', suffix);
    });

    testWidgets(
      'renders the Rate field refusing a third decimal with its hint',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        await pumpWidget(tester: tester, theme: theme);
        await tester.enterText(find.byKey(const Key('rate_field')), '85.55');
        await tester.pump();
        await tester.enterText(find.byKey(const Key('rate_field')), '85.555');
        await tester.pumpAndSettle();
        await expectFieldsGolden(tester, 'rate_decimals_limit_hint', suffix);
      },
    );

    testWidgets('renders the Delivery panel with the Note field filled', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(tester: tester, theme: theme);
      await tester.tap(find.byKey(const Key('delivery_fee_row')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('delivery_fee_field')), '85');
      await tester.enterText(
        find.byKey(const Key('delivery_note_field')),
        'Crane truck, call on arrival',
      );
      await tester.pumpAndSettle();
      await expectFieldsGolden(tester, 'delivery_open_note', suffix);
    });

    testWidgets('renders the Delivery row folded with a fee', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(tester: tester, theme: theme);
      await tester.tap(find.byKey(const Key('delivery_fee_row')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('delivery_fee_field')), '85');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('equipment_name_field')));
      await tester.pumpAndSettle();
      await expectFieldsGolden(tester, 'delivery_folded_fee', suffix);
    });

    Future<void> typeSavableRate(WidgetTester tester) async {
      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        'Mini excavator',
      );
      await tester.enterText(find.byKey(const Key('rate_field')), '145');
      await tester.pumpAndSettle();
    }

    testWidgets('renders the hint under the Rate row before a save', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(tester: tester, theme: theme);
      await typeSavableRate(tester);
      await expectLater(
        find.byType(EquipmentCostFormFields),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/${size.width}x${size.height}/save_hint$suffix.png',
        ),
      );
    });

    testWidgets('renders the saved hint once the rate is saved', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(tester: tester, theme: theme);
      await typeSavableRate(tester);
      await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(EquipmentCostFormFields),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/${size.width}x${size.height}/save_saved$suffix.png',
        ),
      );
    });

    testWidgets('renders the link in the disabled colour while the rate saves', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(tester: tester, theme: theme);
      await typeSavableRate(tester);
      database.getAllGate = Completer();
      await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
      await tester.pump();
      await expectLater(
        find.byType(EquipmentCostFormFields),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/${size.width}x${size.height}/save_saving$suffix.png',
        ),
      );
      database.getAllGate!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('renders the error line when the rate was not saved', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      database.executeError = StateError('disk full');
      await pumpWidget(tester: tester, theme: theme);
      await typeSavableRate(tester);
      await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(EquipmentCostFormFields),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/${size.width}x${size.height}/save_failed$suffix.png',
        ),
      );
    });

    testWidgets('renders the Name this rate dialog', (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1.0;
      database.seedRows([
        {
          'id': 'rate-1',
          'company_id': 'company-1',
          'category': 'equipment',
          'item_name': 'Mini excavator',
          'rate_amount': 120,
          'rate_currency': 'USD',
          'equipment_method': 'day',
          'entry_label': 'Supplier A',
          'saved_at': DateTime(2026, 1, 1).toIso8601String(),
        },
      ]);
      await pumpWidget(tester: tester, theme: theme);
      await typeSavableRate(tester);
      await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/390.0x800.0/entry_label_dialog$suffix.png',
        ),
      );
    });

    testWidgets('renders the Name this rate dialog with the label taken', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1.0;
      database.seedRows([
        {
          'id': 'rate-1',
          'company_id': 'company-1',
          'category': 'equipment',
          'item_name': 'Mini excavator',
          'rate_amount': 120,
          'rate_currency': 'USD',
          'equipment_method': 'day',
          'entry_label': 'Supplier A',
          'saved_at': DateTime(2026, 1, 1).toIso8601String(),
        },
      ]);
      await pumpWidget(tester: tester, theme: theme);
      await typeSavableRate(tester);
      await tester.tap(find.byKey(const Key('save_as_my_rate_link')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('entry_label_field')),
        'Supplier A',
      );
      await tester.tap(find.byKey(const Key('entry_label_dialog_save_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ConfirmationDialog.secondaryButtonKey));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/390.0x800.0/entry_label_dialog_taken$suffix.png',
        ),
      );
    });

    testWidgets('renders the big-fee question for an outsized delivery fee', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(tester: tester, theme: theme);
      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        'Mini excavator',
      );
      await tester.enterText(find.byKey(const Key('duration_field')), '4');
      await tester.enterText(find.byKey(const Key('rate_field')), '145');
      await tester.tap(find.byKey(const Key('delivery_fee_row')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('delivery_fee_field')),
        '8500',
      );
      await tester.pumpAndSettle();
      BlocProvider.of<EquipmentCostFormBloc>(
        tester.element(find.byType(EquipmentCostFormFields)),
      ).add(const EquipmentCostSubmittedEvent(estimateId: 'estimate-1'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/390.0x800.0/outsized_fee_dialog$suffix.png',
        ),
      );
    });

    testWidgets('renders manually mode with duration error', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(tester: tester, theme: theme);
      await tester.enterText(find.byKey(const Key('duration_field')), '0');
      await tester.pumpAndSettle();
      final focus = FocusManager.instance.primaryFocus;
      expect(focus, isNotNull);
      focus!.unfocus();
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(EquipmentCostFormFields),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/${size.width}x${size.height}/manually_duration_error$suffix.png',
        ),
      );
    });

    testWidgets('renders from cost file mode', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(tester: tester, fromCostFile: true, theme: theme);
      await expectLater(
        find.byType(EquipmentCostFormFields),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/${size.width}x${size.height}/from_cost_file$suffix.png',
        ),
      );
    });

    testWidgets(
      'renders the Save as my default link and helper text once a rate is '
      'typed (Figma node 66342:178091, cuj6-equip-5-verify)',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        await pumpWidget(tester: tester, theme: theme);
        await tester.enterText(
          find.byKey(const Key('equipment_name_field')),
          'Mini excavator',
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('rate_field')), '145');
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(EquipmentCostFormFields),
          matchesGoldenFile(
            'goldens/equipment_cost_form_fields/${size.width}x${size.height}/manually_save_as_my_rate$suffix.png',
          ),
        );
      },
    );

    testWidgets(
      'renders manually mode with no red error after clearing item type '
      '(empty fields never show a red error, per product decision)',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        await pumpWidget(tester: tester, theme: theme);
        await tester.enterText(
          find.byKey(const Key('equipment_name_field')),
          'x',
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('equipment_name_field')),
          '',
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(EquipmentCostFormFields),
          matchesGoldenFile(
            'goldens/equipment_cost_form_fields/${size.width}x${size.height}/manually_name_cleared$suffix.png',
          ),
        );
      },
    );

    // CA-1146: CUJ 6 Sub-flow B (saved day rate) — Figma's B2 confirmation
    // (node 66337:158600), a compact Title/Subtitle header with Duration as
    // the only editable field, replacing the full entry form.
    testWidgets('renders the recalled-day-rate confirmation (B2)', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(
        tester: tester,
        theme: theme,
        initialRateEntry: savedRate(
          'Scissor lift — 19ft',
          120,
          EquipmentPricingMethod.day,
        ),
      );
      await expectLater(
        find.byType(EquipmentCostFormFields),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/${size.width}x${size.height}/recalled_day_rate$suffix.png',
        ),
      );
    });

    // CA-1146: CUJ 6 Sub-flow C (saved job price) — Figma's C2 confirmation
    // (node 66337:159434), the same compact header shape with Amount as the
    // only editable field, pre-filled from the recalled price.
    testWidgets('renders the recalled-job-price confirmation (C2)', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(
        tester: tester,
        theme: theme,
        initialRateEntry: savedRate(
          'Dumpster — 30 yd',
          400,
          EquipmentPricingMethod.job,
        ),
      );
      await expectLater(
        find.byType(EquipmentCostFormFields),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/${size.width}x${size.height}/recalled_job_price$suffix.png',
        ),
      );
    });

    testWidgets(
      'greys out the Save button of an edited amount while the default saves',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        await pumpWidget(
          tester: tester,
          theme: theme,
          initialRateEntry: savedRate(
            'Dumpster — 30 yd',
            400,
            EquipmentPricingMethod.job,
          ),
        );
        await tester.enterText(find.byKey(const Key('amount_field')), '450');
        FocusManager.instance.primaryFocus!.unfocus();
        await tester.pumpAndSettle();
        database.getAllGate = Completer();
        await tester.tap(find.byKey(const Key('save_recalled_amount_button')));
        await tester.pump();
        await expectLater(
          find.byType(EquipmentCostFormFields),
          matchesGoldenFile(
            'goldens/equipment_cost_form_fields/${size.width}x${size.height}/recalled_job_price_saving$suffix.png',
          ),
        );
        database.getAllGate!.complete();
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'keeps the compact saved-rate screen after the amount is edited',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        await pumpWidget(
          tester: tester,
          theme: theme,
          initialRateEntry: savedRate(
            'Dumpster — 30 yd',
            400,
            EquipmentPricingMethod.job,
          ),
        );
        await tester.enterText(find.byKey(const Key('amount_field')), '450');
        FocusManager.instance.primaryFocus!.unfocus();
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(EquipmentCostFormFields),
          matchesGoldenFile(
            'goldens/equipment_cost_form_fields/${size.width}x${size.height}/recalled_job_price_edited$suffix.png',
          ),
        );
      },
    );

    testWidgets('renders the saved job price default (X1b)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(
        tester: tester,
        theme: theme,
        initialRateEntry: savedRate(
          'Dumpster — 30 yd',
          400,
          EquipmentPricingMethod.job,
        ),
      );
      await tester.enterText(find.byKey(const Key('amount_field')), '450');
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_recalled_amount_button')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(EquipmentCostFormFields),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/${size.width}x${size.height}/recalled_job_price_saved$suffix.png',
        ),
      );
    });

    testWidgets('keeps the full form after a look-up pick', (tester) async {
      final repository = Modular.get<YourRatesRepository>();
      await repository.save(
        savedRate('Mini excavator — 1.5 ton', 150, EquipmentPricingMethod.day),
      );
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(tester: tester, theme: theme);
      await tester.enterText(
        find.byKey(const Key('equipment_name_field')),
        'mini excavator 1.5t',
      );
      await tester.enterText(find.byKey(const Key('duration_field')), '4');
      await tester.tap(find.byKey(const Key('lookup_rate_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mini excavator — 1.5 ton'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('your_rates_use_button')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(EquipmentCostFormFields),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/${size.width}x${size.height}/rate_applied_from_lookup$suffix.png',
        ),
      );
    });

    testWidgets('renders the Replace your saved rate question (5r)', (
      tester,
    ) async {
      final dumpster = savedRate(
        'Dumpster — 30 yd',
        400,
        EquipmentPricingMethod.job,
      );
      await Modular.get<YourRatesRepository>().save(dumpster);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await pumpWidget(
        tester: tester,
        theme: theme,
        initialRateEntry: dumpster,
      );
      await tester.enterText(find.byKey(const Key('amount_field')), '450');
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_recalled_amount_button')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(ConfirmationDialog),
        matchesGoldenFile(
          'goldens/equipment_cost_form_fields/${size.width}x${size.height}/replace_saved_rate_dialog$suffix.png',
        ),
      );
    });
  });
}
