import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/material_cost_form_bloc/material_cost_form_bloc.dart';
import 'package:construculator/features/estimation/presentation/bloc/your_rates_bloc/your_rates_bloc.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_to_estimate_footer.dart';
import 'package:construculator/features/estimation/presentation/widgets/material_add_to_estimate_footer.dart';
import 'package:construculator/features/estimation/presentation/widgets/material_cost_form_fields.dart';
import 'package:construculator/features/estimation/presentation/widgets/number_pad_session.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../utils/a11y/a11y_guidelines.dart';
import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/screenshot/font_loader.dart';
import '../../../../utils/start_test_session.dart';
import '../../helpers/cost_line_test_items.dart';

void main() {
  setUpAll(() {
    Modular.init(
      EstimationModule(
        FakeAppBootstrapFactory.create(
          supabaseWrapper: FakeSupabaseWrapper(clock: FakeClockImpl()),
        ),
      ),
    );
    startTestSession();
  });

  tearDownAll(Modular.dispose);

  Widget makeWidget(
    ThemeData theme, {
    ValueNotifier<NumberPadSession?>? numberPad,
    MaterialCostItem? editedItem,
    UnfinishedCostLine? unfinishedLine,
  }) => MaterialApp(
    theme: theme,
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: BlocProvider<MaterialCostFormBloc>(
        create: (_) => Modular.get<MaterialCostFormBloc>(),
        child: Column(
          children: [
            Flexible(
              child: MaterialCostFormFields(
                yourRatesBlocFactory: Modular.get<YourRatesBloc>,
                clock: FakeClockImpl(),
                numberPad: numberPad,
                editedItem: editedItem,
                unfinishedLine: unfinishedLine,
              ),
            ),
            const MaterialAddToEstimateFooter(
              estimateId: 'estimate-1',
              estimateName: 'Bedroom 2',
              estimateTotal: 2093.02,
            ),
          ],
        ),
      ),
    ),
  );

  group('Material sheet – accessibility', () {
    for (final field in ['material_quantity_field', 'material_rate_field']) {
      testWidgets('a11y: with the app\'s own number pad, $field still meets '
          'tap target and label guidelines in both themes and reads as a '
          'text field', (tester) async {
        await setupA11yTest(tester);
        final numberPad = ValueNotifier<NumberPadSession?>(null);
        addTearDown(numberPad.dispose);

        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          (theme) => makeWidget(theme, numberPad: numberPad),
          find.byKey(Key(field)),
        );
        final handle = tester.ensureSemantics();
        final semantics = tester.getSemantics(
          find.descendant(
            of: find.byKey(Key(field)),
            matching: find.byType(EditableText),
          ),
        );
        expect(semantics.flagsCollection.isTextField, isTrue);
        expect(semantics.flagsCollection.isReadOnly, isFalse);
        handle.dispose();
      });
    }

    testWidgets('a11y: the closed waste row meets tap target and label '
        'guidelines in both themes and reads its value', (tester) async {
      await setupA11yTest(tester);
      final row = find.byKey(const Key('material_waste_row'));

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        makeWidget,
        row,
      );
      final handle = tester.ensureSemantics();
      expect(
        find.descendant(
          of: row,
          matching: find.bySemanticsLabel(RegExp(r'^Waste\W+10%$')),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('a11y: the Add note link meets tap target and label '
        'guidelines in both themes', (tester) async {
      await setupA11yTest(tester);

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        makeWidget,
        find.bySemanticsLabel('Add note'),
      );
    });

    testWidgets('a11y: the open waste and note fields read as text fields '
        'with their labels', (tester) async {
      await setupA11yTest(tester);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(makeWidget(CoreTheme.light()));
      await tester.tap(find.text('Waste 10%', findRichText: true));
      await tester.pumpAndSettle();

      final semantics = tester.getSemantics(
        find.descendant(
          of: find.byKey(const Key('material_waste_field')),
          matching: find.byType(EditableText),
        ),
      );
      expect(semantics.flagsCollection.isTextField, isTrue);
      expect(semantics.label, contains('Waste'));
      final note = tester.getSemantics(
        find.descendant(
          of: find.byKey(const Key('material_note_field')),
          matching: find.byType(EditableText),
        ),
      );
      expect(note.flagsCollection.isTextField, isTrue);
      expect(note.label, contains('Note'));
      handle.dispose();
    });

    group('a long name ending in "…"', () {
      final longName = ('Type-X fire-rated gypsum board ' * 4).substring(
        0,
        120,
      );
      Widget makeLongNameWidget(ThemeData theme) =>
          makeWidget(theme, editedItem: materialLine(name: longName));

      testWidgets('a11y: the name field meets tap target, label and contrast '
          'guidelines in both themes', (tester) async {
        await setupA11yTest(tester);

        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          makeLongNameWidget,
          find.byKey(const Key('material_name_field')),
        );
      });

      testWidgets('a11y: a screen reader reads the whole name once, as the '
          'field value', (tester) async {
        await setupA11yTest(tester);
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(makeLongNameWidget(createTestTheme()));
        await tester.pumpAndSettle();

        final semantics = tester.getSemantics(
          find.descendant(
            of: find.byKey(const Key('material_name_field')),
            matching: find.byType(EditableText),
          ),
        );
        expect(semantics.value, longName);
        expect(
          find.bySemanticsLabel(RegExp(RegExp.escape(longName))),
          findsNothing,
        );
        handle.dispose();
      });
    });

    group('a resumed unfinished line', () {
      final l10n = lookupAppLocalizations(const Locale('en'));
      final cases = [
        (
          name: 'a new line',
          line: unfinishedLine(),
          editedItem: null,
          quantity: '3',
          button: l10n.addToEstimateButton,
        ),
        (
          name: 'a change to a saved line',
          line: unfinishedLine(costItemId: 'm1', quantity: 20),
          editedItem: materialLine(
            id: 'm1',
            name: 'Interior paint',
            quantity: 12,
          ),
          quantity: '20',
          button: l10n.saveThisLineButton,
        ),
      ];

      String fieldText(WidgetTester tester, String key) => tester
          .widget<EditableText>(
            find.descendant(
              of: find.byKey(Key(key)),
              matching: find.byType(EditableText),
            ),
          )
          .controller
          .text;

      for (final resumed in cases) {
        Widget makeResumedWidget(ThemeData theme) => makeWidget(
          theme,
          editedItem: resumed.editedItem,
          unfinishedLine: resumed.line,
        );

        for (final (field, label, typed) in [
          ('material_name_field', l10n.materialNameLabel, 'Interior paint'),
          (
            'material_quantity_field',
            l10n.materialQuantityLabel,
            resumed.quantity,
          ),
          ('material_rate_field', l10n.materialRateLabel, '52'),
        ]) {
          testWidgets('a11y: for ${resumed.name}, the filled $field meets tap '
              'target and label guidelines in both themes and reads its '
              'label', (tester) async {
            await setupA11yTest(tester);

            await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
              tester,
              makeResumedWidget,
              find.byKey(Key(field)),
            );
            expect(fieldText(tester, field), typed);
            // The guideline counts a filled field's value as its label, so
            // this checks the label itself.
            final handle = tester.ensureSemantics();
            final semantics = tester.getSemantics(
              find.descendant(
                of: find.byKey(Key(field)),
                matching: find.byType(EditableText),
              ),
            );
            expect(semantics.label, label);
            handle.dispose();
          });
        }

        testWidgets('a11y: for ${resumed.name}, the ${resumed.button} button '
            'meets tap target and label guidelines in both themes', (
          tester,
        ) async {
          await setupA11yTest(tester);
          final button = find.byKey(AddToEstimateFooter.buttonKey);

          await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
            tester,
            makeResumedWidget,
            button,
          );
          final coreButton = tester.widget<CoreButton>(button);
          expect(coreButton.label, resumed.button);
          expect(coreButton.isDisabled, isFalse);
        });
      }
    });

    testWidgets('a11y: the unit button meets tap target and label guidelines '
        'in both themes', (tester) async {
      await setupA11yTest(tester);

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        makeWidget,
        find.byKey(const Key('material_unit_pill')),
      );
    });

    testWidgets('a11y: the disabled Add button meets tap target and label '
        'guidelines in both themes', (tester) async {
      await setupA11yTest(tester);

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        makeWidget,
        find.byKey(AddToEstimateFooter.buttonKey),
        // TODO: [CA-1257] re-enable once design fixes the 2.42:1 grey on the summary card. https://ripplearc.youtrack.cloud/issue/CA-1257
        checkTextContrast: false,
      );
    });

    testWidgets(
      'a11y: the unit button tells a screen reader to choose a unit',
      (tester) async {
        await setupA11yTest(tester);
        await tester.pumpWidget(makeWidget(createTestTheme()));
        await tester.pumpAndSettle();

        expect(
          tester
              .getSemantics(
                find.descendant(
                  of: find.byKey(const Key('material_unit_pill')),
                  matching: find.byType(GestureDetector),
                ),
              )
              .label,
          'Choose a unit',
        );
      },
    );

    testWidgets('a11y: the card reads the reason the button is disabled', (
      tester,
    ) async {
      await setupA11yTest(tester);
      await tester.pumpWidget(makeWidget(createTestTheme()));
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(find.byKey(AddToEstimateFooter.panelKey)).label,
        contains('Needs a name before it can total'),
      );
    });

    Future<void> showSampleRate(WidgetTester tester) async {
      await tester.enterText(
        find.byKey(const Key('material_name_field')),
        'Interior paint',
      );
      await tester.enterText(
        find.byKey(const Key('material_rate_field')),
        '52',
      );
      BlocProvider.of<MaterialCostFormBloc>(
        tester.element(find.byType(MaterialCostFormFields)),
      ).add(
        const MaterialSampleRatePicked(itemName: 'Interior paint', rate: 52),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a11y: Save as my default meets tap target and label '
        'guidelines in both themes', (tester) async {
      await setupA11yTest(tester);

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        makeWidget,
        find.byKey(const Key('save_as_default_link')),
        setupAfterPump: showSampleRate,
        // TODO: [CA-1257] re-enable once design fixes the 2.42:1 grey on the summary card. https://ripplearc.youtrack.cloud/issue/CA-1257
        checkTextContrast: false,
      );
    });

    testWidgets('a11y: Save as my default on a resumed sample rate meets tap '
        'target and label guidelines in both themes', (tester) async {
      await setupA11yTest(tester);

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        (theme) => makeWidget(
          theme,
          unfinishedLine: UnfinishedCostLine(
            category: CostItemType.material,
            estimateId: 'estimate-1',
            itemName: 'Interior paint · ProClassic',
            quantity: 3,
            unit: Unit.gallons,
            rate: 52,
            rateStatus: RateStatus.sampleRateUnverified,
            isFromSampleFile: true,
            typedSearchName: 'Interior paint',
            updatedAt: DateTime(2026, 11, 9),
          ),
        ),
        find.byKey(const Key('save_as_default_link')),
        // TODO: [CA-1257] re-enable once design fixes the 2.42:1 grey on the summary card. https://ripplearc.youtrack.cloud/issue/CA-1257
        checkTextContrast: false,
      );
    });

    testWidgets('a11y: Save as my default on a saved sample-rate line meets '
        'tap target, label and contrast guidelines in both themes', (
      tester,
    ) async {
      await setupA11yTest(tester);

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        (theme) => makeWidget(
          theme,
          editedItem: materialLine(
            name: 'Interior paint · ProClassic',
            typedSearchName: 'Interior paint',
            unit: Unit.gallons,
            unitPrice: 52,
            rateStatus: RateStatus.sampleRateUnverified,
          ),
        ),
        find.byKey(const Key('save_as_default_link')),
      );
    });

    testWidgets('a11y: the search button meets tap target and label '
        'guidelines in both themes', (tester) async {
      await setupA11yTest(tester);

      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        makeWidget,
        find.byKey(const Key('lookup_rate_button')),
        // TODO: [CA-1257] re-enable once design fixes the 2.42:1 grey on the summary card. https://ripplearc.youtrack.cloud/issue/CA-1257
        checkTextContrast: false,
      );
    });
  });
}
