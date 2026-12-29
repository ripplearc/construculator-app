import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/features/preview/domain/validators/markup_field_validator.dart';
import 'package:construculator/features/preview/presentation/bloc/markup_form_bloc/markup_form_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/markup_sheet_bloc/markup_sheet_bloc.dart';
import 'package:construculator/features/preview/presentation/widgets/markup_form_sheet.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/screenshot/font_loader.dart';

const _lines = [
  MarkupLine(
    id: 'flooring',
    category: MarkupCategory.material,
    quantity: 410.67,
    unitPriceCents: 250,
  ),
  MarkupLine(
    id: 'paint',
    category: MarkupCategory.material,
    quantity: 3.3,
    unitPriceCents: 5200,
  ),
  MarkupLine(
    id: 'drywall',
    category: MarkupCategory.material,
    quantity: 14.575,
    unitPriceCents: 1450,
  ),
  MarkupLine(
    id: 'tape',
    category: MarkupCategory.material,
    quantity: 3,
    unitPriceCents: 900,
  ),
  MarkupLine(
    id: 'hang',
    category: MarkupCategory.labor,
    quantity: 16,
    unitPriceCents: 5200,
  ),
  MarkupLine(
    id: 'closet',
    category: MarkupCategory.labor,
    quantity: 10,
    unitPriceCents: 7250,
  ),
  MarkupLine(
    id: 'excavator',
    category: MarkupCategory.equipment,
    quantity: 4,
    unitPriceCents: 14500,
  ),
  MarkupLine(
    id: 'delivery',
    category: MarkupCategory.equipment,
    quantity: 1,
    unitPriceCents: 8500,
  ),
];

const _none = AppliedMarkup.none;
const _perCategory = AppliedMarkup(
  mode: MarkupMode.perCategory,
  lastOverall: PercentMarkupRate(15),
  perCategory: {
    MarkupCategory.material: PercentMarkupRate(20),
    MarkupCategory.labor: AmountMarkupRate(20000),
    MarkupCategory.equipment: PercentMarkupRate(10),
  },
);

const _largest = AppliedMarkup(
  mode: MarkupMode.perCategory,
  lastOverall: AmountMarkupRate(99999999),
  perCategory: {
    MarkupCategory.material: AmountMarkupRate(99999999),
    MarkupCategory.labor: AmountMarkupRate(99999999),
    MarkupCategory.equipment: PercentMarkupRate(999),
  },
);

class _TestModule extends Module {
  @override
  void binds(Injector i) {
    i.add<MarkupFormBloc>(MarkupFormBloc.new);
  }
}

