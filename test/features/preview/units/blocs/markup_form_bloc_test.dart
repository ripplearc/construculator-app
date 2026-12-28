import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/features/preview/domain/validators/markup_field_validator.dart';
import 'package:construculator/features/preview/presentation/bloc/markup_form_bloc/markup_form_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/markup_sheet_bloc/markup_sheet_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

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

const _none = AppliedMarkup(
  mode: MarkupMode.overall,
  lastOverall: PercentMarkupRate.zero,
);
const _fifteen = AppliedMarkup(
  mode: MarkupMode.overall,
  lastOverall: PercentMarkupRate(15),
);
const _dollars = AppliedMarkup(
  mode: MarkupMode.overall,
  lastOverall: AmountMarkupRate(50000),
);
const _perCategory = AppliedMarkup(
  mode: MarkupMode.perCategory,
  lastOverall: PercentMarkupRate(15),
  perCategory: {
    MarkupCategory.material: PercentMarkupRate(20),
    MarkupCategory.labor: AmountMarkupRate(20000),
    MarkupCategory.equipment: PercentMarkupRate(10),
  },
);

const _overallRequest = MarkupFormRequest(mode: MarkupMode.overall);
const _perCategoryRequest = MarkupFormRequest(mode: MarkupMode.perCategory);

class _TestModule extends Module {
  @override
  void binds(Injector i) {
    i.add<MarkupFormBloc>(MarkupFormBloc.new);
  }
}

MarkupFormStarted open(
  AppliedMarkup markup,
  MarkupFormRequest request, {
  List<MarkupLine> lines = _lines,
}) => MarkupFormStarted(markup: markup, request: request, lines: lines);

List<MarkupFormEvent> keys(String text) => [
  for (final key in text.split('')) MarkupFormKeyPressed(key),
];

void formTest(
  String description, {
  required List<MarkupFormEvent> events,
  required void Function(MarkupFormState state) verify,
}) {
  blocTest<MarkupFormBloc, MarkupFormState>(
    description,
    setUp: () => Modular.init(_TestModule()),
    tearDown: Modular.destroy,
    build: () => Modular.get<MarkupFormBloc>(),
    act: (bloc) => events.forEach(bloc.add),
    verify: (bloc) => verify(bloc.state),
  );
}

