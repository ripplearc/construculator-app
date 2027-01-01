import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/features/preview/domain/validators/markup_field_validator.dart';
import 'package:construculator/features/preview/presentation/bloc/markup_form_bloc/markup_form_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/markup_sheet_bloc/markup_sheet_bloc.dart';
import 'package:construculator/features/preview/presentation/widgets/markup_field_layout.dart';
import 'package:construculator/features/preview/presentation/widgets/markup_form_sheet.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

const _perCategory = AppliedMarkup(
  mode: MarkupMode.perCategory,
  lastOverall: PercentMarkupRate(15),
  perCategory: {
    MarkupCategory.material: PercentMarkupRate(20),
    MarkupCategory.labor: AmountMarkupRate(99999999),
    MarkupCategory.equipment: PercentMarkupRate(10),
  },
);

const _overall = AppliedMarkup(
  mode: MarkupMode.overall,
  lastOverall: AmountMarkupRate(99999999),
  perCategory: {},
);

const _largestAmount = r'$999999.99';

class _TestModule extends Module {
  @override
  void binds(Injector i) {
    i.add<MarkupFormBloc>(MarkupFormBloc.new);
  }
}

void main() {
  final l10n = AppLocalizationsEn();
  final names = {
    MarkupFormSheet.overallFieldKey: l10n.markupFormAmountLabel,
    MarkupFormSheet.rowFieldKey(MarkupCategory.material):
        l10n.costSectionMaterials,
    MarkupFormSheet.rowFieldKey(MarkupCategory.labor): l10n.costSectionLabor,
    MarkupFormSheet.rowFieldKey(MarkupCategory.equipment):
        l10n.costSectionEquipment,
  };
  final rowKeys = MarkupCategory.values.map(MarkupFormSheet.rowFieldKey);
  final laborKey = MarkupFormSheet.rowFieldKey(MarkupCategory.labor);
  late MarkupFormBloc bloc;

  setUpAll(loadAppFontsAll);

  setUp(() => Modular.init(_TestModule()));

  tearDown(() async {
    await bloc.close();
    Modular.destroy();
  });

  Future<void> openAt(
    WidgetTester tester, {
    required double width,
    double height = 917,
    required double textScale,
    required MarkupMode mode,
    AppliedMarkup? markup,
    MarkupCategory? focus,
    ThemeData? theme,
  }) async {
    bloc = Modular.get<MarkupFormBloc>();
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    bloc.add(
      MarkupFormStarted(
        markup:
            markup ?? (mode == MarkupMode.overall ? _overall : _perCategory),
        request: MarkupFormRequest(
          mode: mode,
          fieldKind: MarkupFieldKind.amount,
          focusCategory: focus,
        ),
        lines: _lines,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? createTestTheme(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BlocProvider.value(
          value: bloc,
          child: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: MarkupFormSheet(
                showMarkup: false,
                onApply: (_) {},
                onClose: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Finder inField(Key field, Finder finder) =>
      find.descendant(of: find.byKey(field), matching: finder);

  Rect textRect(WidgetTester tester, Key field, String text) =>
      tester.getRect(inField(field, find.text(text)));

  Rect buttonsRect(WidgetTester tester, Key field) =>
      tester.getRect(inField(field, find.byType(CoreSelectButton)));

  Rect valueRect(WidgetTester tester, Key field) {
    final value = inField(
      field,
      find.byWidgetPredicate(
        (widget) => widget is Text && widget.softWrap == false,
      ),
    );
    return tester.getRect(value);
  }

  MarkupFieldLayout layoutOf(WidgetTester tester, Key field) {
    final buttons = buttonsRect(tester, field);
    if (valueRect(tester, field).top < buttons.bottom) {
      return MarkupFieldLayout.sideBySide;
    }
    return textRect(tester, field, names[field]!).bottom <= buttons.top
        ? MarkupFieldLayout.buttonsUnderName
        : MarkupFieldLayout.stacked;
  }

  void expectNothingCut(WidgetTester tester, Key field) {
    final bounds = tester.getRect(find.byKey(field)).inflate(0.5);
    expect(bounds.expandToInclude(buttonsRect(tester, field)), bounds);
    expect(bounds.expandToInclude(valueRect(tester, field)), bounds);
    for (final element in inField(field, find.byType(RichText)).evaluate()) {
      final paragraph = element.renderObject! as RenderParagraph;
      expect(
        paragraph.size.width,
        greaterThanOrEqualTo(paragraph.getMinIntrinsicWidth(double.infinity)),
        reason: '"${paragraph.text.toPlainText()}" is broken inside a word',
      );
    }
  }

  const sideBySide = MarkupFieldLayout.sideBySide;
  const stacked = MarkupFieldLayout.stacked;
  const buttonsUnderName = MarkupFieldLayout.buttonsUnderName;

  group('with \$999999.99 in Labor, the rows', () {
    for (final (width, textScale, layout) in [
      (412.0, 1.0, sideBySide),
      (360.0, 1.0, sideBySide),
      (360.0, 1.3, stacked),
      (360.0, 2.0, stacked),
      (320.0, 1.0, stacked),
      (320.0, 1.3, stacked),
      (320.0, 2.0, stacked),
      (240.0, 2.0, buttonsUnderName),
    ]) {
      testWidgets('are all ${layout.name} at $width dp and ${textScale}x text, '
          'with nothing cut', (tester) async {
        await openAt(
          tester,
          width: width,
          textScale: textScale,
          mode: MarkupMode.perCategory,
        );

        expect(tester.takeException(), isNull);
        for (final key in rowKeys) {
          expect(layoutOf(tester, key), layout);
          expectNothingCut(tester, key);
        }
      });
    }
  });

  group('with \$999999.99, the Overall field', () {
    for (final (width, textScale, layout) in [
      (412.0, 1.0, sideBySide),
      (360.0, 1.0, sideBySide),
      (360.0, 1.3, stacked),
      (360.0, 2.0, stacked),
      (320.0, 1.0, stacked),
      (320.0, 1.3, stacked),
      (320.0, 2.0, stacked),
    ]) {
      testWidgets('is ${layout.name} at $width dp and ${textScale}x text, with '
          'nothing cut', (tester) async {
        await openAt(
          tester,
          width: width,
          textScale: textScale,
          mode: MarkupMode.overall,
        );

        expect(tester.takeException(), isNull);
        expect(layoutOf(tester, MarkupFormSheet.overallFieldKey), layout);
        expectNothingCut(tester, MarkupFormSheet.overallFieldKey);
      });
    }
  });

  testWidgets('a stacked row has the buttons 12 dp or more after the name, and '
      'the value 8 dp under the lines at the right side', (tester) async {
    await openAt(
      tester,
      width: 360,
      textScale: 1.3,
      mode: MarkupMode.perCategory,
    );

    final bounds = tester.getRect(find.byKey(laborKey));
    final name = textRect(tester, laborKey, l10n.costSectionLabor);
    final buttons = buttonsRect(tester, laborKey);
    final markupLine = tester.getRect(
      inField(laborKey, find.textContaining(l10n.markupFormRowMarkup(''))),
    );
    final value = textRect(tester, laborKey, _largestAmount);
    expect(name.left, bounds.left);
    expect(buttons.right, bounds.right);
    expect(buttons.left - name.right, greaterThanOrEqualTo(CoreSpacing.space3));
    expect(markupLine.top, greaterThanOrEqualTo(buttons.bottom));
    expect(value.top - markupLine.bottom, CoreSpacing.space2);
    expect(value.right, bounds.right);
  });

  testWidgets('buttons under the name have 8 dp above and below them, and a '
      'value wider than the line is scaled down to it', (tester) async {
    await openAt(
      tester,
      width: 240,
      textScale: 2,
      mode: MarkupMode.perCategory,
    );

    final bounds = tester.getRect(find.byKey(laborKey));
    final name = textRect(tester, laborKey, l10n.costSectionLabor);
    final buttons = buttonsRect(tester, laborKey);
    final costLine = textRect(
      tester,
      laborKey,
      l10n.markupFormRowCost(r'$1,557.00'),
    );
    expect(buttons.top - name.bottom, CoreSpacing.space2);
    expect(costLine.top - buttons.bottom, CoreSpacing.space2);
    expect(buttons.right, bounds.right);
    expect(
      textRect(tester, laborKey, _largestAmount).width,
      closeTo(bounds.width, 0.01),
    );
  });

  testWidgets('the total stays on one line at 320 dp and 200% text', (
    tester,
  ) async {
    await openAt(
      tester,
      width: 320,
      textScale: 2,
      mode: MarkupMode.perCategory,
    );

    final total = tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.byKey(MarkupFormSheet.totalKey),
        matching: find.byType(RichText),
      ),
    );
    expect(
      total.size.width,
      greaterThanOrEqualTo(total.getMaxIntrinsicWidth(double.infinity)),
    );
  });

  for (final (textScale, from, to, wide, narrow) in [
    (1.0, 330, 370, sideBySide, stacked),
    (2.0, 290, 320, stacked, buttonsUnderName),
  ]) {
    testWidgets('nothing is cut at any width around the change from '
        '${wide.name} to ${narrow.name}', (tester) async {
      await openAt(
        tester,
        width: to.toDouble(),
        textScale: textScale,
        mode: MarkupMode.perCategory,
      );
      expect(layoutOf(tester, laborKey), wide);

      for (var width = to; width >= from; width--) {
        tester.view.physicalSize = Size(width.toDouble(), 917);
        await tester.pump();

        expect(tester.takeException(), isNull, reason: 'at $width dp');
        for (final key in rowKeys) {
          expectNothingCut(tester, key);
        }
      }
      expect(layoutOf(tester, laborKey), narrow);
    });
  }

  testWidgets('a value that fits its line keeps its full size', (tester) async {
    await openAt(
      tester,
      width: 320,
      textScale: 2,
      mode: MarkupMode.perCategory,
    );

    final value = inField(laborKey, find.text(_largestAmount));
    expect(tester.getRect(value).size, tester.getSize(value));
  });

  testWidgets('the dark theme picks the same layout as the light one', (
    tester,
  ) async {
    await openAt(
      tester,
      width: 412,
      textScale: 1,
      mode: MarkupMode.perCategory,
      theme: createTestThemeDark(),
    );

    for (final key in rowKeys) {
      expect(layoutOf(tester, key), sideBySide);
      expectNothingCut(tester, key);
    }
  });

  testWidgets('a phone set to bold text measures and draws bold text', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(boldText: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await openAt(
      tester,
      width: 360,
      textScale: 1,
      mode: MarkupMode.perCategory,
    );

    expect(tester.takeException(), isNull);
    for (final key in rowKeys) {
      expectNothingCut(tester, key);
    }
  });

  testWidgets('the layout stays while the user types', (tester) async {
    await openAt(
      tester,
      width: 360,
      textScale: 1.3,
      mode: MarkupMode.perCategory,
      markup: AppliedMarkup.none,
      focus: MarkupCategory.labor,
    );
    expect(layoutOf(tester, laborKey), stacked);

    bloc.add(
      const MarkupFormKindSelected(
        MarkupFieldKind.amount,
        MarkupCategory.labor,
      ),
    );
    for (final key in '999999.99'.split('')) {
      bloc.add(MarkupFormKeyPressed(key));
      await tester.pump();
      expect(layoutOf(tester, laborKey), stacked);
    }
    expect(inField(laborKey, find.text(_largestAmount)), findsOneWidget);
  });

  testWidgets('a tap anywhere in a stacked row focuses it', (tester) async {
    await openAt(
      tester,
      width: 360,
      textScale: 1.3,
      mode: MarkupMode.perCategory,
      focus: MarkupCategory.material,
    );

    final value = inField(laborKey, find.text(_largestAmount));
    await tester.ensureVisible(value);
    await tester.tap(value);
    await tester.pump();

    expect(bloc.state.focus, MarkupCategory.labor);
  });

  for (final (name, textScale) in [('one row', 1.0), ('a stacked row', 1.3)]) {
    testWidgets('a screen reader reads the field with its value, the buttons, '
        'then the hint in $name', (tester) async {
      final semantics = tester.ensureSemantics();
      await openAt(
        tester,
        width: 360,
        textScale: textScale,
        mode: MarkupMode.perCategory,
        focus: MarkupCategory.labor,
      );
      for (final key in '999999.999'.split('')) {
        bloc.add(MarkupFormKeyPressed(key));
        await tester.pump();
      }
      await tester.pump();

      final spoken = tester.semantics
          .simulatedAccessibilityTraversal()
          .map((node) => '${node.label}|${node.value}')
          .toList();
      final field = spoken.indexWhere((s) => s.endsWith('|$_largestAmount'));
      expect(spoken[field], contains(l10n.costSectionLabor));
      expect(spoken[field], startsWith(l10n.markupFormAmountLabel));
      expect(spoken[field + 1], '${l10n.markupKindLabel}|');
      expect(spoken[field + 2], '%|');
      expect(spoken[field + 3], r'$|');
      expect(spoken[field + 4], '${l10n.markupHintAmountDecimals}|');
      semantics.dispose();
    });
  }

  group('fitting', () {
    const longWord = 'Subcontractorsandsuppliersandinstallers';

    Future<MarkupFieldLayout> fitting(
      WidgetTester tester,
      List<List<String>> fields,
    ) async {
      await openAt(tester, width: 360, textScale: 1, mode: MarkupMode.overall);
      final context = tester.element(find.byType(MarkupFormSheet));
      final style = context.textTheme.bodyMediumRegular;
      return MarkupFieldLayout.fitting(
        context,
        width: 328,
        fields: [
          for (final lines in fields)
            [for (final line in lines) MarkupFieldLine(line, style)],
        ],
      );
    }

    testWidgets('puts the buttons under the name when the name of any field '
        'does not fit beside them', (tester) async {
      final layout = await fitting(tester, [
        [longWord, 'Cost'],
        ['Labor', 'Cost'],
      ]);

      expect(layout, buttonsUnderName);
    });

    testWidgets('stacks when a line under the name of any field does not fit '
        'beside the value', (tester) async {
      final layout = await fitting(tester, [
        ['Materials', longWord],
        ['Labor', 'Cost'],
      ]);

      expect(layout, stacked);
    });

    testWidgets('keeps one row when every word fits', (tester) async {
      final layout = await fitting(tester, [
        ['Materials', 'Cost'],
        ['Labor', 'Cost'],
      ]);

      expect(layout, sideBySide);
    });
  });

  group('the focused field', () {
    final equipmentKey = MarkupFormSheet.rowFieldKey(MarkupCategory.equipment);

    Rect padRect(WidgetTester tester) =>
        tester.getRect(find.byType(CoreNumberKeypad));

    void expectInView(WidgetTester tester, Finder finder) {
      final drawn = tester.getRect(finder);
      final fields = tester.getRect(find.byKey(MarkupFormSheet.fieldsKey));
      expect(drawn.top, greaterThanOrEqualTo(fields.top));
      expect(drawn.bottom, lessThanOrEqualTo(padRect(tester).top));
    }

    Future<void> openPhone(
      WidgetTester tester,
      MarkupCategory focus, {
      double height = 780,
    }) => openAt(
      tester,
      width: 360,
      height: height,
      textScale: 1,
      mode: MarkupMode.perCategory,
      focus: focus,
    );

    testWidgets('is above the pad when the form opens on it at 360 x 780', (
      tester,
    ) async {
      await openPhone(tester, MarkupCategory.equipment);

      expectInView(tester, find.byKey(equipmentKey));
    });

    testWidgets('comes into view when the focus moves to it', (tester) async {
      await openPhone(tester, MarkupCategory.material);
      expect(
        tester.getRect(find.byKey(equipmentKey)).bottom,
        greaterThan(padRect(tester).top),
      );

      bloc.add(const MarkupFormFieldFocused(MarkupCategory.equipment));
      await tester.pump();
      await tester.pump();

      expectInView(tester, find.byKey(equipmentKey));
    });

    testWidgets('keeps its hint in view on Per category', (tester) async {
      await openPhone(tester, MarkupCategory.equipment);
      for (final key in '9999'.split('')) {
        bloc.add(MarkupFormKeyPressed(key));
        await tester.pump();
      }
      await tester.pump();

      expectInView(tester, find.byKey(MarkupFormSheet.hintKey));
      expectInView(tester, find.byKey(equipmentKey));
    });

    testWidgets('keeps its hint in view on Overall', (tester) async {
      await openAt(
        tester,
        width: 360,
        height: 640,
        textScale: 1,
        mode: MarkupMode.overall,
      );
      for (final key in '9999999'.split('')) {
        bloc.add(MarkupFormKeyPressed(key));
        await tester.pump();
      }
      await tester.pump();

      expectInView(tester, find.byKey(MarkupFormSheet.hintKey));
      expectInView(tester, find.byKey(MarkupFormSheet.overallFieldKey));
    });

    testWidgets('comes back into view when the user types after scrolling '
        'away', (tester) async {
      await openPhone(tester, MarkupCategory.equipment);
      await tester.drag(
        find.byKey(MarkupFormSheet.fieldsKey),
        const Offset(0, 300),
      );
      await tester.pump();
      expect(
        tester.getRect(find.byKey(equipmentKey)).bottom,
        greaterThan(padRect(tester).top),
      );

      bloc.add(const MarkupFormKeyPressed('5'));
      await tester.pump();
      await tester.pump();

      expectInView(tester, find.byKey(equipmentKey));
    });

    testWidgets('does not move the fields when it is already in view', (
      tester,
    ) async {
      await openPhone(tester, MarkupCategory.material, height: 917);
      final before = tester.getRect(find.byKey(laborKey));

      bloc.add(const MarkupFormFieldFocused(MarkupCategory.labor));
      await tester.pump();
      await tester.pump();
      bloc.add(const MarkupFormFieldFocused(MarkupCategory.material));
      await tester.pump();
      await tester.pump();

      expect(tester.getRect(find.byKey(laborKey)).top, before.top);
    });

    for (final textScale in [1.0, 1.3, 2.0]) {
      for (final mode in MarkupMode.values) {
        testWidgets('has room on a 320 x 568 phone at ${textScale}x text on '
            'the ${mode.name} tab, with Apply in view', (tester) async {
          await openAt(
            tester,
            width: 320,
            height: 568,
            textScale: textScale,
            mode: mode,
            markup: AppliedMarkup.none,
            focus: mode == MarkupMode.perCategory
                ? MarkupCategory.equipment
                : null,
          );

          expect(tester.takeException(), isNull);
          final apply = tester.getRect(
            find.byKey(CoreNumberKeypad.confirmButtonKey),
          );
          expect(apply.bottom, lessThanOrEqualTo(568));
          expect(find.text(l10n.markupFormApply).hitTestable(), findsOneWidget);
          final field = mode == MarkupMode.perCategory
              ? equipmentKey
              : MarkupFormSheet.overallFieldKey;
          expectInView(tester, find.byKey(field));
        });
      }
    }

    testWidgets('lets the header scroll away on a short phone', (tester) async {
      await openPhone(tester, MarkupCategory.material, height: 568);
      final title = find.text(l10n.markupSheetTitle);
      final scrollable = find.byKey(MarkupFormSheet.fieldsKey);

      expect(find.descendant(of: scrollable, matching: title), findsOneWidget);
      await tester.drag(scrollable, const Offset(0, 600));
      await tester.pump();
      expect(title.hitTestable(), findsOneWidget);
    });

    testWidgets('leaves the header fixed where the field has room', (
      tester,
    ) async {
      await openPhone(tester, MarkupCategory.material);
      final title = find.text(l10n.markupSheetTitle);
      final before = tester.getRect(title);

      await tester.drag(
        find.byKey(MarkupFormSheet.fieldsKey),
        const Offset(0, -300),
      );
      await tester.pump();

      expect(tester.getRect(title), before);
    });

    Future<void> openWithNoFocus(WidgetTester tester, {double height = 780}) =>
        openAt(
          tester,
          width: 360,
          height: height,
          textScale: 1,
          mode: MarkupMode.perCategory,
        );

    testWidgets('leaves the header fixed at 360 x 780 with no focused field', (
      tester,
    ) async {
      await openWithNoFocus(tester);
      final title = find.text(l10n.markupSheetTitle);
      final materialKey = MarkupFormSheet.rowFieldKey(MarkupCategory.material);
      final titleBefore = tester.getRect(title);
      final rowBefore = tester.getRect(find.byKey(materialKey));

      await tester.drag(
        find.byKey(MarkupFormSheet.fieldsKey),
        const Offset(0, -300),
      );
      await tester.pump();

      expect(
        tester.getRect(find.byKey(materialKey)).top,
        lessThan(rowBefore.top),
      );
      expect(tester.getRect(title), titleBefore);
    });

    testWidgets('does not scroll the rows back when no field has focus', (
      tester,
    ) async {
      await openWithNoFocus(tester, height: 568);
      final materialKey = MarkupFormSheet.rowFieldKey(MarkupCategory.material);
      await tester.drag(
        find.byKey(MarkupFormSheet.fieldsKey),
        const Offset(0, -300),
      );
      await tester.pump();
      final scrolled = tester.getRect(find.byKey(materialKey)).top;

      tester.view.physicalSize = const Size(360, 569);
      await tester.pump();
      await tester.pump();

      expect(tester.getRect(find.byKey(materialKey)).top, closeTo(scrolled, 2));
    });

    testWidgets('fixes the header on Overall with no focused field', (
      tester,
    ) async {
      await openWithNoFocus(tester);
      bloc.add(const MarkupFormTabSelected(MarkupMode.overall));
      await tester.pump();

      tester.view.physicalSize = const Size(360, 781);
      await tester.pump();
      await tester.pump();

      expect(
        find.descendant(
          of: find.byKey(MarkupFormSheet.fieldsKey),
          matching: find.text(l10n.markupSheetTitle),
        ),
        findsNothing,
      );
    });

    testWidgets('never overflows on the way to a short phone at 200% text', (
      tester,
    ) async {
      await openAt(
        tester,
        width: 360,
        height: 1000,
        textScale: 2,
        mode: MarkupMode.overall,
      );

      tester.view.physicalSize = const Size(320, 568);
      for (var frame = 0; frame < 3; frame++) {
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'frame $frame');
      }
    });

    testWidgets('moves the header when the phone gets shorter, with no '
        'overflow', (tester) async {
      await openPhone(tester, MarkupCategory.equipment);
      final header = find.descendant(
        of: find.byKey(MarkupFormSheet.fieldsKey),
        matching: find.text(l10n.markupSheetTitle),
      );
      expect(header, findsNothing);

      tester.view.physicalSize = const Size(320, 568);
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(header, findsOneWidget);
      expectInView(tester, find.byKey(equipmentKey));

      tester.view.physicalSize = const Size(360, 780);
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(header, findsNothing);
      expectInView(tester, find.byKey(equipmentKey));
    });
  });

  for (final textScale in [1.0, 1.3, 2.0]) {
    testWidgets('measures the % and \$ buttons at the width they are drawn at '
        '${textScale}x text', (tester) async {
      await openAt(
        tester,
        width: 412,
        textScale: textScale,
        mode: MarkupMode.perCategory,
      );

      final measured = MarkupFieldLayout.kindButtonsWidth(
        tester.element(find.byType(MarkupFormSheet)),
      );
      expect(
        measured,
        inInclusiveRange(
          buttonsRect(tester, laborKey).width,
          buttonsRect(tester, laborKey).width + 2,
        ),
      );
    });
  }
}