void main() {
  final l10n = AppLocalizationsEn();
  late MarkupFormBloc bloc;
  AppliedMarkup? applied;
  var closed = false;

  setUpAll(loadAppFontsAll);

  setUp(() {
    Modular.init(_TestModule());
    applied = null;
    closed = false;
  });

  tearDown(() async {
    await bloc.close();
    Modular.destroy();
  });

  Future<void> openForm(
    WidgetTester tester,
    AppliedMarkup markup,
    MarkupFormRequest request, {
    bool showMarkup = false,
  }) async {
    bloc = Modular.get<MarkupFormBloc>();
    await tester.binding.setSurfaceSize(const Size(412, 917));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    bloc.add(
      MarkupFormStarted(markup: markup, request: request, lines: _lines),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: createTestTheme(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BlocProvider.value(
          value: bloc,
          child: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: MarkupFormSheet(
                showMarkup: showMarkup,
                onApply: (markup) => applied = markup,
                onClose: () => closed = true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> press(WidgetTester tester, String keys) async {
    for (final key in keys.split('')) {
      await tester.tap(
        find.byKey(
          key == '.'
              ? const Key('calc_key_decimal')
              : Key('calc_key_${_digitNames[int.parse(key)]}'),
        ),
      );
      await tester.pump();
    }
  }

  testWidgets('a new estimate shows its cost with 0% and Apply on', (
    tester,
  ) async {
    await openForm(
      tester,
      _none,
      const MarkupFormRequest(mode: MarkupMode.overall),
    );

    expect(
      tester.widget<Text>(find.byKey(MarkupFormSheet.totalKey)).data,
      '\$3,658.62',
    );
    expect(
      find.text(l10n.markupFormCostAndNoMarkup('\$3,658.62')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(CoreNumberKeypad.confirmButtonKey));

    expect(applied!.isNone, isTrue);
  });

  testWidgets('typing 18 updates the total at once and turns Apply on', (
    tester,
  ) async {
    await openForm(
      tester,
      _none,
      const MarkupFormRequest(mode: MarkupMode.overall),
    );

    await press(tester, '18');

    expect(
      tester.widget<Text>(find.byKey(MarkupFormSheet.totalKey)).data,
      '\$4,317.17',
    );
    expect(
      find.text(l10n.markupFormCostAndMarkup('\$3,658.62', '\$658.55')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(CoreNumberKeypad.confirmButtonKey));

    expect(applied!.lastOverall, const PercentMarkupRate(18));
  });

  testWidgets('a key past 999 shows the hint and keeps the value', (
    tester,
  ) async {
    await openForm(
      tester,
      _none,
      const MarkupFormRequest(mode: MarkupMode.overall),
    );

    await press(tester, '9990');

    expect(find.text(l10n.markupHintRateTooLarge), findsOneWidget);
    expect(find.byKey(MarkupFormSheet.hintKey), findsOneWidget);
  });

  testWidgets('delete takes the hint away', (tester) async {
    await openForm(
      tester,
      _none,
      const MarkupFormRequest(mode: MarkupMode.overall),
    );
    await press(tester, '9990');

    await tester.tap(find.byKey(const Key('calc_key_delete')));
    await tester.pump();

    expect(find.byKey(MarkupFormSheet.hintKey), findsNothing);
  });

  testWidgets('the decimal and delete keys edit the value', (tester) async {
    await openForm(
      tester,
      _none,
      const MarkupFormRequest(mode: MarkupMode.overall),
    );
    final field = find.byKey(MarkupFormSheet.overallFieldKey);
    await press(tester, '12.5');
    await tester.pump();
    expect(
      find.descendant(of: field, matching: find.text('12.5%')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('calc_key_delete')));
    await tester.tap(find.byKey(const Key('calc_key_delete')));
    await tester.pump();
    await tester.pump();

    expect(
      find.descendant(of: field, matching: find.text('12%')),
      findsOneWidget,
    );
  });

  for (final (mode, fieldKey) in [
    (MarkupMode.overall, MarkupFormSheet.overallFieldKey),
    (MarkupMode.perCategory, MarkupFormSheet.rowFieldKey(MarkupCategory.labor)),
  ]) {
    testWidgets('the dollar button turns the field of the ${mode.name} tab '
        'into an amount', (tester) async {
      await openForm(tester, _none, MarkupFormRequest(mode: mode));
      final field = find.byKey(fieldKey);

      await tester.tap(find.descendant(of: field, matching: find.text(r'$')));
      await tester.pump();
      await tester.pump();
      await press(tester, '7');
      await tester.pump();

      expect(
        find.descendant(of: field, matching: find.text(r'$7')),
        findsOneWidget,
      );
    });
  }

  testWidgets('a preset chip sets the rate', (tester) async {
    await openForm(
      tester,
      _none,
      const MarkupFormRequest(mode: MarkupMode.overall),
    );

    await tester.tap(find.byKey(MarkupFormSheet.presetKey(15)));
    await tester.pump();

    expect(
      tester.widget<Text>(find.byKey(MarkupFormSheet.totalKey)).data,
      '\$4,209.58',
    );
  });

  testWidgets('Apply hands over the markup and the X closes the form', (
    tester,
  ) async {
    await openForm(
      tester,
      _none,
      const MarkupFormRequest(mode: MarkupMode.overall),
    );
    await tester.tap(find.byKey(MarkupFormSheet.presetKey(15)));
    await tester.pump();

    await tester.tap(find.byKey(CoreNumberKeypad.confirmButtonKey));
    await tester.tap(find.byKey(MarkupFormSheet.closeKey));

    expect(applied!.lastOverall, const PercentMarkupRate(15));
    expect(closed, isTrue);
  });

  testWidgets('the dollar button shows the note for the switch as it is', (
    tester,
  ) async {
    await openForm(
      tester,
      _none,
      const MarkupFormRequest(mode: MarkupMode.overall),
    );

    await tester.tap(find.text(r'$'));
    await tester.pump();

    expect(find.text(l10n.markupFormSplitNote), findsOneWidget);
    expect(find.byKey(MarkupFormSheet.presetKey(15)), findsNothing);
  });

  testWidgets('with the switch on the note names what the client sees', (
    tester,
  ) async {
    await openForm(
      tester,
      _none,
      const MarkupFormRequest(mode: MarkupMode.overall),
      showMarkup: true,
    );
    await tester.tap(find.text(r'$'));
    await tester.pump();
    await press(tester, '500');

    expect(find.text(l10n.markupFormOwnLineNote('\$500.00')), findsOneWidget);
  });

  testWidgets(
    'Per category shows a row for each category with cost and markup',
    (tester) async {
      await openForm(
        tester,
        _perCategory,
        const MarkupFormRequest(mode: MarkupMode.perCategory),
      );

      expect(
        find.byKey(MarkupFormSheet.rowFieldKey(MarkupCategory.material)),
        findsOneWidget,
      );
      expect(
        find.byKey(MarkupFormSheet.rowFieldKey(MarkupCategory.labor)),
        findsOneWidget,
      );
      expect(
        find.byKey(MarkupFormSheet.rowFieldKey(MarkupCategory.equipment)),
        findsOneWidget,
      );
      expect(find.text(l10n.markupFormRowCost('\$1,557.00')), findsOneWidget);
      expect(find.text(l10n.markupFormRowMarkup('\$199.98')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(MarkupFormSheet.totalKey)).data,
        '\$4,212.42',
      );
    },
  );

  testWidgets('a row at 0% hides its markup line', (tester) async {
    await openForm(
      tester,
      _none,
      const MarkupFormRequest(mode: MarkupMode.perCategory),
    );

    expect(find.textContaining('Markup \$'), findsNothing);
    expect(find.text(l10n.markupFormRowCost('\$1,557.00')), findsOneWidget);
  });

  testWidgets('a tap on the Per category button opens its rows', (
    tester,
  ) async {
    await openForm(
      tester,
      _none,
      const MarkupFormRequest(mode: MarkupMode.overall),
    );

    await tester.tap(find.text(l10n.markupTabPerCategory));
    await tester.pump();

    expect(
      find.byKey(MarkupFormSheet.rowFieldKey(MarkupCategory.labor)),
      findsOneWidget,
    );
    expect(find.byKey(MarkupFormSheet.overallFieldKey), findsNothing);
  });

  testWidgets('a tap on a row focuses it and the pad types into it', (
    tester,
  ) async {
    await openForm(
      tester,
      _none,
      const MarkupFormRequest(mode: MarkupMode.perCategory),
    );

    await tester.tap(
      find.descendant(
        of: find.byKey(MarkupFormSheet.rowFieldKey(MarkupCategory.material)),
        matching: find.text(l10n.markupCategoryMaterials),
      ),
    );
    await tester.pump();
    await press(tester, '20');

    expect(
      tester.widget<Text>(find.byKey(MarkupFormSheet.totalKey)).data,
      '\$3,945.94',
    );
  });

  group('the look of the form', () {
    final colors = createTestTheme().extension<AppColorsExtension>()!;

    testWidgets('shows the value in the normal text colour, % after it', (
      tester,
    ) async {
      await openForm(
        tester,
        const AppliedMarkup(
          mode: MarkupMode.overall,
          lastOverall: PercentMarkupRate(20),
        ),
        const MarkupFormRequest(mode: MarkupMode.overall),
      );

      final value = tester.widget<Text>(
        find.descendant(
          of: find.byKey(MarkupFormSheet.overallFieldKey),
          matching: find.text('20%'),
        ),
      );
      expect(value.style!.color, colors.textDark);
      final (number, sign) = _partsOf(value, '%');
      expect(number.style, isNull);
      expect(sign.style!.color, colors.textBody);
    });

    testWidgets('greys the whole value of an empty field', (tester) async {
      await openForm(
        tester,
        _none,
        const MarkupFormRequest(mode: MarkupMode.overall),
      );
      bloc.add(const MarkupFormCleared());
      await tester.pump();
      await tester.pump();

      final value = tester.widget<Text>(
        find.descendant(
          of: find.byKey(MarkupFormSheet.overallFieldKey),
          matching: find.text('0%'),
        ),
      );
      expect(value.style!.color, colors.textDisable);
      expect(_partsOf(value, '%').$2.style, isNull);
    });

    testWidgets('uses the total sizes of the estimate screen', (tester) async {
      await openForm(
        tester,
        _none,
        const MarkupFormRequest(mode: MarkupMode.overall),
      );

      final total = tester.widget<Text>(find.byKey(MarkupFormSheet.totalKey));
      final cost = tester.widget<Text>(
        find.text(l10n.markupFormCostAndNoMarkup(r'$3,658.62')),
      );
      expect(total.style!.fontSize, 24);
      expect(total.style!.fontWeight, FontWeight.w600);
      expect(total.style!.color, colors.textLink);
      expect(cost.style!.fontSize, 12);
      expect(cost.style!.color, colors.textBody);
    });

    testWidgets('reads the cost and the markup with the total', (tester) async {
      final semantics = tester.ensureSemantics();
      await openForm(
        tester,
        const AppliedMarkup(
          mode: MarkupMode.overall,
          lastOverall: PercentMarkupRate(10),
        ),
        const MarkupFormRequest(mode: MarkupMode.overall),
      );

      final costLine = l10n.markupFormCostAndMarkup(r'$3,658.62', r'$365.85');
      expect(
        find.bySemanticsLabel(
          '${l10n.markupFormTotal(r'$4,024.47')}\n$costLine',
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('has the storyboard spaces around the total, the presets and '
        'the buttons', (tester) async {
      await openForm(
        tester,
        _none,
        const MarkupFormRequest(mode: MarkupMode.overall),
      );

      final sheet = tester.getRect(find.byType(MarkupFormSheet));
      final total = tester.getRect(find.text(l10n.estimateTotalLabel));
      final field = tester.getRect(_boxOf(MarkupFormSheet.overallFieldKey));
      final preset = tester.getRect(find.byKey(MarkupFormSheet.presetKey(0)));
      final close = tester.getRect(find.byKey(MarkupFormSheet.closeKey));
      final pad = tester.getRect(find.byType(CoreNumberKeypad));
      expect(total.left - sheet.left, CoreSpacing.space4 * 2);
      expect(preset.top - field.bottom, CoreSpacing.space5);
      expect(close.right, sheet.right);
      expect(sheet.bottom - pad.bottom, CoreSpacing.space7);
    });

    testWidgets('puts 8 dp between the category rows', (tester) async {
      await openForm(
        tester,
        _perCategory,
        const MarkupFormRequest(mode: MarkupMode.perCategory),
      );

      Rect boxOf(MarkupCategory category) =>
          tester.getRect(_boxOf(MarkupFormSheet.rowFieldKey(category)));
      expect(
        boxOf(MarkupCategory.labor).top - boxOf(MarkupCategory.material).bottom,
        CoreSpacing.space2,
      );
    });

    testWidgets('shows a dollar value with the sign before the number', (
      tester,
    ) async {
      await openForm(
        tester,
        const AppliedMarkup(
          mode: MarkupMode.overall,
          lastOverall: AmountMarkupRate(50000),
        ),
        const MarkupFormRequest(
          mode: MarkupMode.overall,
          fieldKind: MarkupFieldKind.amount,
        ),
      );

      expect(
        find.descendant(
          of: find.byKey(MarkupFormSheet.overallFieldKey),
          matching: find.text('\$500.00'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('puts the rate field above the presets', (tester) async {
      await openForm(
        tester,
        _none,
        const MarkupFormRequest(mode: MarkupMode.overall),
      );

      expect(
        tester.getTopLeft(find.byKey(MarkupFormSheet.overallFieldKey)).dy,
        lessThan(
          tester.getTopLeft(find.byKey(MarkupFormSheet.presetKey(0))).dy,
        ),
      );
    });

    testWidgets('puts the title and the X on one line', (tester) async {
      await openForm(
        tester,
        _none,
        const MarkupFormRequest(mode: MarkupMode.overall),
      );

      expect(
        tester.getCenter(find.text(l10n.markupSheetTitle)).dy,
        closeTo(tester.getCenter(find.byKey(MarkupFormSheet.closeKey)).dy, 1),
      );
    });

    testWidgets('fills the box of the focused row only', (tester) async {
      await openForm(
        tester,
        _perCategory,
        const MarkupFormRequest(mode: MarkupMode.perCategory),
      );
      await tester.tap(find.text(l10n.markupCategoryLabor));
      await tester.pump();

      Color? fillOf(MarkupCategory category) {
        final box = tester.widget<DecoratedBox>(
          find
              .ancestor(
                of: find.byKey(MarkupFormSheet.rowFieldKey(category)),
                matching: find.byType(DecoratedBox),
              )
              .first,
        );
        return (box.decoration as BoxDecoration).color;
      }

      expect(fillOf(MarkupCategory.labor), colors.backgroundBlueLight);
      expect(fillOf(MarkupCategory.material), isNull);
    });

    testWidgets('puts a hint under the row that has the focus', (tester) async {
      await openForm(
        tester,
        _perCategory,
        const MarkupFormRequest(mode: MarkupMode.perCategory),
      );
      await tester.tap(
        find.descendant(
          of: find.byKey(MarkupFormSheet.rowFieldKey(MarkupCategory.material)),
          matching: find.text(l10n.markupCategoryMaterials),
        ),
      );
      await tester.pump();
      await press(tester, '9999');

      final hintTop = tester.getTopLeft(find.byKey(MarkupFormSheet.hintKey)).dy;
      expect(
        hintTop,
        greaterThan(
          tester
              .getBottomLeft(
                find.byKey(
                  MarkupFormSheet.rowFieldKey(MarkupCategory.material),
                ),
              )
              .dy,
        ),
      );
      expect(
        hintTop,
        lessThan(
          tester
              .getTopLeft(
                find.byKey(MarkupFormSheet.rowFieldKey(MarkupCategory.labor)),
              )
              .dy,
        ),
      );
    });

    testWidgets('puts the amount hint above the split note', (tester) async {
      await openForm(
        tester,
        const AppliedMarkup(
          mode: MarkupMode.overall,
          lastOverall: AmountMarkupRate(50000),
        ),
        const MarkupFormRequest(
          mode: MarkupMode.overall,
          fieldKind: MarkupFieldKind.amount,
        ),
      );
      await press(tester, '9999999');

      expect(
        tester.getTopLeft(find.byKey(MarkupFormSheet.hintKey)).dy,
        lessThan(tester.getTopLeft(find.byKey(MarkupFormSheet.noteKey)).dy),
      );
    });

    for (final mode in MarkupMode.values) {
      testWidgets('fits a 360 dp phone on the ${mode.name} tab', (
        tester,
      ) async {
        await openForm(tester, _perCategory, MarkupFormRequest(mode: mode));
        await tester.binding.setSurfaceSize(const Size(360, 800));
        await tester.pump();

        expect(tester.takeException(), isNull);
      });
    }

    for (final mode in MarkupMode.values) {
      testWidgets('fits a 360 dp phone with the largest amounts at 130% text '
          'on the ${mode.name} tab', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await openForm(tester, _largest, MarkupFormRequest(mode: mode));
        await tester.binding.setSurfaceSize(const Size(360, 917));
        await tester.pump();

        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('shows the \$ button inside every row at 360 dp', (
      tester,
    ) async {
      await openForm(
        tester,
        _perCategory,
        const MarkupFormRequest(mode: MarkupMode.perCategory),
      );
      await tester.binding.setSurfaceSize(const Size(360, 800));
      await tester.pump();

      for (final category in MarkupCategory.values) {
        final row = find.byKey(MarkupFormSheet.rowFieldKey(category));
        final button = tester.getRect(
          find.descendant(of: row, matching: find.text(r'$')),
        );
        final bounds = tester.getRect(row);
        expect(button.left, greaterThanOrEqualTo(bounds.left));
        expect(button.right, lessThanOrEqualTo(bounds.right));
      }
    });
  });
}

(TextSpan, TextSpan) _partsOf(Text value, String sign) {
  final parts = (value.textSpan! as TextSpan).children!.cast<TextSpan>();
  return (
    parts.singleWhere((part) => part.text != sign),
    parts.singleWhere((part) => part.text == sign),
  );
}

Finder _boxOf(Key fieldKey) => find.ancestor(
  of: find.byKey(fieldKey),
  matching: find.byWidgetPredicate(
    (widget) =>
        widget is DecoratedBox &&
        (widget.decoration as BoxDecoration).border != null,
  ),
);

const _digitNames = [
  'zero',
  'one',
  'two',
  'three',
  'four',
  'five',
  'six',
  'seven',
  'eight',
  'nine',
];