void main() {
  group('opening on Overall', () {
    formTest(
      'with no markup the rate field shows 0, focused and Apply is on',
      events: [open(_none, _overallRequest)],
      verify: (state) {
        expect(state.mode, MarkupMode.overall);
        expect(state.overall.text, '0');
        expect(state.isFocusOnOverall, isTrue);
        expect(state.canApply, isTrue);
        expect(state.charge.markupCents, 0);
      },
    );

    formTest(
      'a saved rate fills the field and the next key replaces it',
      events: [open(_fifteen, _overallRequest), ...keys('8')],
      verify: (state) {
        expect(state.overall.text, '8');
        expect(state.charge.markupCents, 29268);
      },
    );

    formTest(
      'a saved amount opened on dollars shows two decimals',
      events: [
        open(
          _dollars,
          const MarkupFormRequest(
            mode: MarkupMode.overall,
            fieldKind: MarkupFieldKind.amount,
          ),
        ),
      ],
      verify: (state) {
        expect(state.overall.kind, MarkupFieldKind.amount);
        expect(state.overall.text, '500.00');
        expect(state.canApply, isTrue);
      },
    );

    formTest(
      'Other % after a dollar markup opens with an empty field',
      events: [open(_dollars, _overallRequest)],
      verify: (state) {
        expect(state.overall.kind, MarkupFieldKind.percent);
        expect(state.overall.text, '');
        expect(state.canApply, isFalse);
      },
    );
  });

  group('typing a rate', () {
    formTest(
      'the total follows each key: 18 gives 4,317.17',
      events: [open(_none, _overallRequest), ...keys('18')],
      verify: (state) {
        expect(state.overall.text, '18');
        expect(state.charge.costCents, 365862);
        expect(state.charge.markupCents, 65855);
        expect(state.charge.chargeCents, 431717);
        expect(state.canApply, isTrue);
      },
    );

    formTest(
      'the saved rate is selected on open, so the first key replaces it',
      events: [open(_fifteen, _overallRequest), ...keys('2')],
      verify: (state) => expect(state.overall.text, '2'),
    );

    formTest(
      'a preset sets the rate, takes the focus out of the field and applies as that rate',
      events: [open(_none, _overallRequest), const MarkupFormPresetTapped(15)],
      verify: (state) {
        expect(state.overall.text, '15');
        expect(state.isFocusOnOverall, isFalse);
        expect(state.focus, isNull);
        expect(state.replacesOnNextKey, isTrue);
        expect(state.charge.chargeCents, 420958);
        expect(state.applied, _fifteen);
      },
    );

    formTest(
      'a key past 999 is refused with a hint and the text stays',
      events: [open(_none, _overallRequest), ...keys('9990')],
      verify: (state) {
        expect(state.overall.text, '999');
        expect(state.hint, MarkupFieldHint.rateTooLarge);
      },
    );

    formTest(
      'delete removes the hint and the last key',
      events: [
        open(_none, _overallRequest),
        ...keys('9990'),
        const MarkupFormBackspacePressed(),
      ],
      verify: (state) {
        expect(state.overall.text, '99');
        expect(state.hint, isNull);
      },
    );

    formTest(
      'delete on a selected value clears it',
      events: [
        open(_fifteen, _overallRequest),
        const MarkupFormBackspacePressed(),
      ],
      verify: (state) {
        expect(state.overall.text, '');
        expect(state.canApply, isFalse);
      },
    );

    formTest(
      'a chip tap drops the hint',
      events: [
        open(_none, _overallRequest),
        ...keys('9990'),
        const MarkupFormPresetTapped(10),
      ],
      verify: (state) => expect(state.hint, isNull),
    );

    formTest(
      'a key after a preset and a tap on the field replaces the preset',
      events: [
        open(_none, _overallRequest),
        const MarkupFormPresetTapped(10),
        const MarkupFormFieldFocused(null),
        ...keys('5'),
      ],
      verify: (state) => expect(state.overall.text, '5'),
    );
  });

  group('saved decimals', () {
    formTest(
      'a saved 12.55% opens as one decimal, never as 125.5',
      events: [
        open(
          const AppliedMarkup(
            mode: MarkupMode.overall,
            lastOverall: PercentMarkupRate(12.55),
          ),
          _overallRequest,
        ),
      ],
      verify: (state) {
        expect(state.overall.text, anyOf('12.5', '12.6'));
        expect((state.overall.rate as PercentMarkupRate).percent, lessThan(13));
      },
    );
  });

  group('dollars', () {
    formTest(
      'a typed amount adds exactly that and keeps through percent then dollars',
      events: [
        open(_none, _overallRequest),
        const MarkupFormKindSelected(MarkupFieldKind.amount),
        ...keys('500'),
        const MarkupFormKindSelected(MarkupFieldKind.percent),
        const MarkupFormKindSelected(MarkupFieldKind.amount),
      ],
      verify: (state) {
        expect(state.overall.kind, MarkupFieldKind.amount);
        expect(state.overall.text, '500');
        expect(state.charge.markupCents, 50000);
        expect(state.charge.chargeCents, 415862);
      },
    );

    formTest(
      'back to % shows the percent that was held',
      events: [
        open(_fifteen, _overallRequest),
        const MarkupFormKindSelected(MarkupFieldKind.amount),
        const MarkupFormKindSelected(MarkupFieldKind.percent),
      ],
      verify: (state) {
        expect(state.overall.text, '15');
        expect(state.applied, _fifteen);
      },
    );

    formTest(
      'a key past 999,999.99 dollars is refused with the amount hint',
      events: [
        open(_none, _overallRequest),
        const MarkupFormKindSelected(MarkupFieldKind.amount),
        ...keys('1000000'),
      ],
      verify: (state) {
        expect(state.overall.text, '100000');
        expect(state.hint, MarkupFieldHint.amountTooLarge);
      },
    );

    formTest(
      'switching percent and dollars drops the hint',
      events: [
        open(_none, _overallRequest),
        ...keys('9990'),
        const MarkupFormKindSelected(MarkupFieldKind.amount),
      ],
      verify: (state) => expect(state.hint, isNull),
    );
  });

  group('Per category rows', () {
    formTest(
      'start from the rates the estimate holds, in the fixed order',
      events: [open(_perCategory, _perCategoryRequest)],
      verify: (state) {
        expect(state.categories, MarkupCategory.values);
        expect(
          state.rows[MarkupCategory.material],
          isA<MarkupFieldDraft>().having((d) => d.text, 'text', '20'),
        );
        expect(
          state.rows[MarkupCategory.labor],
          isA<MarkupFieldDraft>()
              .having((d) => d.kind, 'kind', MarkupFieldKind.amount)
              .having((d) => d.text, 'text', '200.00'),
        );
        expect(
          state.rows[MarkupCategory.equipment],
          isA<MarkupFieldDraft>().having((d) => d.text, 'text', '10'),
        );
        expect(state.charge.markupCents, 55380);
        expect(state.charge.chargeCents, 421242);
      },
    );

    formTest(
      'else start from the Overall rate in every row',
      events: [open(_fifteen, _perCategoryRequest)],
      verify: (state) {
        expect(state.rows.values.map((row) => row.text), ['15', '15', '15']);
        expect(state.charge.chargeCents, 420958);
      },
    );

    formTest(
      'a dollar Overall amount is never copied into the rows',
      events: [open(_dollars, _perCategoryRequest)],
      verify: (state) {
        expect(state.rows.values.map((row) => row.text), ['0', '0', '0']);
        expect(state.charge.markupCents, 0);
      },
    );

    formTest(
      'with nothing saved every row is 0%',
      events: [open(_none, _perCategoryRequest)],
      verify: (state) {
        expect(state.rows.values.map((row) => row.text), ['0', '0', '0']);
        expect(state.canApply, isTrue);
      },
    );

    formTest(
      'an empty category gets no row',
      events: [
        open(
          _perCategory,
          _perCategoryRequest,
          lines: _lines
              .where((line) => line.category != MarkupCategory.equipment)
              .toList(),
        ),
      ],
      verify: (state) => expect(state.categories, [
        MarkupCategory.material,
        MarkupCategory.labor,
      ]),
    );

    formTest(
      'a category chip focuses its row with the value selected',
      events: [
        open(
          _perCategory,
          const MarkupFormRequest(
            mode: MarkupMode.perCategory,
            focusCategory: MarkupCategory.labor,
          ),
        ),
        ...keys('3'),
      ],
      verify: (state) {
        expect(state.focus, MarkupCategory.labor);
        expect(
          state.rows[MarkupCategory.labor],
          isA<MarkupFieldDraft>().having((d) => d.text, 'text', '3'),
        );
      },
    );

    formTest(
      'typing 20 in Materials gives a total of 3,945.94',
      events: [
        open(_none, _perCategoryRequest),
        const MarkupFormFieldFocused(MarkupCategory.material),
        ...keys('20'),
      ],
      verify: (state) {
        expect(
          state.rows[MarkupCategory.material],
          isA<MarkupFieldDraft>().having((d) => d.text, 'text', '20'),
        );
        expect(state.charge.markupCents, 28732);
        expect(state.charge.chargeCents, 394594);
        expect(state.charge.categories.first.markupCents, 28732);
      },
    );

    formTest(
      'a row in dollars shows the real markup after rounding, 199.98',
      events: [
        open(_none, _perCategoryRequest),
        const MarkupFormKindSelected(
          MarkupFieldKind.amount,
          MarkupCategory.labor,
        ),
        const MarkupFormFieldFocused(MarkupCategory.labor),
        ...keys('200'),
      ],
      verify: (state) {
        expect(
          state.rows[MarkupCategory.labor],
          isA<MarkupFieldDraft>().having(
            (d) => d.kind,
            'kind',
            MarkupFieldKind.amount,
          ),
        );
        expect(state.charge.categories[1].markupCents, 19998);
      },
    );

    formTest(
      'a row that is empty turns Apply grey',
      events: [
        open(_none, _perCategoryRequest),
        const MarkupFormFieldFocused(MarkupCategory.labor),
        const MarkupFormBackspacePressed(),
      ],
      verify: (state) => expect(state.canApply, isFalse),
    );
  });

  group('details', () {
    formTest(
      'Clear empties the focused field and turns Apply grey',
      events: [
        open(_none, _overallRequest),
        ...keys('18'),
        const MarkupFormCleared(),
      ],
      verify: (state) {
        expect(state.overall.text, '');
        expect(state.canApply, isFalse);
        expect(state.charge.markupCents, 0);
      },
    );

    formTest(
      'Clear after a preset and a tap on the field empties the field',
      events: [
        open(_none, _overallRequest),
        const MarkupFormPresetTapped(10),
        const MarkupFormFieldFocused(null),
        const MarkupFormCleared(),
      ],
      verify: (state) => expect(state.overall.text, isEmpty),
    );

    formTest(
      'a preset tapped while the field is on dollars returns it to percent',
      events: [
        open(_none, _overallRequest),
        const MarkupFormKindSelected(MarkupFieldKind.amount),
        const MarkupFormPresetTapped(10),
      ],
      verify: (state) {
        expect(state.overall.kind, MarkupFieldKind.percent);
        expect(state.overall.text, '10');
      },
    );

    formTest(
      'a tab tap drops the hint',
      events: [
        open(_none, _overallRequest),
        ...keys('9990'),
        const MarkupFormTabSelected(MarkupMode.perCategory),
      ],
      verify: (state) => expect(state.hint, isNull),
    );

    formTest(
      'a saved amount with cents shows both decimals',
      events: [
        open(
          const AppliedMarkup(
            mode: MarkupMode.overall,
            lastOverall: AmountMarkupRate(50025),
          ),
          const MarkupFormRequest(
            mode: MarkupMode.overall,
            fieldKind: MarkupFieldKind.amount,
          ),
        ),
      ],
      verify: (state) => expect(state.overall.text, '500.25'),
    );

    formTest(
      'a saved amount waits on the Overall tab when the form opens on Per category',
      events: [
        open(_dollars, _perCategoryRequest),
        const MarkupFormTabSelected(MarkupMode.overall),
      ],
      verify: (state) {
        expect(state.overall.kind, MarkupFieldKind.amount);
        expect(state.overall.text, '500.00');
      },
    );

    formTest(
      'a category the saved rates leave out starts at 0%',
      events: [
        open(
          const AppliedMarkup(
            mode: MarkupMode.perCategory,
            perCategory: {MarkupCategory.material: PercentMarkupRate(20)},
          ),
          _perCategoryRequest,
        ),
      ],
      verify: (state) {
        expect(
          state.rows[MarkupCategory.material],
          isA<MarkupFieldDraft>().having((d) => d.text, 'text', '20'),
        );
        expect(
          state.rows[MarkupCategory.labor],
          isA<MarkupFieldDraft>().having((d) => d.text, 'text', '0'),
        );
        expect(
          state.rows[MarkupCategory.equipment],
          isA<MarkupFieldDraft>().having((d) => d.text, 'text', '0'),
        );
      },
    );
  });

  group('tabs and Apply', () {
    formTest(
      'a tab tap takes the focus out of the field',
      events: [
        open(_perCategory, _overallRequest),
        const MarkupFormTabSelected(MarkupMode.perCategory),
      ],
      verify: (state) {
        expect(state.focus, isNull);
        expect(state.isFocusOnOverall, isFalse);
      },
    );

    formTest(
      'a tab tap to Per category recomputes the Total',
      events: [
        open(_perCategory, _overallRequest),
        const MarkupFormTabSelected(MarkupMode.perCategory),
      ],
      verify: (state) => expect(state.charge.markupCents, 55380),
    );

    formTest(
      'a tab tap back to Overall recomputes the Total again',
      events: [
        open(_perCategory, _overallRequest),
        const MarkupFormTabSelected(MarkupMode.perCategory),
        const MarkupFormTabSelected(MarkupMode.overall),
      ],
      verify: (state) {
        expect(state.charge.markupCents, 55096);
        expect(state.charge.chargeCents, 420958);
      },
    );

    formTest(
      'each tab keeps its own values',
      events: [
        open(_none, _overallRequest),
        ...keys('18'),
        const MarkupFormTabSelected(MarkupMode.perCategory),
        const MarkupFormFieldFocused(MarkupCategory.material),
        ...keys('5'),
        const MarkupFormTabSelected(MarkupMode.overall),
      ],
      verify: (state) {
        expect(state.overall.text, '18');
        expect(
          state.rows[MarkupCategory.material],
          isA<MarkupFieldDraft>().having((d) => d.text, 'text', '5'),
        );
        expect(state.focus, isNull);
        expect(state.isFocusOnOverall, isFalse);
      },
    );

    formTest(
      'Apply on Overall saves the rate and keeps the held per-category rates',
      events: [open(_perCategory, _overallRequest), ...keys('12.5')],
      verify: (state) {
        expect(state.applied.mode, MarkupMode.overall);
        expect(state.applied.lastOverall, const PercentMarkupRate(12.5));
        expect(state.applied.perCategory, _perCategory.perCategory);
      },
    );

    formTest(
      'Apply on Per category saves the rows and keeps the Overall rate',
      events: [
        open(_fifteen, _perCategoryRequest),
        const MarkupFormFieldFocused(MarkupCategory.material),
        ...keys('20'),
      ],
      verify: (state) {
        expect(state.applied.mode, MarkupMode.perCategory);
        expect(state.applied.lastOverall, const PercentMarkupRate(15));
        expect(
          state.applied.perCategory[MarkupCategory.material],
          const PercentMarkupRate(20),
        );
        expect(
          state.applied.perCategory[MarkupCategory.labor],
          const PercentMarkupRate(15),
        );
      },
    );

    formTest(
      'a row in dollars with no amount typed counts as zero dollars',
      events: [
        open(_none, _perCategoryRequest),
        const MarkupFormKindSelected(
          MarkupFieldKind.amount,
          MarkupCategory.labor,
        ),
      ],
      verify: (state) {
        expect(
          state.rows[MarkupCategory.labor],
          isA<MarkupFieldDraft>().having(
            (d) => d.rate,
            'rate',
            const AmountMarkupRate(0),
          ),
        );
        expect(state.canApply, isFalse);
      },
    );

    formTest(
      'only the categories with a row have a charge',
      events: [
        open(
          _perCategory,
          _perCategoryRequest,
          lines: _lines
              .where((line) => line.category != MarkupCategory.equipment)
              .toList(),
        ),
      ],
      verify: (state) => expect(state.categoryCharges.keys, [
        MarkupCategory.material,
        MarkupCategory.labor,
      ]),
    );

    formTest(
      'Per category with every row at zero applies as no markup',
      events: [open(_none, _perCategoryRequest)],
      verify: (state) {
        expect(state.applied.mode, MarkupMode.overall);
        expect(state.applied.isNone, isTrue);
        expect(state.applied.perCategory.keys, MarkupCategory.values);
      },
    );
  });

  group('review fixes', () {
    formTest(
      'a tap on % after a saved dollar amount shows 0',
      events: [
        open(_dollars, _overallRequest),
        const MarkupFormKindSelected(MarkupFieldKind.percent),
      ],
      verify: (state) {
        expect(state.overall.kind, MarkupFieldKind.percent);
        expect(state.overall.text, '0');
        expect(state.canApply, isTrue);
      },
    );

    formTest(
      'a tap on dollars keeps the saved dollar amount, and an empty percent stays empty',
      events: [
        open(_dollars, _overallRequest),
        const MarkupFormKindSelected(MarkupFieldKind.amount),
      ],
      verify: (state) {
        expect(state.overall.amountText, '500.00');
        expect(state.overall.percentText, '');
      },
    );

    formTest(
      'Other % after a saved dollar amount leaves the percent field empty',
      events: [open(_dollars, _overallRequest)],
      verify: (state) => expect(state.overall.percentText, ''),
    );

    formTest(
      'a dollar tap on a row moves the focus to that row and empties it',
      events: [
        open(_perCategory, _perCategoryRequest),
        const MarkupFormFieldFocused(MarkupCategory.material),
        const MarkupFormKindSelected(
          MarkupFieldKind.amount,
          MarkupCategory.equipment,
        ),
        ...keys('5'),
      ],
      verify: (state) {
        expect(state.focus, MarkupCategory.equipment);
        expect(
          state.rows[MarkupCategory.equipment],
          isA<MarkupFieldDraft>().having((d) => d.text, 'text', '5'),
        );
        expect(
          state.rows[MarkupCategory.material],
          isA<MarkupFieldDraft>().having((d) => d.text, 'text', '20'),
        );
      },
    );

    formTest(
      'a saved 8.45% opens as 8.5, rounded half up',
      events: [
        open(
          const AppliedMarkup(
            mode: MarkupMode.overall,
            lastOverall: PercentMarkupRate(8.45),
          ),
          _overallRequest,
        ),
      ],
      verify: (state) => expect(state.overall.text, '8.5'),
    );
  });

  group('equality', () {
    final events = <String, (MarkupFormEvent Function(int), int, int)>{
      'start': (
        (i) => MarkupFormStarted(
          markup: i == 0 ? _perCategory : AppliedMarkup.none,
          request: _perCategoryRequest,
          lines: const [],
        ),
        0,
        1,
      ),
      'tab': ((i) => MarkupFormTabSelected(MarkupMode.values[i]), 0, 1),
      'field focus': (
        (i) => MarkupFormFieldFocused(MarkupCategory.values[i]),
        0,
        1,
      ),
      'key': ((i) => MarkupFormKeyPressed('$i'), 1, 2),
      'preset': ((i) => MarkupFormPresetTapped(i), 10, 15),
      'kind': ((i) => MarkupFormKindSelected(MarkupFieldKind.values[i]), 0, 1),
    };

    events.forEach((name, event) {
      final (build, one, other) = event;

      test('the $name event is told apart by what it carries', () {
        expect(build(one), build(one));
        expect(build(one), isNot(build(other)));
      });
    });

    test('an event that carries nothing has nothing to compare', () {
      expect(const MarkupFormCleared().props, isEmpty);
    });
  });

  group('rates the account keeps', () {
    const request = MarkupFormRequest(
      mode: MarkupMode.perCategory,
      keptPerCategory: {
        MarkupCategory.material: PercentMarkupRate(20),
        MarkupCategory.labor: AmountMarkupRate(20000),
      },
    );

    formTest(
      'fill the rows of an estimate with no markup, with Apply on',
      events: [open(_none, request)],
      verify: (state) {
        expect(
          state.rows[MarkupCategory.material],
          isA<MarkupFieldDraft>().having((d) => d.text, 'text', '20'),
        );
        expect(
          state.rows[MarkupCategory.labor],
          isA<MarkupFieldDraft>()
              .having((d) => d.kind, 'kind', MarkupFieldKind.amount)
              .having((d) => d.text, 'text', '200.00'),
        );
        expect(state.canApply, isTrue);
        expect(state.applied.mode, MarkupMode.perCategory);
      },
    );
  });
}
