import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/your_rates_bloc/your_rates_bloc.dart';
import 'package:construculator/features/estimation/presentation/widgets/your_rates_lookup_sheet.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/check/testing/fake_active_user_provider.dart';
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

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));
  final clock = FakeClockImpl(DateTime(2026, 1, 15));

  setUpAll(() {
    final supabase = FakeSupabaseWrapper(
      clock: clock,
    )..setRpcResponse(DatabaseConstants.getMyCompanyIdRpcFunction, 'company-1');
    Modular.init(
      EstimationModule(
        FakeAppBootstrapFactory.create(supabaseWrapper: supabase),
      ),
    );
    Modular.replaceInstance<ActiveUserProvider>(
      FakeActiveUserProvider(userIdOf: () => supabase.currentUser?.id),
    );
    startTestSession();
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(
      FakeYourRatesDatabase()..seedRows([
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
      ]),
    );
  });

  tearDownAll(Modular.dispose);

  Future<void> openSheet(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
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
      ),
    );
    await tester.tap(find.byKey(const Key('open_sheet')));
    await tester.pumpAndSettle();
  }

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
      await openSheet(tester);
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
      await openSheet(tester);
      await tester.ensureVisible(find.byKey(const Key('your_rate_row_rate-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('your_rate_row_rate-0')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(CoreSearchBox.textFieldKey));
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

      await openKeyboard(tester, 320);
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
}
