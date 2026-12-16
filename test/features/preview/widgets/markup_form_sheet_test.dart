import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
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

  testWidgets('a new estimate shows its cost with no markup and Apply grey', (
    tester,
  ) async {
    await openForm(
      tester,
      _none,
      const MarkupFormRequest(mode: MarkupMode.overall),
    );

    expect(find.text(l10n.markupFormTotal('\$3,658.62')), findsOneWidget);
    expect(
      find.text(l10n.markupFormCostAndNoMarkup('\$3,658.62')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(CoreNumberKeypad.confirmButtonKey));

    expect(applied, isNull);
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

    expect(find.text(l10n.markupFormTotal('\$4,317.17')), findsOneWidget);
    expect(
      find.text(l10n.markupFormCostAndMarkup('\$3,658.62', '\$658.55')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(CoreNumberKeypad.confirmButtonKey));

    expect(applied?.lastOverall, const PercentMarkupRate(18));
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

  testWidgets('a preset chip sets the rate', (tester) async {
    await openForm(
      tester,
      _none,
      const MarkupFormRequest(mode: MarkupMode.overall),
    );

    await tester.tap(find.byKey(MarkupFormSheet.presetKey(15)));
    await tester.pump();

    expect(find.text(l10n.markupFormTotal('\$4,209.58')), findsOneWidget);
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

    expect(applied?.lastOverall, const PercentMarkupRate(15));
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
      expect(find.text(l10n.markupFormTotal('\$4,212.42')), findsOneWidget);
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
        matching: find.byType(CoreTextField),
      ),
    );
    await tester.pump();
    await press(tester, '20');

    expect(find.text(l10n.markupFormTotal('\$3,945.94')), findsOneWidget);
  });
}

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
