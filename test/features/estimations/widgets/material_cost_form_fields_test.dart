import 'dart:async';

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/sample_rate_row.dart';
import 'package:construculator/features/estimation/domain/repositories/last_used_unit_repository.dart';
import 'package:construculator/features/estimation/domain/repositories/your_rates_repository.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/material_cost_form_bloc/material_cost_form_bloc.dart';
import 'package:construculator/features/estimation/presentation/widgets/material_cost_form_fields.dart';
import 'package:construculator/features/estimation/presentation/widgets/number_pad_session.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_field_row.dart';
import 'package:construculator/features/estimation/presentation/widgets/tap_zone.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/company/domain/current_company_resolver.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/storage/interfaces/storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/fake_your_rates_database.dart';
import '../../../utils/start_test_session.dart';
import '../../../utils/your_rates_bloc_without_debounce.dart';
import '../helpers/cost_line_test_items.dart';

void main() {
  late FakeStorageService storage;
  late FakeAuthRepository auth;
  late LastUsedUnitRepository lastUsedUnits;
  late MaterialCostFormBloc bloc;
  late FakeSupabaseWrapper fakeSupabase;
  late FakeYourRatesDatabase database;

  final nameField = find.byKey(const Key('material_name_field'));
  final quantityField = find.byKey(const Key('material_quantity_field'));
  final rateField = find.byKey(const Key('material_rate_field'));
  final unitPill = find.byKey(const Key('material_unit_pill'));

  setUpAll(() {
    final clock = FakeClockImpl();
    storage = FakeStorageService();
    auth = FakeAuthRepository(clock: clock);
    fakeSupabase = FakeSupabaseWrapper(clock: clock);
    database = FakeYourRatesDatabase();
    Modular.init(
      EstimationModule(
        FakeAppBootstrapFactory.create(supabaseWrapper: fakeSupabase),
      ),
    );
    startTestSession();
    Modular.replaceInstance<StorageService>(storage);
    Modular.replaceInstance<AuthRepository>(auth);
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(database);
    lastUsedUnits = Modular.get<LastUsedUnitRepository>();
  });

  tearDownAll(Modular.dispose);

  setUp(() {
    storage.reset();
    auth.reset();
    database.reset();
    Modular.get<CurrentCompanyResolver>().clearCache();
    fakeSupabase.setRpcResponse(
      DatabaseConstants.getMyCompanyIdRpcFunction,
      'company-1',
    );
    auth.setCurrentCredentials(
      UserCredential(
        id: 'account-1',
        email: 'a@example.com',
        metadata: const {},
        createdAt: DateTime(2026),
      ),
    );
  });

  Future<void> pumpFields(
    WidgetTester tester, {
    ValueNotifier<NumberPadSession?>? numberPad,
    ThemeData? theme,
    Widget? trailing,
    YourRateEntry? initialRateEntry,
    String? initialName,
    List<LocalizationsDelegate<dynamic>> localizationsDelegates =
        AppLocalizations.localizationsDelegates,
    List<SampleRateRow> sampleRows = const [],
    MaterialCostItem? editedItem,
    double textScale = 1,
    ValueNotifier<double>? tallestFieldRow,
  }) async {
    bloc = Modular.get<MaterialCostFormBloc>();
    addTearDown(bloc.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? CoreTheme.light(),
        locale: const Locale('en'),
        localizationsDelegates: localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: Scaffold(
            body: BlocProvider<MaterialCostFormBloc>.value(
              value: bloc,
              child: MaterialCostFormFields(
                numberPad: numberPad,
                trailing: trailing,
                tallestFieldRow: tallestFieldRow,
                initialRateEntry: initialRateEntry,
                initialName: initialName,
                editedItem: editedItem,
                yourRatesBlocFactory: yourRatesBlocWithoutDebounce,
                clock: FakeClockImpl(),
                sampleRatesFor: (_) => sampleRows,
              ),
            ),
          ),
        ),
      ),
    );
  }

  String textOf(WidgetTester tester, Finder field) => tester
      .widget<TextField>(
        find.descendant(of: field, matching: find.byType(TextField)),
      )
      .controller!
      .text;

  Future<void> pickUnit(WidgetTester tester, Unit unit) async {
    await tester.tap(unitPill);
    await tester.pumpAndSettle();
    final option = find.byKey(Key('unit_option_${unit.name}'));
    await tester.ensureVisible(option);
    await tester.tap(option);
    await tester.pumpAndSettle();
  }

  Finder placeholderIn(Finder field) =>
      find.descendant(of: field, matching: find.text('Set your rate'));

  MaterialCostFormData dataOf() => bloc.state.data;

  group('focus line', () {
    Color? lineColor(WidgetTester tester, String field) => tester
        .widget<CoreDivider>(
          find.descendant(
            of: find.byKey(Key('material_${field}_row')),
            matching: find.byKey(SheetFieldRow.dividerKey),
          ),
        )
        .color;

    for (final field in ['name', 'quantity', 'rate']) {
      testWidgets('tapping the $field field turns only its line '
          'outlineHover', (tester) async {
        await pumpFields(tester);
        final colors = CoreTheme.light().coreColors;

        await tester.tap(find.byKey(Key('material_${field}_field')));
        await tester.pump();

        for (final other in ['name', 'quantity', 'rate']) {
          expect(
            lineColor(tester, other),
            other == field ? colors.outlineHover : colors.lineDarkOutline,
            reason: other,
          );
        }
      });
    }

    testWidgets('moving from the name field to the quantity field moves the '
        'line with it', (tester) async {
      await pumpFields(tester);
      final colors = CoreTheme.light().coreColors;
      await tester.tap(find.byKey(const Key('material_name_field')));
      await tester.pump();

      await tester.tap(find.byKey(const Key('material_quantity_field')));
      await tester.pumpAndSettle();

      expect(lineColor(tester, 'name'), colors.lineDarkOutline);
      expect(lineColor(tester, 'quantity'), colors.outlineHover);
    });
  });

  group('a field stays inside its row', () {
    for (final field in ['name', 'quantity']) {
      testWidgets('the $field field has a 48 dp tap area that ends at its '
          "row's line", (tester) async {
        await pumpFields(tester);

        final tapArea = tester.getRect(
          find.descendant(
            of: find.byKey(Key('material_${field}_field')),
            matching: find.byType(TextField),
          ),
        );
        final row = tester.getRect(find.byKey(Key('material_${field}_row')));
        final line = tester.getRect(
          find.descendant(
            of: find.byKey(Key('material_${field}_row')),
            matching: find.byKey(SheetFieldRow.dividerKey),
          ),
        );
        expect(tapArea.height, 48);
        expect(tapArea.bottom, lessThanOrEqualTo(line.top));
        expect(tapArea.top, greaterThanOrEqualTo(row.top));
      });
    }
  });
  double textEnd(WidgetTester tester) {
    late RenderEditable editable;
    void find(Element element) {
      final renderObject = element.renderObject;
      if (renderObject is RenderEditable) {
        editable = renderObject;
      } else {
        element.visitChildren(find);
      }
    }

    tester.element(rateField).visitChildren(find);
    final text = editable.text!.toPlainText();
    final glyphs = editable.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: text.length),
    );
    return editable.localToGlobal(Offset(glyphs.last.right, 0)).dx;
  }

  group('layout from Figma', () {
    Size rowSize(WidgetTester tester, String field) =>
        tester.getSize(find.byKey(Key('material_${field}_row')));

    testWidgets('the name row is 65 dp tall with its divider, as the '
        'storyboard field', (tester) async {
      await pumpFields(tester);

      expect(rowSize(tester, 'name').height, 64 + 1);
    });

    testWidgets('the quantity row is 73 dp tall with its divider: the 32 dp '
        'unit button with 4 dp above and 8 dp below', (tester) async {
      await pumpFields(tester);

      expect(rowSize(tester, 'quantity').height, 72 + 1);
    });

    testWidgets('the unit button is drawn 32 dp tall', (tester) async {
      await pumpFields(tester);

      final drawn = find.descendant(
        of: unitPill,
        matching: find.byType(DecoratedBox),
      );
      expect(tester.getSize(drawn.first).height, 32);
    });

    testWidgets('the unit button writes its unit in Body Small, 12 dp from '
        'its left edge, with the arrow 8 dp from its right edge', (
      tester,
    ) async {
      await pumpFields(tester);
      bloc.add(const MaterialUnitSelected(Unit.gallons));
      await tester.pump();

      final pill = tester.getRect(
        find
            .descendant(of: unitPill, matching: find.byType(DecoratedBox))
            .first,
      );
      final label = find.descendant(of: unitPill, matching: find.text('gal'));
      final arrow = tester.getRect(
        find.descendant(of: unitPill, matching: find.byType(CoreIconWidget)),
      );
      final small = CoreTheme.light()
          .extension<AppTypographyExtension>()!
          .bodySmallRegular;
      expect(tester.widget<Text>(label).style!.fontSize, small.fontSize);
      expect(tester.getRect(label).left - pill.left, 12);
      expect(pill.right - arrow.right, 8);
    });

    bool overflowsIn(WidgetTester tester, String row) {
      final rows = find.descendant(
        of: find.byKey(Key('material_${row}_row')),
        matching: find.byType(Row),
      );
      for (final element in rows.evaluate()) {
        final flex = element.renderObject! as RenderFlex;
        var childrenWidth = 0.0;
        flex.visitChildren(
          (child) => childrenWidth += (child as RenderBox).size.width,
        );
        if (childrenWidth > flex.size.width + precisionErrorTolerance) {
          return true;
        }
      }
      return false;
    }

    testWidgets('at 2.0 text on a 320 dp phone the name, quantity and rate '
        'rows fit, empty and with a typed rate', (tester) async {
      tester.view.physicalSize = const Size(320, 917);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpFields(tester, textScale: 2);
      // TODO: [CA-1563] expect no exception once the Waste row (CoreDetailsRow) fits at 2.0 text. https://ripplearc.youtrack.cloud/issue/CA-1563
      tester.takeException();

      for (final row in ['name', 'quantity', 'rate']) {
        expect(overflowsIn(tester, row), isFalse, reason: row);
      }
      final label = tester.getRect(find.text('Rate'));
      expect(tester.getRect(rateField).top, greaterThan(label.bottom));

      bloc.add(const MaterialUnitSelected(Unit.gallons));
      await tester.enterText(rateField, '52');
      await tester.pump();
      tester.takeException();

      expect(overflowsIn(tester, 'rate'), isFalse);
      expect(find.text('/gal'), findsOneWidget);
      expect(tester.getRect(rateField).top, greaterThan(label.bottom));
    });

    testWidgets('the placeholders are drawn in the body grey, not the '
        'disabled grey', (tester) async {
      await pumpFields(tester);

      for (final field in [nameField, quantityField, rateField]) {
        final decoration = tester
            .widget<TextField>(
              find.descendant(of: field, matching: find.byType(TextField)),
            )
            .decoration!;
        expect(
          decoration.hintStyle!.color,
          CoreTheme.light().coreColors.textBody,
        );
      }
    });

    testWidgets('the unit button follows a short quantity at 8 dp', (
      tester,
    ) async {
      await pumpFields(tester);
      await tester.enterText(quantityField, '7');
      await tester.pump();

      final field = tester.getRect(quantityField);
      expect(field.width, lessThan(20));
      expect(tester.getRect(unitPill).left - field.right, 8);
    });

    testWidgets('the unit after the rate is drawn in Body Small, as the '
        "frame's unit after a value", (tester) async {
      await pumpFields(tester);
      await tester.enterText(rateField, '52');
      bloc.add(const MaterialUnitSelected(Unit.gallons));
      await tester.pump();

      final small = CoreTheme.light()
          .extension<AppTypographyExtension>()!
          .bodySmallRegular;
      final style = tester.widget<Text>(find.text('/gal')).style!;
      expect(style.fontSize, small.fontSize);
      expect(style.height, small.height);
    });

    testWidgets('the unit after the rate starts 4 dp after the typed rate', (
      tester,
    ) async {
      await pumpFields(tester);
      await tester.enterText(rateField, '52');
      bloc.add(const MaterialUnitSelected(Unit.gallons));
      await tester.pump();

      expect(
        tester.getRect(find.text('/gal')).left - textEnd(tester),
        closeTo(4, 0.5),
      );
    });

    testWidgets('the name row leaves 4 dp between its label and value', (
      tester,
    ) async {
      await pumpFields(tester);

      final label = tester.getRect(find.text('Material'));
      final value = tester.getRect(find.text('Name the material'));
      expect(value.top - label.bottom, 4);
    });

    Rect searchBox(WidgetTester tester) {
      final tapArea = tester.getRect(
        find.byKey(const Key('lookup_rate_button')),
      );
      return Rect.fromCenter(
        center: tapArea.center,
        width: CoreOutlinedIconButton.boxSize,
        height: CoreOutlinedIconButton.boxSize,
      );
    }

    testWidgets('the empty rate row is 77 dp tall with its divider: the 36 dp '
        'search box 4 dp under the label and 8 dp over the divider', (
      tester,
    ) async {
      await pumpFields(tester);

      final label = tester.getRect(find.text('Rate'));
      final box = searchBox(tester);
      final value = tester.getRect(find.text('Set your rate'));
      expect(box.top - label.bottom, 4);
      expect(rowSize(tester, 'rate').height, 76 + 1);
      expect(value.center.dy, box.center.dy);
    });

    testWidgets('the rate row with a typed rate is 65 dp tall with its '
        'divider, like the other fields', (tester) async {
      await pumpFields(tester);
      await tester.enterText(rateField, '52');
      await tester.pump();

      final label = tester.getRect(find.text('Rate'));
      expect(tester.getRect(rateField).top - label.bottom, 4);
      expect(rowSize(tester, 'rate').height, 64 + 1);
    });

    testWidgets('the search box ends 6 dp before the rate underline ends, and '
        'the hint icon sits 21 dp under the box with 8 dp after the icon', (
      tester,
    ) async {
      await pumpFields(tester);
      final hint = find.byKey(const Key('material_rate_lookup_hint'));

      final box = searchBox(tester);
      final screenWidth =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;
      expect(box.right, screenWidth - CoreSpacing.space5 - 6);
      final icon = tester.getRect(
        find.descendant(of: hint, matching: find.byType(CoreIconWidget)),
      );
      final text = tester.getRect(
        find.descendant(of: hint, matching: find.byType(RichText)).last,
      );
      expect(text.left - icon.right, CoreSpacing.space2);
      expect(icon.top - box.bottom, 8 + 1 + CoreSpacing.space3);
    });
  });

  group('tap areas', () {
    bool hasFocus(WidgetTester tester, Finder field) => tester
        .widget<TextField>(
          find.descendant(of: field, matching: find.byType(TextField)),
        )
        .focusNode!
        .hasFocus;

    for (final entry in {
      'Material': nameField,
      'Quantity': quantityField,
      'Rate': rateField,
    }.entries) {
      testWidgets('tapping the ${entry.key} label focuses its field', (
        tester,
      ) async {
        await pumpFields(tester);

        await tester.tap(find.text(entry.key));
        await tester.pump();

        expect(hasFocus(tester, entry.value), isTrue);
      });

      testWidgets('tapping above the ${entry.key} text, outside the 24 dp '
          'the text takes, focuses its field', (tester) async {
        await pumpFields(tester);
        final text = tester.getRect(entry.value);

        await tester.tapAt(Offset(text.left + 4, text.top - 10));
        await tester.pump();

        expect(hasFocus(tester, entry.value), isTrue);
      });

      testWidgets('a tap 20 dp above the ${entry.key} text centre focuses its '
          'field', (tester) async {
        await pumpFields(tester);

        await tester.tapAt(tester.getCenter(entry.value) - const Offset(0, 20));
        await tester.pump();

        expect(hasFocus(tester, entry.value), isTrue);
      });
    }

    for (final gap in const {'0.5': 0.5, '2': 2.0}.entries) {
      testWidgets('a tap ${gap.key} dp below the line under Material focuses '
          'Quantity, not Material', (tester) async {
        await pumpFields(tester);
        final line = tester
            .getRect(find.byKey(const Key('material_name_row')))
            .bottom;

        await tester.tapAt(
          Offset(tester.getRect(nameField).left + 4, line + gap.value),
        );
        await tester.pump();

        expect(hasFocus(tester, quantityField), isTrue);
        expect(hasFocus(tester, nameField), isFalse);
      });

      testWidgets('a tap ${gap.key} dp below the line under Quantity focuses '
          'Rate, not Quantity', (tester) async {
        await pumpFields(tester);
        final line = tester
            .getRect(find.byKey(const Key('material_quantity_row')))
            .bottom;

        await tester.tapAt(
          Offset(tester.getCenter(quantityField).dx, line + gap.value),
        );
        await tester.pump();

        expect(hasFocus(tester, rateField), isTrue);
        expect(hasFocus(tester, quantityField), isFalse);
      });

      testWidgets('a tap ${gap.key} dp below the line under the unit button '
          'focuses Rate, not the unit list', (tester) async {
        await pumpFields(tester);
        final line = tester
            .getRect(find.byKey(const Key('material_quantity_row')))
            .bottom;

        await tester.tapAt(
          Offset(tester.getCenter(unitPill).dx, line + gap.value),
        );
        await tester.pumpAndSettle();

        expect(find.text('Select unit'), findsNothing);
        expect(hasFocus(tester, rateField), isTrue);
      });

      testWidgets('a tap ${gap.key} dp below the line under Rate lands on the '
          'hint under it and focuses no field', (tester) async {
        await pumpFields(tester);
        final line = tester
            .getRect(find.byKey(const Key('material_rate_row')))
            .bottom;
        final tap = Offset(tester.getCenter(rateField).dx, line + gap.value);

        await tester.tapAt(tap);
        await tester.pumpAndSettle();

        expect(
          tester
              .getRect(find.byKey(const Key('material_rate_lookup_hint')))
              .contains(tap),
          isTrue,
        );
        for (final field in [nameField, quantityField, rateField]) {
          expect(hasFocus(tester, field), isFalse);
        }
        expect(find.text('Select unit'), findsNothing);
      });
    }

    testWidgets('the unit button opens its list from its own area', (
      tester,
    ) async {
      await pumpFields(tester);
      final centre = tester.getCenter(unitPill);

      await tester.tapAt(centre + const Offset(0, 14));
      await tester.pumpAndSettle();

      expect(find.text('Select unit'), findsOneWidget);
    });

    for (final dy in const [-20.0, 20.0]) {
      final side = dy < 0 ? 'above' : 'below';

      testWidgets('a tap 20 dp $side the unit button centre opens its list, '
          'not the quantity', (tester) async {
        await pumpFields(tester);

        await tester.tapAt(tester.getCenter(unitPill) + Offset(0, dy));
        await tester.pumpAndSettle();

        expect(find.text('Select unit'), findsOneWidget);
      });

      testWidgets('a tap 20 dp $side the rate search button centre opens '
          'Look up a rate', (tester) async {
        await pumpFields(tester);
        final button = find.byKey(const Key('lookup_rate_button'));

        await tester.tapAt(tester.getCenter(button) + Offset(0, dy));
        await tester.pumpAndSettle();

        expect(find.text('Look up a rate'), findsOneWidget);
      });
    }

    testWidgets('a unit button scrolled just out of view opens no list from '
        'a tap at the top edge', (tester) async {
      tester.view.physicalSize = const Size(390, 120);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpFields(tester);
      final form = find.descendant(
        of: find.byType(MaterialCostFormFields),
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(form.first).position;
      final top = tester.getRect(form.first).top;
      position.jumpTo(
        position.pixels + tester.getRect(unitPill).bottom - top + 2,
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(unitPill).bottom, top - 2);

      await tester.tapAt(Offset(tester.getCenter(unitPill).dx, top + 3));
      await tester.pumpAndSettle();

      expect(find.text('Select unit'), findsNothing);
    });

    testWidgets('the unit button is laid out 32 dp tall and reports a 48 dp '
        'tap area', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpFields(tester);

      expect(tester.getRect(unitPill).height, 32);
      expect(
        tester
            .getSemantics(
              find.descendant(
                of: unitPill,
                matching: find.byType(GestureDetector),
              ),
            )
            .rect
            .height,
        48,
      );
      handle.dispose();
    });
  });

  group('rate unit', () {
    testWidgets('shows the unit after a typed rate', (tester) async {
      await pumpFields(tester);
      await tester.enterText(rateField, '52');
      bloc.add(const MaterialUnitSelected(Unit.gallons));
      await tester.pump();

      expect(find.text('/gal'), findsOneWidget);
    });

    testWidgets('writes the unit with no space after the slash, in smaller '
        'text than the rate', (tester) async {
      await pumpFields(tester);
      await tester.enterText(rateField, '52');
      bloc.add(const MaterialUnitSelected(Unit.gallons));
      await tester.pump();

      final unit = tester.widget<Text>(find.text('/gal'));
      final rate = tester.widget<TextField>(
        find.descendant(of: rateField, matching: find.byType(TextField)),
      );
      expect(unit.style!.fontSize, lessThan(rate.style!.fontSize!));
    });

    testWidgets('keeps a typed rate and its unit on a 360 dp phone', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpFields(tester);
      bloc.add(const MaterialUnitSelected(Unit.squareMeters));
      await tester.enterText(rateField, '999999.99');
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.text('/sqm')).right, lessThanOrEqualTo(360));
    });

    testWidgets('shows no unit while the rate is empty, as in the New '
        'material frame', (tester) async {
      await pumpFields(tester);
      bloc.add(const MaterialUnitSelected(Unit.gallons));
      await tester.pump();

      expect(find.text('/gal'), findsNothing);
      expect(find.text('Set your rate'), findsOneWidget);
    });

    testWidgets('shows no unit after the rate while none is picked', (
      tester,
    ) async {
      await pumpFields(tester);
      await tester.enterText(rateField, '52');
      await tester.pump();

      expect(find.textContaining('/ '), findsNothing);
    });
  });

  group('empty form', () {
    testWidgets('shows the three labels and their placeholders', (
      tester,
    ) async {
      await pumpFields(tester);

      for (final text in [
        'Material',
        'Quantity',
        'Rate',
        'Name the material',
        '0',
        'Set your rate',
        'Unit',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
    });
  });

  group('material name', () {
    testWidgets('sends what is typed to the form', (tester) async {
      await pumpFields(tester);

      await tester.enterText(nameField, 'Interior paint');
      await tester.pump();

      expect(dataOf().itemName, 'Interior paint');
    });

    testWidgets('stops typing at 80 characters, with no message', (
      tester,
    ) async {
      await pumpFields(tester);

      await tester.enterText(nameField, 'a' * 100);
      await tester.pump();

      expect(textOf(tester, nameField).length, 80);
      expect(dataOf().itemName.length, 80);
      expect(find.textContaining('80'), findsNothing);
    });

    testWidgets('a paste past 80 keeps the caret where the paste ended and the '
        'word being composed', (tester) async {
      await pumpFields(tester);
      await tester.tap(nameField);
      await tester.pumpAndSettle();
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: 'a' * 70,
          selection: const TextSelection.collapsed(offset: 10),
        ),
      );
      await tester.pumpAndSettle();

      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: '${'a' * 10}${'b' * 20}${'a' * 60}',
          selection: const TextSelection.collapsed(offset: 30),
          composing: const TextRange(start: 10, end: 30),
        ),
      );
      await tester.pumpAndSettle();

      final value = tester
          .widget<TextField>(
            find.descendant(of: nameField, matching: find.byType(TextField)),
          )
          .controller!
          .value;
      expect(value.text.length, 80);
      expect(value.selection, const TextSelection.collapsed(offset: 30));
      expect(value.composing, const TextRange(start: 10, end: 30));
    });

    group('on a saved name longer than 80', () {
      final longName = ('Type-X fire-rated gypsum board ' * 4).substring(
        0,
        120,
      );

      Future<void> editLongName(
        WidgetTester tester,
        TextEditingValue edit,
      ) async {
        await pumpFields(tester, editedItem: materialLine(name: longName));
        await tester.pumpAndSettle();
        await tester.tap(nameField);
        await tester.pumpAndSettle();
        tester.testTextInput.updateEditingValue(edit);
        await tester.pumpAndSettle();
      }

      testWidgets('deleting a letter keeps the rest of the name', (
        tester,
      ) async {
        final shorter = longName.substring(0, 119);

        await editLongName(
          tester,
          TextEditingValue(
            text: shorter,
            selection: const TextSelection.collapsed(offset: 119),
          ),
        );

        expect(textOf(tester, nameField), shorter);
        expect(dataOf().itemName, shorter);
      });

      testWidgets('typing a letter is ignored, and the name stays whole', (
        tester,
      ) async {
        await editLongName(
          tester,
          TextEditingValue(
            text: '${longName}s',
            selection: const TextSelection.collapsed(offset: 121),
          ),
        );

        expect(textOf(tester, nameField), longName);
        expect(dataOf().itemName, longName);
      });
    });
  });

  group('long material name', () {
    // Longer than the 80 a user can type: an opened line keeps its full name.
    final longName = ('Type-X fire-rated gypsum board ' * 4).substring(0, 120);
    final cutText = find.byKey(const Key('sheet_field_cut_text'));

    RenderParagraph cutParagraph(WidgetTester tester) =>
        tester.renderObject<RenderParagraph>(cutText);

    Future<void> openLongLine(
      WidgetTester tester, {
      double textScale = 1,
    }) async {
      await pumpFields(
        tester,
        editedItem: materialLine(name: longName),
        textScale: textScale,
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a 120 character name shows on one line ending in "…" while '
        'the field is not focused', (tester) async {
      await openLongLine(tester);

      final paragraph = cutParagraph(tester);
      final oneLine = TextPainter(
        text: paragraph.text,
        textDirection: TextDirection.ltr,
        textScaler: paragraph.textScaler,
        maxLines: 1,
      )..layout();
      addTearDown(oneLine.dispose);
      expect(longName.length, 120);
      expect(paragraph.overflow, TextOverflow.ellipsis);
      expect(paragraph.didExceedMaxLines, isTrue);
      expect(paragraph.size.height, oneLine.height);
      expect(
        tester.getRect(cutText).right,
        lessThanOrEqualTo(tester.getRect(nameField).right),
      );
    });

    for (final textScale in [1.0, 1.5, 2.0, 3.0]) {
      testWidgets('at text size $textScale draws the cut name where the field '
          'draws its own text, below the label, so it does not move on a '
          'tap', (tester) async {
        await openLongLine(tester, textScale: textScale);

        const firstLetter = TextSelection(baseOffset: 0, extentOffset: 1);
        final cut = cutParagraph(tester);
        final field = tester
            .state<EditableTextState>(
              find.descendant(
                of: nameField,
                matching: find.byType(EditableText),
              ),
            )
            .renderEditable;
        final cutLetter = cut.localToGlobal(
          cut.getBoxesForSelection(firstLetter).first.toRect().topLeft,
        );
        expect(
          cutLetter,
          field.localToGlobal(
            field.getBoxesForSelection(firstLetter).first.toRect().topLeft,
          ),
        );
        final oneLine = TextPainter(
          text: cut.text,
          textDirection: TextDirection.ltr,
          textScaler: cut.textScaler,
          maxLines: 1,
        )..layout();
        addTearDown(oneLine.dispose);
        expect(cut.size.height, oneLine.height);
        final label = find.text(
          lookupAppLocalizations(const Locale('en')).materialNameLabel,
        );
        expect(
          tester.getRect(cutText).top,
          greaterThanOrEqualTo(tester.getRect(label).bottom),
        );
      });
    }

    testWidgets('keeps the type size of the field, never shrinking it', (
      tester,
    ) async {
      await openLongLine(tester);

      final fieldStyle = tester.element(nameField).textTheme.bodyLargeRegular;
      expect(cutParagraph(tester).text.style!.fontSize, fieldStyle.fontSize);
    });

    testWidgets('keeps the full name in the field and the form', (
      tester,
    ) async {
      await openLongLine(tester);

      expect(textOf(tester, nameField), longName);
      expect(dataOf().itemName, longName);
    });

    testWidgets('shows the whole name with the caret once focused', (
      tester,
    ) async {
      await openLongLine(tester);

      await tester.tapAt(tester.getCenter(cutText));
      await tester.pump();

      expect(cutText, findsNothing);
      expect(
        tester
            .widget<TextField>(
              find.descendant(of: nameField, matching: find.byType(TextField)),
            )
            .focusNode!
            .hasFocus,
        isTrue,
      );
      expect(textOf(tester, nameField), longName);
    });

    testWidgets('puts the caret where the user tapped on the cut name, not at '
        'its end', (tester) async {
      await openLongLine(tester);

      await tester.tapAt(tester.getCenter(cutText));
      await tester.pump();

      final selection = tester
          .widget<TextField>(
            find.descendant(of: nameField, matching: find.byType(TextField)),
          )
          .controller!
          .selection;
      expect(selection.isCollapsed, isTrue);
      expect(selection.baseOffset, greaterThan(0));
      expect(selection.baseOffset, lessThan(longName.length));
    });

    testWidgets('ends in "…" again when the focus moves away', (tester) async {
      await openLongLine(tester);
      await tester.tap(nameField);
      await tester.pump();

      await tester.tap(quantityField);
      await tester.pump();

      expect(cutParagraph(tester).didExceedMaxLines, isTrue);
      expect(dataOf().itemName, longName);
    });

    testWidgets('a name that fits is shown whole, with no "…"', (tester) async {
      await pumpFields(tester);
      await tester.enterText(nameField, 'Interior paint');
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pump();

      expect(cutText, findsNothing);
      expect(find.text('Interior paint'), findsOneWidget);
    });

    testWidgets('an empty name shows its placeholder, not cut text, even when '
        'the placeholder is wider than the field', (tester) async {
      // Narrow enough to overflow the field, wide enough for the Waste row
      // (CA-1563 tracks that row at narrower widths).
      tester.view.physicalSize = const Size(240, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpFields(tester);

      expect(cutText, findsNothing);
      expect(
        find.text(
          lookupAppLocalizations(const Locale('en')).materialNamePlaceholder,
        ),
        findsOneWidget,
      );
    });

    testWidgets('a quantity or rate too wide for its row is never cut', (
      tester,
    ) async {
      // Narrow enough to overflow the field, wide enough for the Waste row
      // (CA-1563 tracks that row at narrower widths).
      tester.view.physicalSize = const Size(240, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpFields(tester);
      await tester.enterText(quantityField, '123456789');
      await tester.enterText(rateField, '123456789');
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pump();

      final quantity = tester.state<EditableTextState>(
        find.descendant(of: quantityField, matching: find.byType(EditableText)),
      );
      expect(quantity.renderEditable.maxScrollExtent, greaterThan(0));
      expect(cutText, findsNothing);
    });
  });

  group('quantity', () {
    testWidgets('sends a typed quantity to the form', (tester) async {
      await pumpFields(tester);

      await tester.enterText(quantityField, '2.5');
      await tester.pump();

      expect(dataOf().quantity, 2.5);
    });

    testWidgets('ignores a second decimal point', (tester) async {
      await pumpFields(tester);

      await tester.enterText(quantityField, '1.2');
      await tester.enterText(quantityField, '1.2.3');
      await tester.pump();

      expect(textOf(tester, quantityField), '1.2');
    });

    testWidgets('stops at nine whole digits, so the row cannot outgrow the '
        'screen', (tester) async {
      await pumpFields(tester);

      await tester.enterText(quantityField, '123456789');
      await tester.enterText(quantityField, '1234567890');
      await tester.pump();

      expect(textOf(tester, quantityField), '123456789');
      expect(tester.takeException(), isNull);
    });

    testWidgets('ignores a fifth decimal digit', (tester) async {
      await pumpFields(tester);

      await tester.enterText(quantityField, '1.2345');
      await tester.enterText(quantityField, '1.23456');
      await tester.pump();

      expect(textOf(tester, quantityField), '1.2345');
    });

    testWidgets('reads a comma as the decimal point', (tester) async {
      await pumpFields(tester);

      await tester.enterText(quantityField, '2,5');
      await tester.pump();

      expect(textOf(tester, quantityField), '2.5');
      expect(dataOf().quantity, 2.5);
    });

    testWidgets('ignores a second decimal separator, comma or point', (
      tester,
    ) async {
      await pumpFields(tester);

      await tester.enterText(quantityField, '2,5');
      await tester.enterText(quantityField, '2,5,1');
      await tester.enterText(quantityField, '2,5.1');
      await tester.pump();

      expect(textOf(tester, quantityField), '2.5');
    });

    testWidgets('ignores letters and signs', (tester) async {
      await pumpFields(tester);

      await tester.enterText(quantityField, '3');
      await tester.enterText(quantityField, '3x');
      await tester.enterText(quantityField, '-3');
      await tester.pump();

      expect(textOf(tester, quantityField), '3');
    });

    testWidgets('keeps a typed zero so the form can flag it', (tester) async {
      await pumpFields(tester);

      await tester.enterText(quantityField, '0');
      await tester.pump();

      expect(textOf(tester, quantityField), '0');
      expect(
        dataOf().fieldErrors[MaterialFormField.quantity],
        MaterialFieldError.quantityNotPositive,
      );
    });
  });

  group('rate', () {
    testWidgets('sends a typed rate to the form', (tester) async {
      await pumpFields(tester);

      await tester.enterText(rateField, '52.5');
      await tester.pump();

      expect(dataOf().rate, 52.5);
    });

    testWidgets('reads a comma as the decimal point', (tester) async {
      await pumpFields(tester);

      await tester.enterText(rateField, '52,5');
      await tester.pump();

      expect(textOf(tester, rateField), '52.5');
      expect(dataOf().rate, 52.5);
    });

    testWidgets('stops at nine whole digits', (tester) async {
      await pumpFields(tester);

      await tester.enterText(rateField, '123456789');
      await tester.enterText(rateField, '1234567890');
      await tester.pump();

      expect(textOf(tester, rateField), '123456789');
    });

    testWidgets('ignores a third decimal digit', (tester) async {
      await pumpFields(tester);

      await tester.enterText(rateField, '52.50');
      await tester.enterText(rateField, '52.505');
      await tester.pump();

      expect(textOf(tester, rateField), '52.50');
    });

    final gallonRate = YourRateEntry(
      id: 'gallon-rate',
      companyId: 'company-1',
      itemName: 'Interior paint',
      category: CostItemType.material,
      rate: const Money(amount: 9.5),
      unit: Unit.gallons,
      savedAt: DateTime.utc(2026, 1, 10),
    );

    testWidgets('shows the rate of a picked rate', (tester) async {
      await pumpFields(tester);

      bloc.add(MaterialRateLookedUp(gallonRate));
      await tester.pumpAndSettle();

      expect(textOf(tester, rateField), '9.50');
    });

    testWidgets(
      'goes back to its placeholder when a new unit clears the price',
      (tester) async {
        await pumpFields(tester);
        bloc.add(MaterialRateLookedUp(gallonRate));
        await tester.pumpAndSettle();
        expect(textOf(tester, rateField), '9.50');

        await pickUnit(tester, Unit.pounds);

        expect(textOf(tester, rateField), isEmpty);
        expect(placeholderIn(rateField), findsOneWidget);
        expect(find.byType(Dialog), findsNothing);
      },
    );

    testWidgets('shows the rate of a second price with the same units', (
      tester,
    ) async {
      await pumpFields(tester);
      for (final rate in [14.0, 16.0]) {
        bloc.add(
          MaterialSampleRatePicked(
            itemName: 'Plywood',
            rate: rate,
            unit: Unit.sheets,
            measureUnit: Unit.squareFeet,
          ),
        );
        await tester.pumpAndSettle();
      }

      expect(dataOf().rate, 16);
      expect(textOf(tester, rateField), '16.00');
    });

    for (final typed in ['15', '.']) {
      testWidgets('keeps "$typed" typed over a picked rate', (tester) async {
        await pumpFields(tester);
        bloc.add(MaterialRateLookedUp(gallonRate));
        await tester.pumpAndSettle();

        await tester.enterText(rateField, typed);
        await tester.pumpAndSettle();

        expect(textOf(tester, rateField), typed);
      });
    }

    testWidgets('keeps a typed rate when the unit changes', (tester) async {
      await pumpFields(tester);
      await tester.enterText(rateField, '52.5');
      await tester.pump();

      await tester.tap(unitPill);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('unit_option_pounds')));
      await tester.tap(find.byKey(const Key('unit_option_pounds')));
      await tester.pumpAndSettle();

      expect(textOf(tester, rateField), '52.5');
    });
  });

  group('unit', () {
    testWidgets('starts empty when no unit was used before', (tester) async {
      await pumpFields(tester);
      bloc.add(const MaterialCostFormStarted(estimateId: 'estimate-1'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: unitPill, matching: find.text('Unit')),
        findsOneWidget,
      );
    });

    testWidgets('shows the unit last used for the typed material', (
      tester,
    ) async {
      await lastUsedUnits.saveLastUnit(
        CostItemType.material,
        'Cement',
        Unit.bags,
      );
      await pumpFields(tester);
      bloc.add(const MaterialCostFormStarted(estimateId: 'estimate-1'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('material_name_field')),
        'Cement',
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: unitPill, matching: find.text('bag')),
        findsOneWidget,
      );
      expect(dataOf().unit, Unit.bags);
    });

    testWidgets('keeps the unit button on a 360 dp screen for the longest '
        'unit name', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await pumpFields(tester);
      bloc.add(const MaterialUnitSelected(Unit.pounds));
      await tester.pump();

      expect(
        find.descendant(of: unitPill, matching: find.text('lb')),
        findsOneWidget,
      );
      expect(tester.getRect(unitPill).right, lessThanOrEqualTo(360));
    });

    testWidgets('changes when another unit is picked from the list', (
      tester,
    ) async {
      await pumpFields(tester);

      await tester.tap(unitPill);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('unit_option_gallons')));
      await tester.tap(find.byKey(const Key('unit_option_gallons')));
      await tester.pumpAndSettle();

      expect(dataOf().unit, Unit.gallons);
      expect(
        find.descendant(of: unitPill, matching: find.text('gal')),
        findsOneWidget,
      );
    });

    testWidgets('does not change the typed quantity when the unit changes', (
      tester,
    ) async {
      await pumpFields(tester);
      await tester.enterText(quantityField, '3');

      await tester.tap(unitPill);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('unit_option_bags')));
      await tester.tap(find.byKey(const Key('unit_option_bags')));
      await tester.pumpAndSettle();

      expect(textOf(tester, quantityField), '3');
      expect(dataOf().quantity, 3);
    });
  });
  group('with the app\'s own number pad', () {
    late ValueNotifier<NumberPadSession?> numberPad;

    Future<void> pumpWithPad(WidgetTester tester, {ThemeData? theme}) async {
      numberPad = ValueNotifier(null);
      addTearDown(numberPad.dispose);
      await pumpFields(tester, numberPad: numberPad, theme: theme);
    }

    TextField textFieldOf(WidgetTester tester, Finder field) =>
        tester.widget<TextField>(
          find.descendant(of: field, matching: find.byType(TextField)),
        );

    testWidgets('quantity and rate keep the phone keyboard down; the name '
        'keeps its own', (tester) async {
      await pumpWithPad(tester);

      expect(
        textFieldOf(tester, quantityField).keyboardType,
        TextInputType.none,
      );
      expect(textFieldOf(tester, rateField).keyboardType, TextInputType.none);
      expect(textFieldOf(tester, quantityField).readOnly, isFalse);
      expect(
        textFieldOf(tester, nameField).keyboardType,
        isNot(TextInputType.none),
      );
    });

    testWidgets('tapping the quantity opens the pad on it with its value '
        'selected and the put-back key naming it', (tester) async {
      await pumpWithPad(tester);
      await tester.enterText(quantityField, '3');
      FocusScope.of(tester.element(nameField)).unfocus();
      await tester.pump();
      expect(numberPad.value, isNull);

      await tester.tap(quantityField);
      await tester.pump();

      final session = numberPad.value!;
      expect(session.controller.text, '3');
      expect(
        session.controller.selection,
        const TextSelection(baseOffset: 0, extentOffset: 1),
      );
      expect(session.putBackLabel, 'Back to 3');
    });

    for (final (name, theme) in [
      ('light', CoreTheme.light()),
      ('dark', CoreTheme.dark()),
    ]) {
      testWidgets('the selected value is tinted with the focus colour at 30 % '
          'in the $name theme, as the storyboard draws it', (tester) async {
        await pumpWithPad(tester, theme: theme);
        await tester.enterText(quantityField, '25');
        await tester.pump();

        final editable = tester.widget<EditableText>(
          find.descendant(
            of: quantityField,
            matching: find.byType(EditableText),
          ),
        );
        final focus = theme.extension<AppColorsExtension>()!.outlineFocus;
        expect(editable.selectionColor, focus.withValues(alpha: 0.30));
      });
    }

    testWidgets('a tap anywhere on the quantity row opens the pad too', (
      tester,
    ) async {
      await pumpWithPad(tester);
      await tester.enterText(quantityField, '12');
      FocusScope.of(tester.element(nameField)).unfocus();
      await tester.pump();

      final row = find.byKey(const Key('material_quantity_row'));
      await tester.tapAt(tester.getTopLeft(row) + const Offset(30, 10));
      await tester.pump();

      expect(numberPad.value!.controller.text, '12');
      expect(
        numberPad.value!.controller.selection,
        const TextSelection(baseOffset: 0, extentOffset: 2),
      );
    });

    testWidgets('a key typed on the pad replaces the selected quantity and '
        'reaches the bloc', (tester) async {
      await pumpWithPad(tester);
      await tester.enterText(quantityField, '3');
      await tester.tap(quantityField);
      await tester.pump();

      numberPad.value!.typeDigit(2);
      numberPad.value!.typeDigit(5);
      await tester.pumpAndSettle();

      expect(textOf(tester, quantityField), '25');
      expect(bloc.state.data.quantity, 25);
    });

    testWidgets('typing 25 over a selected 2 gives 25, not 5', (tester) async {
      await pumpWithPad(tester);
      await tester.enterText(quantityField, '2');
      await tester.tap(quantityField);
      await tester.pump();

      numberPad.value!.typeDigit(2);
      numberPad.value!.typeDigit(5);
      await tester.pumpAndSettle();

      expect(textOf(tester, quantityField), '25');
      expect(bloc.state.data.quantity, 25);
    });

    testWidgets('an empty rate puts back nothing: the key reads Clear', (
      tester,
    ) async {
      await pumpWithPad(tester);

      await tester.tap(rateField);
      await tester.pump();

      expect(numberPad.value!.putBackLabel, 'Clear');
    });

    testWidgets('a rate names its value with the currency sign', (
      tester,
    ) async {
      await pumpWithPad(tester);
      await tester.enterText(rateField, '52');
      FocusScope.of(tester.element(nameField)).unfocus();
      await tester.pump();

      await tester.tap(rateField);
      await tester.pump();
      numberPad.value!.typeDecimal();
      // One frame per key, as a user's taps arrive: the form must hear "."
      // before "5", or its attached-rate listener rewrites the field.
      await tester.pump();
      numberPad.value!.typeDigit(5);
      await tester.pumpAndSettle();

      expect(numberPad.value!.putBackLabel, r'Back to $52');
      expect(textOf(tester, rateField), '.5');
      expect(bloc.state.data.rate, 0.5);
    });

    testWidgets('the pad keeps the rate field\'s own limit of two decimals', (
      tester,
    ) async {
      await pumpWithPad(tester);
      await tester.tap(rateField);
      await tester.pump();

      for (final digit in [1, 2, 3]) {
        if (digit == 2) numberPad.value!.typeDecimal();
        numberPad.value!.typeDigit(digit);
      }
      numberPad.value!.typeDigit(4);
      numberPad.value!.typeDigit(5);
      await tester.pump();

      expect(textOf(tester, rateField), '1.23');
    });

    testWidgets('tapping the rate keeps the typed quantity and moves the pad', (
      tester,
    ) async {
      await pumpWithPad(tester);
      await tester.tap(quantityField);
      await tester.pump();
      numberPad.value!.typeDigit(7);
      await tester.pump();

      await tester.tap(rateField);
      await tester.pump();

      expect(textOf(tester, quantityField), '7');
      expect(numberPad.value!.controller.text, '');
      expect(numberPad.value!.putBackLabel, 'Clear');
      numberPad.value!.typeDigit(4);
      await tester.pump();
      expect(textOf(tester, rateField), '4');
      expect(textOf(tester, quantityField), '7');
    });

    testWidgets('moving to the name closes the pad, keeping the quantity', (
      tester,
    ) async {
      await pumpWithPad(tester);
      await tester.tap(quantityField);
      await tester.pump();
      numberPad.value!.typeDigit(7);

      await tester.tap(nameField);
      await tester.pump();

      expect(numberPad.value, isNull);
      expect(textOf(tester, quantityField), '7');
    });

    testWidgets('losing focus closes the pad', (tester) async {
      await pumpWithPad(tester);
      await tester.tap(rateField);
      await tester.pump();

      FocusScope.of(tester.element(nameField)).unfocus();
      await tester.pump();

      expect(numberPad.value, isNull);
    });
  });

  group('without a number pad', () {
    testWidgets('quantity and rate open the phone\'s number keyboard and a '
        'tap leaves the caret where it lands', (tester) async {
      await pumpFields(tester);
      await tester.enterText(quantityField, '25');
      FocusScope.of(tester.element(nameField)).unfocus();
      await tester.pump();

      await tester.tap(quantityField);
      await tester.pump();

      final field = tester.widget<TextField>(
        find.descendant(of: quantityField, matching: find.byType(TextField)),
      );
      expect(
        field.keyboardType,
        const TextInputType.numberWithOptions(decimal: true),
      );
      expect(field.controller!.selection.isCollapsed, isTrue);
    });
  });

  group('waste row', () {
    final wasteRow = find.byKey(const Key('material_waste_row'));
    final wasteField = find.byKey(const Key('material_waste_field'));
    const suggestedHint =
        'Suggested for a new material — change or clear anytime';
    const emptyHint = 'No suggested waste for this material — add your own';

    Finder summary(String text) => find.text(text, findRichText: true);

    Future<void> openRow(WidgetTester tester) async {
      await tester.tap(summary('Waste 10%'));
      await tester.pumpAndSettle();
    }

    Future<void> typeWaste(WidgetTester tester, String text) async {
      await tester.enterText(wasteField, text);
      await tester.pumpAndSettle();
    }

    testWidgets('starts closed, reading the 10% a new material starts with', (
      tester,
    ) async {
      await pumpFields(tester);

      expect(summary('Waste 10%'), findsOneWidget);
      expect(wasteField, findsNothing);
      expect(dataOf().wastePercent, 10);
    });

    testWidgets('sits under the rate row', (tester) async {
      await pumpFields(tester);

      expect(
        tester.getRect(wasteRow).top,
        greaterThan(tester.getRect(rateField).bottom),
      );
    });

    testWidgets('opens on a tap to the waste field holding 10 and the '
        'new-material hint, with no focus', (tester) async {
      await pumpFields(tester);

      await openRow(tester);

      expect(textOf(tester, wasteField), '10');
      expect(find.text(suggestedHint), findsOneWidget);
      expect(find.text('%'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(
              find.descendant(of: wasteField, matching: find.byType(TextField)),
            )
            .focusNode!
            .hasFocus,
        isFalse,
      );
    });

    testWidgets('a typed waste reaches the form, updates the closed row\'s '
        'summary and hides the hint', (tester) async {
      await pumpFields(tester);
      await openRow(tester);

      await typeWaste(tester, '15');

      expect(dataOf().wastePercent, 15);
      expect(summary('Waste 15%'), findsOneWidget);
      expect(find.text(suggestedHint), findsNothing);
      expect(find.text(emptyHint), findsNothing);
    });

    testWidgets('a typed 0 reads 0%, as the field does, apart from an empty '
        'waste', (tester) async {
      await pumpFields(tester);
      await openRow(tester);

      await typeWaste(tester, '0');

      expect(dataOf().wastePercent, 0);
      expect(summary('Waste 0%'), findsOneWidget);
    });

    testWidgets('an emptied waste reads as a dash with its own hint and '
        'stays open while it has focus', (tester) async {
      await pumpFields(tester);
      await openRow(tester);

      await typeWaste(tester, '');

      expect(dataOf().wastePercent, isNull);
      expect(summary('Waste —'), findsOneWidget);
      expect(find.text(emptyHint), findsOneWidget);
      expect(wasteField, findsOneWidget);
    });

    testWidgets('an emptied waste folds the row once it loses focus, and the '
        'suggestion does not come back', (tester) async {
      await pumpFields(tester);
      await openRow(tester);
      await typeWaste(tester, '');

      await tester.tap(nameField);
      await tester.pumpAndSettle();

      expect(wasteField, findsNothing);
      expect(summary('Waste —'), findsOneWidget);
      expect(dataOf().wastePercent, isNull);
    });

    testWidgets('a waste that is not empty keeps the row open when it loses '
        'focus', (tester) async {
      await pumpFields(tester);
      await openRow(tester);
      await typeWaste(tester, '15');

      await tester.tap(nameField);
      await tester.pumpAndSettle();

      expect(wasteField, findsOneWidget);
    });

    testWidgets('a second tap on the row closes it, keeps the typed waste '
        'and closes the number pad', (tester) async {
      final numberPad = ValueNotifier<NumberPadSession?>(null);
      addTearDown(numberPad.dispose);
      await pumpFields(tester, numberPad: numberPad);
      await openRow(tester);
      await tester.tap(wasteField);
      await tester.pump();
      numberPad.value!
        ..typeDigit(1)
        ..typeDigit(5);
      await tester.pumpAndSettle();

      await tester.tap(summary('Waste 15%'));
      await tester.pumpAndSettle();

      expect(wasteField, findsNothing);
      expect(dataOf().wastePercent, 15);
      expect(numberPad.value, isNull);
    });

    for (final (typed, kept) in [
      ('100', '100'),
      ('100.1', '100.'),
      ('101', '10'),
      ('12.55', '12.5'),
      ('7,5', '7.5'),
      ('1a', '1'),
    ]) {
      testWidgets('typing "$typed" key by key keeps "$kept"', (tester) async {
        await pumpFields(tester);
        await openRow(tester);
        await tester.enterText(wasteField, '');

        for (final key in typed.split('')) {
          await tester.enterText(wasteField, textOf(tester, wasteField) + key);
        }
        await tester.pumpAndSettle();

        expect(textOf(tester, wasteField), kept);
      });
    }

    final noteField = find.byKey(const Key('material_note_field'));

    bool hasFocus(WidgetTester tester, Finder field) => tester
        .widget<TextField>(
          find.descendant(of: field, matching: find.byType(TextField)),
        )
        .focusNode!
        .hasFocus;

    testWidgets('the Add note link opens the row with the cursor in an empty '
        'note field', (tester) async {
      await pumpFields(tester);

      await tester.tap(find.text('Add note'));
      await tester.pumpAndSettle();

      expect(noteField, findsOneWidget);
      expect(textOf(tester, noteField), isEmpty);
      expect(find.text('Add a note (optional)'), findsOneWidget);
      expect(hasFocus(tester, noteField), isTrue);
    });

    testWidgets('the Add note link moves the cursor into the note of a row '
        'that is already open', (tester) async {
      await pumpFields(tester);
      await openRow(tester);
      await tester.tap(wasteField);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add note'));
      await tester.pumpAndSettle();

      expect(wasteField, findsOneWidget);
      expect(hasFocus(tester, noteField), isTrue);
    });

    testWidgets('a typed note reaches the form, with no length limit', (
      tester,
    ) async {
      await pumpFields(tester);
      await openRow(tester);
      final note = 'Bedroom walls, two coats. ' * 20;

      await tester.enterText(noteField, note);
      await tester.pumpAndSettle();

      expect(dataOf().note, note);
      expect(textOf(tester, noteField), note);
    });

    testWidgets('keeps a typed note on one line when the row is closed and '
        'opened again', (tester) async {
      await pumpFields(tester);
      await openRow(tester);
      await tester.enterText(noteField, 'Bedroom walls only');
      await tester.pumpAndSettle();

      await tester.tap(summary('Waste 10%'));
      await tester.pumpAndSettle();
      expect(noteField, findsNothing);
      await openRow(tester);

      expect(dataOf().note, 'Bedroom walls only');
      expect(textOf(tester, noteField), 'Bedroom walls only');
      expect(
        tester
            .widget<TextField>(
              find.descendant(of: noteField, matching: find.byType(TextField)),
            )
            .maxLines,
        1,
      );
    });

    testWidgets('an emptied waste keeps the row open while the cursor moves '
        'to the note, and folds once it leaves the row', (tester) async {
      await pumpFields(tester);
      await openRow(tester);
      await typeWaste(tester, '');

      await tester.tap(noteField);
      await tester.pumpAndSettle();
      expect(noteField, findsOneWidget);

      await tester.tap(nameField);
      await tester.pumpAndSettle();
      expect(noteField, findsNothing);
      expect(summary('Waste —'), findsOneWidget);
    });

    testWidgets('with the app\'s own number pad, the waste opens it with 10 '
        'selected and the put-back key reading Back to 10%', (tester) async {
      final numberPad = ValueNotifier<NumberPadSession?>(null);
      addTearDown(numberPad.dispose);
      await pumpFields(tester, numberPad: numberPad);
      await openRow(tester);

      await tester.tap(wasteField);
      await tester.pump();

      final session = numberPad.value!;
      expect(session.controller.text, '10');
      expect(
        session.controller.selection,
        const TextSelection(baseOffset: 0, extentOffset: 2),
      );
      expect(session.putBackLabel, 'Back to 10%');
      expect(
        tester
            .widget<TextField>(
              find.descendant(of: wasteField, matching: find.byType(TextField)),
            )
            .keyboardType,
        TextInputType.none,
      );

      session.typeDigit(1);
      session.typeDigit(5);
      await tester.pumpAndSettle();

      expect(dataOf().wastePercent, 15);
      expect(summary('Waste 15%'), findsOneWidget);
    });

    testWidgets('with the app\'s own number pad, a waste emptied on the pad '
        'keeps the row open while the pad is up, and folds when it closes', (
      tester,
    ) async {
      final numberPad = ValueNotifier<NumberPadSession?>(null);
      addTearDown(numberPad.dispose);
      await pumpFields(tester, numberPad: numberPad);
      await openRow(tester);
      await tester.tap(wasteField);
      await tester.pump();

      numberPad.value!.backspace();
      await tester.pumpAndSettle();

      expect(dataOf().wastePercent, isNull);
      expect(numberPad.value, isNotNull);
      expect(wasteField, findsOneWidget);

      await tester.tap(nameField);
      await tester.pumpAndSettle();

      expect(numberPad.value, isNull);
      expect(wasteField, findsNothing);
      expect(summary('Waste —'), findsOneWidget);
    });
  });

  testWidgets('draws the trailing widget under the rate, inside the scroll', (
    tester,
  ) async {
    const trailingKey = Key('trailing');
    await pumpFields(
      tester,
      trailing: const SizedBox(key: trailingKey, height: 600),
    );

    final rate = tester.getRect(rateField);
    final trailing = tester.getRect(find.byKey(trailingKey));
    expect(trailing.top, greaterThan(rate.bottom));
    expect(
      find.ancestor(
        of: find.byKey(trailingKey),
        matching: find.byType(SingleChildScrollView),
      ),
      findsOneWidget,
    );
  });

  group('tallest field row', () {
    final nameRow = find.byKey(const Key('material_name_row'));
    final quantityRow = find.byKey(const Key('material_quantity_row'));
    final rateRow = find.byKey(const Key('material_rate_row'));

    ValueNotifier<double> tallestRow() {
      final tallest = ValueNotifier<double>(0);
      addTearDown(tallest.dispose);
      return tallest;
    }

    testWidgets('is the rate row, the tallest of name, quantity and rate', (
      tester,
    ) async {
      final tallest = tallestRow();
      await pumpFields(tester, tallestFieldRow: tallest);
      await tester.pumpAndSettle();

      final rateHeight = tester.getSize(rateRow).height;
      expect(tallest.value, rateHeight);
      expect(tester.getSize(nameRow).height, lessThan(rateHeight));
      expect(tester.getSize(quantityRow).height, lessThan(rateHeight));
    });

    testWidgets('at 2.0 text is 105 dp, as name, quantity and rate are each '
        'one storyboard field: 12 + 32 label + 4 + 48 value + 8 + 1 line', (
      tester,
    ) async {
      final tallest = tallestRow();
      await pumpFields(tester, tallestFieldRow: tallest, textScale: 2);
      await tester.pumpAndSettle();

      expect(tallest.value, 105);
      expect(tester.getSize(nameRow).height, 105);
      expect(tester.getSize(quantityRow).height, 105);
      expect(tester.getSize(rateRow).height, 105);
    });

    testWidgets('on the quantity screen is the quantity question', (
      tester,
    ) async {
      final tallest = tallestRow();
      await pumpFields(
        tester,
        tallestFieldRow: tallest,
        initialRateEntry: YourRateEntry(
          id: 'drywall-rate',
          companyId: 'company-1',
          itemName: 'Drywall',
          category: CostItemType.material,
          rate: const Money(amount: 14.75),
          unit: Unit.sheets,
          savedAt: DateTime.utc(2026, 1, 10),
        ),
      );
      await tester.pumpAndSettle();

      // The question block ends 16 above the Waste row.
      final form = Scrollable.of(tester.element(quantityField)).context;
      final formTop = tester.getRect(find.byWidget(form.widget)).top;
      final wasteRow = find.byKey(const Key('material_waste_row'));
      expect(rateRow, findsNothing);
      expect(
        tallest.value,
        tester.getRect(wasteRow).top - CoreSpacing.space4 - formTop,
      );
      expect(
        tester.getRect(quantityField).bottom - formTop,
        lessThanOrEqualTo(tallest.value),
      );
    });
  });

  group('opened from Your recents', () {
    final savedRate = YourRateEntry(
      id: 'paint-rate',
      companyId: 'company-1',
      itemName: 'Interior paint',
      category: CostItemType.material,
      rate: const Money(amount: 52),
      unit: Unit.liters,
      savedAt: DateTime.utc(2026, 1, 10),
    );
    // A saved rate with no unit cannot be added from the quantity screen, so
    // it still opens the full form.
    final unitless = savedRate.copyWith(unit: clearField);
    final drywall = savedRate.copyWith(
      itemName: '5/8" Type-X drywall',
      rate: const Money(amount: 14.75),
      unit: Unit.sheets,
    );

    testWidgets('a saved rate with a unit asks only how many', (tester) async {
      await pumpFields(tester, initialRateEntry: drywall);
      await tester.pumpAndSettle();

      expect(find.text('How many sheets?'), findsOneWidget);
      expect(textOf(tester, quantityField), isEmpty);
      expect(nameField, findsNothing);
      expect(rateField, findsNothing);
      expect(unitPill, findsNothing);
      expect(find.byKey(const Key('lookup_rate_button')), findsNothing);
    });

    testWidgets('a typed quantity reaches the form, with the unit word after '
        'it in the singular for one', (tester) async {
      await pumpFields(tester, initialRateEntry: drywall);
      await tester.pumpAndSettle();

      await tester.enterText(quantityField, '1');
      await tester.pump();
      expect(find.text('sheet'), findsOneWidget);

      await tester.enterText(quantityField, '25');
      await tester.pump();
      expect(find.text('sheets'), findsOneWidget);
      expect(bloc.state.data.quantity, 25);
      expect(bloc.state.data.lineTotal, 368.75);
      expect(bloc.state.data.isValid, isTrue);
    });

    testWidgets('the quantity keeps its limit of four decimals', (
      tester,
    ) async {
      await pumpFields(tester, initialRateEntry: drywall);
      await tester.pumpAndSettle();

      await tester.enterText(quantityField, '1.23456');
      await tester.pump();

      expect(textOf(tester, quantityField), isEmpty);
      await tester.enterText(quantityField, '1.2345');
      await tester.pump();
      expect(textOf(tester, quantityField), '1.2345');
    });

    testWidgets('a picked saved rate with no unit fills the name and rate of '
        'the full form', (tester) async {
      await pumpFields(tester, initialRateEntry: unitless);
      await tester.pumpAndSettle();

      expect(textOf(tester, nameField), 'Interior paint');
      expect(textOf(tester, rateField), '52');
      expect(textOf(tester, quantityField), isEmpty);
      expect(unitPill, findsOneWidget);
      expect(bloc.state.data.rateStatus, RateStatus.ownRateConfirmed);
      expect(bloc.state.data.hasUnsavedChanges, isFalse);
    });

    testWidgets('a picked saved rate opens with no waste: a dash, an empty '
        'field and the no-suggestion hint', (tester) async {
      await pumpFields(tester, initialRateEntry: savedRate);
      await tester.pumpAndSettle();
      final wasteSummary = find.text('Waste —', findRichText: true);

      expect(wasteSummary, findsOneWidget);
      expect(bloc.state.data.wastePercent, isNull);

      await tester.tap(wasteSummary);
      await tester.pumpAndSettle();

      expect(textOf(tester, find.byKey(const Key('material_waste_field'))), '');
      expect(
        find.text('No suggested waste for this material — add your own'),
        findsOneWidget,
      );
      expect(
        find.text('Suggested for a new material — change or clear anytime'),
        findsNothing,
      );
    });

    testWidgets('a rate with cents is put back as typed, not rounded', (
      tester,
    ) async {
      await pumpFields(
        tester,
        initialRateEntry: unitless.copyWith(rate: const Money(amount: 9.5)),
      );
      await tester.pumpAndSettle();

      expect(textOf(tester, rateField), '9.5');
    });

    testWidgets('shows a picked rate as currency until the field is tapped', (
      tester,
    ) async {
      await pumpFields(tester, initialRateEntry: unitless);
      await tester.pumpAndSettle();
      String shownRate() {
        final field = tester.widget<EditableText>(
          find.descendant(of: rateField, matching: find.byType(EditableText)),
        );
        return field.controller
            .buildTextSpan(
              context: tester.element(rateField),
              withComposing: false,
            )
            .toPlainText();
      }

      expect(shownRate(), r'$52.00');
      final currencyWidth = tester.getRect(rateField).width;

      await tester.tap(rateField);
      await tester.pumpAndSettle();

      expect(shownRate(), '52');
      // The field is as wide as what it shows, so the unit after it never
      // overlaps "$52.00".
      expect(tester.getRect(rateField).width, lessThan(currencyWidth));
    });

    testWidgets('a typed name fills the name and leaves the rate empty', (
      tester,
    ) async {
      await pumpFields(tester, initialName: 'primer');
      await tester.pumpAndSettle();

      expect(textOf(tester, nameField), 'primer');
      expect(textOf(tester, rateField), isEmpty);
      expect(bloc.state.data.itemName, 'primer');
      expect(bloc.state.data.hasUnsavedChanges, isFalse);
    });
  });

  group('looking up a rate', () {
    final lookupButton = find.byKey(const Key('lookup_rate_button'));
    final hint = find.byKey(const Key('material_rate_lookup_hint'));

    setUp(() {
      database.seedRow({
        'id': 'paint-rate',
        'company_id': 'company-1',
        'category': 'material',
        'item_name': 'Interior paint ProClassic',
        'rate_amount': 52.0,
        'rate_currency': 'USD',
        'unit': 'liters',
        'saved_at': '2026-01-10T00:00:00.000Z',
      });
    });

    Future<void> pickFromLookup(WidgetTester tester) async {
      await tester.tap(lookupButton);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('your_rate_row_paint-rate')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('material_lookup_use_button')));
      await tester.pumpAndSettle();
    }

    testWidgets('a picked rate goes back to its placeholder when the unit '
        'changes to one it is not counted in', (tester) async {
      await pumpFields(tester);
      await pickFromLookup(tester);
      expect(textOf(tester, rateField), '52');

      await pickUnit(tester, Unit.pounds);

      expect(textOf(tester, rateField), isEmpty);
      expect(placeholderIn(rateField), findsOneWidget);
      expect(bloc.state.data.rateStatus, RateStatus.missing);
    });

    testWidgets('closing the unit list without a pick keeps the picked rate, '
        'and a unit change after it still clears the rate', (tester) async {
      await pumpFields(tester);
      await pickFromLookup(tester);
      await tester.tap(unitPill);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('unit_option_pounds')), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('unit_option_pounds')), findsNothing);
      expect(textOf(tester, rateField), '52');
      expect(dataOf().attachedPrice, const AttachedPrice(buyUnit: Unit.liters));
      await pickUnit(tester, Unit.pounds);
      expect(placeholderIn(rateField), findsOneWidget);
    });

    testWidgets('a picked rate stays when its own unit is picked again', (
      tester,
    ) async {
      database.seedRow({
        'id': 'gallon-rate',
        'company_id': 'company-1',
        'category': 'material',
        'item_name': 'Primer',
        'rate_amount': 30.0,
        'rate_currency': 'USD',
        'unit': 'gallons',
        'saved_at': '2026-01-11T00:00:00.000Z',
      });
      await pumpFields(tester);
      await tester.tap(lookupButton);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('your_rate_row_gallon-rate')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('material_lookup_use_button')));
      await tester.pumpAndSettle();

      await pickUnit(tester, Unit.gallons);

      expect(textOf(tester, rateField), '30');
      expect(bloc.state.data.rate, 30);
    });

    testWidgets('an empty rate shows the search button and the hint under it', (
      tester,
    ) async {
      await pumpFields(tester);
      await tester.pumpAndSettle();

      expect(lookupButton, findsOneWidget);
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      final searchIcon = l10n.materialRateLookupHintSearchIcon;
      final hintText = find.descendant(
        of: hint,
        matching: find.text(
          l10n.materialRateLookupHint(searchIcon),
          findRichText: true,
        ),
      );
      expect(hintText, findsOneWidget);
      final spans = <TextSpan>[];
      tester.widget<RichText>(hintText).text.visitChildren((span) {
        if (span is TextSpan) spans.add(span);
        return true;
      });
      final boldSpan = spans.singleWhere((span) => span.text == searchIcon);
      expect(
        boldSpan.style!.fontWeight,
        tester.element(hint).textTheme.bodySmallSemiBold.fontWeight,
      );
      expect(
        boldSpan.style!.color,
        tester.element(hint).colorTheme.textHeadline,
      );
    });

    testWidgets('a translation without the bold words shows the hint as '
        'plain text', (tester) async {
      await pumpFields(
        tester,
        localizationsDelegates: [
          const _HintWithoutBoldWordsDelegate(),
          ...AppLocalizations.localizationsDelegates,
        ],
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.descendant(
          of: hint,
          matching: find.text(_HintWithoutBoldWords.hint, findRichText: true),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a typed rate removes the search button and the hint', (
      tester,
    ) async {
      await pumpFields(tester);
      await tester.enterText(rateField, '12');
      await tester.pumpAndSettle();

      expect(lookupButton, findsNothing);
      expect(hint, findsNothing);
    });

    testWidgets('the search button opens Look up a rate searched on the typed '
        'name', (tester) async {
      await pumpFields(tester);
      await tester.enterText(nameField, 'interior paint');

      await tester.tap(lookupButton);
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('your_rates_search_field')),
          matching: find.text('interior paint'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('your_rate_row_paint-rate')), findsOneWidget);
    });

    for (final offset in [-15, 15]) {
      testWidgets('a tap ${offset.abs()} dp ${offset < 0 ? 'above' : 'below'} '
          'the search button centre opens Look up a rate', (tester) async {
        await pumpFields(tester);
        await tester.enterText(nameField, 'interior paint');

        await tester.tapAt(
          tester.getCenter(lookupButton) + Offset(0, offset.toDouble()),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('your_rates_search_field')),
          findsOneWidget,
        );
      });
    }

    testWidgets('a picked saved rate empties the suggested waste: a dash, an '
        'empty field and the no-suggestion hint', (tester) async {
      await pumpFields(tester);
      await tester.enterText(nameField, 'interior paint');

      await pickFromLookup(tester);
      final wasteSummary = find.text('Waste —', findRichText: true);

      expect(wasteSummary, findsOneWidget);
      await tester.tap(wasteSummary);
      await tester.pumpAndSettle();
      expect(textOf(tester, find.byKey(const Key('material_waste_field'))), '');
      expect(
        find.text('No suggested waste for this material — add your own'),
        findsOneWidget,
      );
    });

    testWidgets('a picked saved rate has no tag and no offer to save it', (
      tester,
    ) async {
      await pumpFields(tester);
      await tester.enterText(nameField, 'interior paint');

      await pickFromLookup(tester);

      expect(find.byKey(const Key('rate_status_badge')), findsNothing);
      expect(
        find.byKey(const Key('save_as_default_helper_text')),
        findsNothing,
      );
    });

    testWidgets('a picked rate fills the rate and unit, keeps the typed name '
        'and removes the search button', (tester) async {
      await pumpFields(tester);
      await tester.enterText(nameField, 'interior paint');

      await pickFromLookup(tester);

      expect(textOf(tester, nameField), 'interior paint');
      expect(textOf(tester, rateField), '52');
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(
        find.descendant(
          of: unitPill,
          matching: find.text(l10n.unitSymbolLiters),
        ),
        findsOneWidget,
      );
      expect(lookupButton, findsNothing);
      expect(bloc.state.data.rateStatus, RateStatus.ownRateConfirmed);
    });

    testWidgets('clearing a picked rate brings the search button and the '
        'hint back', (tester) async {
      await pumpFields(tester);
      await tester.enterText(nameField, 'interior paint');
      await pickFromLookup(tester);
      expect(lookupButton, findsNothing);

      await tester.enterText(rateField, '');
      await tester.pumpAndSettle();

      expect(lookupButton, findsOneWidget);
      expect(hint, findsOneWidget);
      expect(bloc.state.data.rateStatus, RateStatus.missing);
    });

    testWidgets('a picked rate fills the name too while it is empty', (
      tester,
    ) async {
      await pumpFields(tester);

      await pickFromLookup(tester);

      expect(textOf(tester, nameField), 'Interior paint ProClassic');
    });

    testWidgets('closing Look up a rate without a pick changes nothing', (
      tester,
    ) async {
      await pumpFields(tester);
      await tester.tap(lookupButton);
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(textOf(tester, rateField), isEmpty);
      expect(lookupButton, findsOneWidget);
    });
  });

  group('picking a sample cost file rate', () {
    const proClassic = SampleRateRow(
      id: 'proclassic',
      productName: 'ProClassic',
      rate: Money(amount: 52),
      unit: Unit.liters,
    );

    const premiumPlus = SampleRateRow(
      id: 'premium',
      productName: 'Premium Plus',
      rate: Money(amount: 38),
      unit: Unit.liters,
    );

    Future<void> pickSample(
      WidgetTester tester, {
      String id = 'proclassic',
    }) async {
      await tester.tap(find.byKey(const Key('lookup_rate_button')));
      await tester.pumpAndSettle();
      final row = find.byKey(Key('sample_rate_row_$id'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('material_lookup_use_button')));
      await tester.pumpAndSettle();
    }

    for (final (unit, keepsRate) in [
      (Unit.squareFeet, true),
      (Unit.pounds, false),
    ]) {
      testWidgets('a sample rate that covers square feet '
          '${keepsRate ? 'stays' : 'clears'} on a change to ${unit.name}', (
        tester,
      ) async {
        const covering = SampleRateRow(
          id: 'covering',
          productName: 'ProClassic',
          rate: Money(amount: 52),
          unit: Unit.gallons,
          coverage: 400,
          coverageUnit: Unit.squareFeet,
        );
        await pumpFields(tester, sampleRows: const [covering]);
        await pickSample(tester, id: 'covering');

        await pickUnit(tester, unit);

        expect(textOf(tester, rateField), keepsRate ? '52' : isEmpty);
        expect(bloc.state.data.rate, keepsRate ? 52 : isNull);
      });
    }

    testWidgets('appends the product to the typed name and fills the rate '
        'tagged Sample rate', (tester) async {
      await pumpFields(tester, sampleRows: const [proClassic]);
      await tester.enterText(nameField, 'Interior paint');

      await pickSample(tester);

      expect(textOf(tester, nameField), 'Interior paint · ProClassic');
      expect(textOf(tester, rateField), '52');
      expect(bloc.state.data.itemName, 'Interior paint · ProClassic');
      expect(bloc.state.data.rateStatus, RateStatus.sampleRateUnverified);
    });

    testWidgets('a second sample pick replaces the first product in the '
        'name', (tester) async {
      await pumpFields(tester, sampleRows: const [proClassic, premiumPlus]);
      await tester.enterText(nameField, 'Interior paint');
      await pickSample(tester);
      await tester.enterText(rateField, '');
      await tester.pumpAndSettle();

      await pickSample(tester, id: 'premium');

      expect(textOf(tester, nameField), 'Interior paint · Premium Plus');
      expect(textOf(tester, rateField), '38');
      expect(bloc.state.data.itemName, 'Interior paint · Premium Plus');
    });

    testWidgets('a name typed after a sample pick is the one the next pick '
        'adds to', (tester) async {
      await pumpFields(tester, sampleRows: const [proClassic, premiumPlus]);
      await tester.enterText(nameField, 'Interior paint');
      await pickSample(tester);
      await tester.enterText(nameField, 'Exterior paint');
      await tester.enterText(rateField, '');
      await tester.pumpAndSettle();

      await pickSample(tester, id: 'premium');

      expect(textOf(tester, nameField), 'Exterior paint · Premium Plus');
    });

    void seedOwnPaintRate() => database.seedRow({
      'id': 'own-paint',
      'company_id': 'company-1',
      'category': 'material',
      'item_name': 'Interior paint',
      'rate_amount': 40.0,
      'rate_currency': 'USD',
      'unit': 'liters',
      'saved_at': '2026-01-10T00:00:00.000Z',
    });

    Future<void> clearRateAndPickOwnPaintRate(WidgetTester tester) async {
      await tester.enterText(rateField, '');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('lookup_rate_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('your_rates_search_field')),
        'interior paint',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('your_rate_row_own-paint')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('material_lookup_use_button')));
      await tester.pumpAndSettle();
    }

    testWidgets('a saved-rate pick after a sample pick goes back to the '
        'typed name', (tester) async {
      seedOwnPaintRate();
      await pumpFields(tester, sampleRows: const [proClassic]);
      await tester.enterText(nameField, 'Interior paint');
      await pickSample(tester);

      await clearRateAndPickOwnPaintRate(tester);

      expect(textOf(tester, nameField), 'Interior paint');
      expect(textOf(tester, rateField), '40');
      expect(bloc.state.data.itemName, 'Interior paint');
      expect(bloc.state.data.rateStatus, RateStatus.ownRateConfirmed);
    });

    testWidgets('a saved-rate pick after a sample pick with no typed name '
        'takes the saved name', (tester) async {
      seedOwnPaintRate();
      await pumpFields(tester, sampleRows: const [proClassic]);
      await pickSample(tester);

      await clearRateAndPickOwnPaintRate(tester);

      expect(textOf(tester, nameField), 'Interior paint');
      expect(bloc.state.data.itemName, 'Interior paint');
    });

    testWidgets('a sample pick after a saved-rate pick adds to the name '
        'the saved pick left', (tester) async {
      seedOwnPaintRate();
      await pumpFields(tester, sampleRows: const [proClassic, premiumPlus]);
      await tester.enterText(nameField, 'Interior paint');
      await pickSample(tester);
      await clearRateAndPickOwnPaintRate(tester);
      await tester.enterText(rateField, '');
      await tester.pumpAndSettle();

      await pickSample(tester, id: 'premium');

      expect(textOf(tester, nameField), 'Interior paint · Premium Plus');
    });

    testWidgets('tags the rate Sample rate beside the Rate label, and says '
        'what saving it as the default does', (tester) async {
      await pumpFields(tester, sampleRows: const [proClassic]);
      await tester.enterText(nameField, 'Interior paint');
      await tester.enterText(quantityField, '2');
      await tester.tap(unitPill);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('unit_option_gallons')));
      await tester.tap(find.byKey(const Key('unit_option_gallons')));
      await tester.pumpAndSettle();

      await pickSample(tester);

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(
        find.descendant(
          of: find.byKey(const Key('rate_status_badge')),
          matching: find.text(l10n.materialSampleRateBadge),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('save_as_default_helper_text')),
          matching: find.text(
            l10n.materialSaveAsDefaultHelperText(
              r'$52.00 /l',
              l10n.yourRatesName,
              'interior paint',
            ),
            findRichText: true,
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('draws "Your rates" in the save line in semibold', (
      tester,
    ) async {
      await pumpFields(tester, sampleRows: const [proClassic]);
      await tester.enterText(nameField, 'Interior paint');

      await pickSample(tester);

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      final line = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const Key('save_as_default_helper_text')),
          matching: find.byWidgetPredicate(
            (widget) => widget is Text && widget.textSpan != null,
          ),
        ),
      );
      final yourRates = (line.textSpan! as TextSpan).children!
          .whereType<TextSpan>()
          .singleWhere((span) => span.text == l10n.yourRatesName);
      expect(yourRates.style!.fontWeight, FontWeight.w600);
    });

    testWidgets('names the product in the save line when no name was typed', (
      tester,
    ) async {
      await pumpFields(tester, sampleRows: const [proClassic]);

      await pickSample(tester);

      expect(
        find.descendant(
          of: find.byKey(const Key('save_as_default_helper_text')),
          matching: find.textContaining(
            'next time you add proclassic.',
            findRichText: true,
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('typing over the sample price removes the tag and keeps the '
        'offer to save the typed price', (tester) async {
      await pumpFields(tester, sampleRows: const [proClassic]);
      await pickSample(tester);

      await tester.enterText(rateField, '60');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('rate_status_badge')), findsNothing);
      expect(
        find.byKey(const Key('save_as_default_helper_text')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('save_as_default_helper_text')),
          matching: find.textContaining(r'$60.00', findRichText: true),
        ),
        findsOneWidget,
      );
    });

    testWidgets('clearing the sample price removes the tag and the save line '
        'and brings back the look-up hint', (tester) async {
      await pumpFields(tester, sampleRows: const [proClassic]);
      await pickSample(tester);
      expect(find.byKey(const Key('rate_status_badge')), findsOneWidget);

      await tester.enterText(rateField, '');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('rate_status_badge')), findsNothing);
      expect(
        find.byKey(const Key('save_as_default_helper_text')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('material_rate_lookup_hint')),
        findsOneWidget,
      );
    });

    testWidgets('the save line follows every edit of the price and name', (
      tester,
    ) async {
      await pumpFields(tester, sampleRows: const [proClassic]);
      await pickSample(tester);

      await tester.enterText(rateField, '60');
      await tester.pumpAndSettle();
      await tester.enterText(rateField, '65');
      await tester.enterText(nameField, 'Primer');
      await tester.pumpAndSettle();

      final helper = find.byKey(const Key('save_as_default_helper_text'));
      expect(
        find.descendant(
          of: helper,
          matching: find.textContaining(r'$65.00', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: helper,
          matching: find.textContaining('primer', findRichText: true),
        ),
        findsOneWidget,
      );
    });

    testWidgets('uses the product alone as the name while none is typed', (
      tester,
    ) async {
      await pumpFields(tester, sampleRows: const [proClassic]);

      await pickSample(tester);

      expect(textOf(tester, nameField), 'ProClassic');
    });
  });

  group('Save as my default', () {
    const proClassic = SampleRateRow(
      id: 'proclassic',
      productName: 'ProClassic',
      rate: Money(amount: 52),
      unit: Unit.liters,
    );
    final link = find.byKey(const Key('save_as_default_link'));
    final badge = find.byKey(const Key('rate_status_badge'));

    Future<void> openVerify(WidgetTester tester) async {
      await pumpFields(tester, sampleRows: const [proClassic]);
      await tester.enterText(nameField, 'Interior paint');
      await tester.tap(find.byKey(const Key('lookup_rate_button')));
      await tester.pumpAndSettle();
      final row = find.byKey(const Key('sample_rate_row_proclassic'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('material_lookup_use_button')));
      await tester.pumpAndSettle();
    }

    Future<List<YourRateEntry>> savedMaterials() async {
      final result = await Modular.get<YourRatesRepository>().search(
        '',
        category: CostItemType.material,
        companyId: 'company-1',
      );
      return result.getRightOrNull()!;
    }

    testWidgets('saves the sample rate to Your rates under the material name, '
        'with its unit as the entry label', (tester) async {
      await openVerify(tester);

      await tester.tap(link);
      await tester.pumpAndSettle();

      final saved = (await savedMaterials()).single;
      expect(saved.itemName, 'Interior paint · ProClassic');
      expect(saved.rate.amount, 52);
      expect(saved.unit, Unit.liters);
      expect(saved.entryLabel, 'liters');
    });

    testWidgets('a screen reader finds the link as a 48 dp tall button and '
        'its tap saves the rate', (tester) async {
      final handle = tester.ensureSemantics();
      await openVerify(tester);

      final node = tester.getSemantics(link);
      expect(node.rect.height, TapZone.minSize);
      expect(
        node,
        isSemantics(
          label: 'Save as my default',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      tester.semantics.tap(find.semantics.byLabel('Save as my default'));
      await tester.pumpAndSettle();

      expect((await savedMaterials()).single.rate.amount, 52);
      handle.dispose();
    });

    testWidgets('while the save runs a screen reader finds the link with no '
        'tap action', (tester) async {
      final handle = tester.ensureSemantics();
      await openVerify(tester);
      database.insertGate = Completer<void>();

      await tester.tap(link);
      await tester.pump();
      expect(
        tester.getSemantics(link),
        isSemantics(
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
          hasTapAction: false,
        ),
      );
      database.insertGate!.complete();
      await tester.pumpAndSettle();
      handle.dispose();
    });

    testWidgets('a tap 20 dp above the link centre saves the rate', (
      tester,
    ) async {
      await openVerify(tester);

      await tester.tapAt(tester.getCenter(link) + const Offset(0, -20));
      await tester.pumpAndSettle();

      expect((await savedMaterials()).single.rate.amount, 52);
    });

    testWidgets('a tap 19 dp below the link centre, just above the Rate '
        "row's line, saves the rate", (tester) async {
      await openVerify(tester);
      final line = tester.getRect(
        find.descendant(
          of: find.byKey(const Key('material_rate_row')),
          matching: find.byKey(SheetFieldRow.dividerKey),
        ),
      );
      expect(line.top - tester.getCenter(link).dy, 20);

      await tester.tapAt(tester.getCenter(link) + const Offset(0, 19));
      await tester.pumpAndSettle();

      expect((await savedMaterials()).single.rate.amount, 52);
    });

    testWidgets('while the save runs, Add to estimate adds nothing; once it '
        'ends the line is added with no tag', (tester) async {
      await openVerify(tester);
      await tester.enterText(quantityField, '3');
      final gate = Completer<void>();
      database.insertGate = gate;
      addTearDown(() {
        if (!gate.isCompleted) gate.complete();
      });

      await tester.tap(link);
      await tester.pump();
      expect(dataOf().isRateSaveRunning, isTrue);
      bloc.add(const MaterialCostFormSubmitted(estimateId: 'estimate-1'));
      await tester.pump();
      expect(database.costItems.rows, isEmpty);

      gate.complete();
      await tester.pumpAndSettle();
      expect(dataOf().isRateSaveRunning, isFalse);
      bloc.add(const MaterialCostFormSubmitted(estimateId: 'estimate-1'));
      await tester.pumpAndSettle();
      expect(
        database.costItems.rows.single['rate_status'],
        'own_rate_confirmed',
      );
    });

    testWidgets('a rate saved as the default is marked used once the line is '
        'added, so it reads "Used today"', (tester) async {
      await openVerify(tester);
      await tester.enterText(quantityField, '3');
      await tester.tap(link);
      await tester.pumpAndSettle();

      bloc.add(const MaterialCostFormSubmitted(estimateId: 'estimate-1'));
      await tester.pumpAndSettle();

      final saved = (await savedMaterials()).single;
      expect(database.updatedRowIds, [saved.id]);
      expect(saved.lastUsedAt, isNotNull);
    });

    for (final offset in [-15, 15]) {
      testWidgets('a tap ${offset.abs()} dp ${offset < 0 ? 'above' : 'below'} '
          'the link centre saves the rate', (tester) async {
        await openVerify(tester);

        await tester.tapAt(
          tester.getCenter(link) + Offset(0, offset.toDouble()),
        );
        await tester.pumpAndSettle();

        expect(await savedMaterials(), hasLength(1));
      });
    }

    testWidgets('once saved, the tag and the link go and the line says it '
        'is saved', (tester) async {
      await openVerify(tester);

      await tester.tap(link);
      await tester.pumpAndSettle();

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(badge, findsNothing);
      expect(link, findsNothing);
      expect(
        find.byKey(const Key('save_as_default_helper_text')),
        findsNothing,
      );
      expect(
        find.text(
          l10n.materialSavedToYourRatesHint(
            l10n.yourRatesName,
            'interior paint',
          ),
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(bloc.state.data.rateStatus, RateStatus.ownRateConfirmed);
    });

    testWidgets('while the save runs the link reads as disabled, and a '
        'second tap saves nothing more', (tester) async {
      final handle = tester.ensureSemantics();
      await openVerify(tester);
      database.insertGate = Completer<void>();

      await tester.tap(link);
      await tester.pump();
      expect(
        tester.getSemantics(link),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
      );
      await tester.tap(link);
      await tester.pump();
      database.insertGate!.complete();
      await tester.pumpAndSettle();

      expect(database.insertedRows, hasLength(1));
      handle.dispose();
    });

    testWidgets('while Add to estimate saves the line, the link reads as '
        'disabled and a tap saves nothing', (tester) async {
      final handle = tester.ensureSemantics();
      await openVerify(tester);
      await tester.enterText(quantityField, '3');
      final lineSave = Completer<void>();
      database.costItems.writeGate = lineSave;
      addTearDown(() {
        if (!lineSave.isCompleted) lineSave.complete();
      });

      bloc.add(const MaterialCostFormSubmitted(estimateId: 'estimate-1'));
      await tester.pump();
      expect(bloc.state, isA<MaterialCostFormSubmitting>());
      expect(
        tester.getSemantics(link),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
      );
      await tester.tap(link);
      await tester.pump();

      lineSave.complete();
      await tester.pumpAndSettle();
      expect(database.insertedRows, isEmpty);
      handle.dispose();
    });

    testWidgets('after Add to estimate fails, the link is enabled again', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await openVerify(tester);
      await tester.enterText(quantityField, '3');
      final lineSave = Completer<void>();
      database.costItems.writeGate = lineSave;

      bloc.add(const MaterialCostFormSubmitted(estimateId: 'estimate-1'));
      await tester.pump();
      lineSave.completeError(StateError('disk full'));
      await tester.pumpAndSettle();

      expect(bloc.state, isA<MaterialCostFormFailure>());
      expect(
        tester.getSemantics(link),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: true),
      );
      handle.dispose();
    });

    testWidgets('while the save runs, a tap 20 dp under the link centre saves '
        'nothing more', (tester) async {
      await openVerify(tester);
      database.insertGate = Completer<void>();

      await tester.tap(link);
      await tester.pump();
      await tester.tapAt(tester.getCenter(link) + const Offset(0, 20));
      await tester.pump();
      database.insertGate!.complete();
      await tester.pumpAndSettle();

      expect(database.insertedRows, hasLength(1));
    });

    testWidgets('the saved line goes once the name is changed', (tester) async {
      await openVerify(tester);
      await tester.tap(link);
      await tester.pumpAndSettle();

      await tester.enterText(nameField, 'Primer');
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('saved_as_default_helper_text')),
        findsNothing,
      );
    });

    testWidgets('a failed save ends the running save, so Add to estimate is '
        'enabled again', (tester) async {
      await openVerify(tester);
      final gate = Completer<void>();
      database
        ..insertGate = gate
        ..failRowInserts = true;
      addTearDown(() {
        if (!gate.isCompleted) gate.complete();
      });

      await tester.tap(link);
      await tester.pump();
      expect(dataOf().isRateSaveRunning, isTrue);

      gate.complete();
      await tester.pumpAndSettle();
      expect(dataOf().isRateSaveRunning, isFalse);
    });

    testWidgets('a failed save keeps the tag and the link and says the rate '
        'was not saved', (tester) async {
      await openVerify(tester);
      database.executeError = StateError('disk full');

      await tester.tap(link);
      await tester.pumpAndSettle();

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(badge, findsOneWidget);
      expect(link, findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('save_as_default_error')),
          matching: find.text(l10n.yourRatesSaveFailedError),
        ),
        findsOneWidget,
      );
      expect(bloc.state.data.rateStatus, RateStatus.sampleRateUnverified);
    });

    testWidgets('a failed save is read out by a screen reader as it appears', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await openVerify(tester);
      database.executeError = StateError('disk full');

      await tester.tap(link);
      await tester.pumpAndSettle();

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(
        tester.getSemantics(find.text(l10n.yourRatesSaveFailedError)),
        isSemantics(isLiveRegion: true),
      );
      handle.dispose();
    });

    testWidgets('a second try after a failure saves the rate', (tester) async {
      await openVerify(tester);
      database.executeError = StateError('disk full');
      await tester.tap(link);
      await tester.pumpAndSettle();

      database.executeError = null;
      await tester.tap(link);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('save_as_default_error')), findsNothing);
      expect(badge, findsNothing);
      expect(await savedMaterials(), hasLength(1));
    });

    testWidgets('a name and unit already in Your rates asks for a label and '
        'saves the rate under it', (tester) async {
      database.seedRow({
        'id': 'old-paint',
        'company_id': 'company-1',
        'category': 'material',
        'item_name': 'Interior paint · ProClassic',
        'rate_amount': 48.0,
        'rate_currency': 'USD',
        'unit': 'liters',
        'entry_label': 'liters',
        'saved_at': '2026-01-01T00:00:00.000Z',
      });
      await openVerify(tester);

      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('entry_label_dialog_title')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('entry_label_field')),
        'Supplier A',
      );
      await tester.tap(find.byKey(const Key('entry_label_dialog_save_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('entry_label_dialog_title')), findsNothing);
      expect(badge, findsNothing);
      final labels = (await savedMaterials()).map((e) => e.entryLabel);
      expect(labels, containsAll(['liters', 'Supplier A']));
    });

    void seedSavedProClassic() => database.seedRow({
      'id': 'old-paint',
      'company_id': 'company-1',
      'category': 'material',
      'item_name': 'Interior paint · ProClassic',
      'rate_amount': 48.0,
      'rate_currency': 'USD',
      'unit': 'liters',
      'entry_label': 'liters',
      'saved_at': '2026-01-01T00:00:00.000Z',
    });

    testWidgets('the Name this rate dialog speaks of a material, never of '
        'equipment', (tester) async {
      seedSavedProClassic();
      await openVerify(tester);

      await tester.tap(link);
      await tester.pumpAndSettle();

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(
        find.text(l10n.yourRatesMaterialEntryLabelDialogBody),
        findsOneWidget,
      );
      expect(find.textContaining('equipment'), findsNothing);
    });

    testWidgets('a label already in use shows one dialog with the taken-name '
        'error', (tester) async {
      seedSavedProClassic();
      await openVerify(tester);
      await tester.tap(link);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('entry_label_field')),
        'liters',
      );
      await tester.tap(find.byKey(const Key('entry_label_dialog_save_button')));
      await tester.pumpAndSettle();

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(find.byKey(const Key('entry_label_dialog_title')), findsOneWidget);
      expect(find.text(l10n.yourRatesEntryLabelTakenError), findsOneWidget);
    });

    testWidgets('Cancel closes the dialog, keeps the tag and the link, shows '
        'no error and saves nothing new', (tester) async {
      seedSavedProClassic();
      await openVerify(tester);
      await tester.tap(link);
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('entry_label_dialog_cancel_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('entry_label_dialog_title')), findsNothing);
      expect(badge, findsOneWidget);
      expect(link, findsOneWidget);
      expect(find.byKey(const Key('save_as_default_error')), findsNothing);
      expect(await savedMaterials(), hasLength(1));
    });

    testWidgets('a new rate typed after a failed save clears the failure '
        'line', (tester) async {
      await openVerify(tester);
      database.executeError = StateError('disk full');
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('save_as_default_error')), findsOneWidget);

      await tester.enterText(rateField, '60');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('save_as_default_error')), findsNothing);
    });

    testWidgets('a new rate from the number pad after a failed save clears '
        'the failure line', (tester) async {
      await openVerify(tester);
      database.executeError = StateError('disk full');
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('save_as_default_error')), findsOneWidget);

      // The pad sends the rate to the form without the field's onChanged.
      bloc.add(const MaterialRateUpdated('60'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('save_as_default_error')), findsNothing);
    });

    testWidgets('the link is not offered for a rate picked from Your rates', (
      tester,
    ) async {
      database.seedRow({
        'id': 'paint-rate',
        'company_id': 'company-1',
        'category': 'material',
        'item_name': 'Interior paint',
        'rate_amount': 52.0,
        'rate_currency': 'USD',
        'unit': 'liters',
        'saved_at': '2026-01-10T00:00:00.000Z',
      });
      await pumpFields(tester);
      await tester.enterText(nameField, 'interior paint');
      await tester.tap(find.byKey(const Key('lookup_rate_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('your_rate_row_paint-rate')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('material_lookup_use_button')));
      await tester.pumpAndSettle();

      expect(link, findsNothing);
    });
  });
}

class _HintWithoutBoldWords extends AppLocalizationsEn {
  static const hint = 'Never priced this? Look it up in the cost file.';

  @override
  String materialRateLookupHint(String searchIcon) => hint;
}

class _HintWithoutBoldWordsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _HintWithoutBoldWordsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<AppLocalizations> load(Locale locale) =>
      // ignore: no_direct_instantiation, reason: a test-local translation
      SynchronousFuture(_HintWithoutBoldWords());

  @override
  bool shouldReload(_HintWithoutBoldWordsDelegate old) => false;
}
