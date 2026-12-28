import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_message_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/features/preview/domain/mappers/markup_message_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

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
const _materialsOnly = AppliedMarkup(
  mode: MarkupMode.perCategory,
  lastOverall: PercentMarkupRate(15),
  perCategory: {MarkupCategory.material: PercentMarkupRate(20)},
);
const _twoRows = AppliedMarkup(
  mode: MarkupMode.perCategory,
  lastOverall: PercentMarkupRate(15),
  perCategory: {
    MarkupCategory.material: PercentMarkupRate(20),
    MarkupCategory.labor: AmountMarkupRate(20000),
  },
);

MarkupMessage? change(
  AppliedMarkup before,
  AppliedMarkup after, {
  bool showMarkup = false,
  MarkupChangeSource source = MarkupChangeSource.chip,
}) => MarkupMessageMapper.forChange(
  before: before,
  after: after,
  showMarkup: showMarkup,
  source: source,
);

void main() {
  group('rates the account keeps', () {
    test('a row changed from a kept rate is named on its own', () {
      const after = AppliedMarkup(
        mode: MarkupMode.perCategory,
        perCategory: {
          MarkupCategory.material: PercentMarkupRate(10),
          MarkupCategory.labor: PercentMarkupRate(25),
        },
      );

      final message = MarkupMessageMapper.forChange(
        before: _none,
        after: after,
        showMarkup: false,
        source: MarkupChangeSource.messageApply,
        kept: const {
          MarkupCategory.material: PercentMarkupRate(10),
          MarkupCategory.labor: PercentMarkupRate(20),
        },
      );

      expect(
        message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.categoryApplied)
            .having((m) => m.category, 'category', MarkupCategory.labor),
      );
    });
  });

  group('Overall to Overall', () {
    test('no change gives no message', () {
      expect(change(_fifteen, _fifteen), isNull);
    });

    test('two messages for the same change are equal', () {
      expect(change(_none, _fifteen), change(_none, _fifteen));
      expect(change(_none, _fifteen), isNot(change(_fifteen, _none)));
    });

    test('a rate gives rateAdded with the old setting as the way back', () {
      final message = change(_none, _fifteen);

      expect(
        message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.rateAdded)
            .having((m) => m.rate, 'rate', const PercentMarkupRate(15))
            .having((m) => m.undoTo, 'undoTo', _none),
      );
    });

    test('zero gives removed', () {
      expect(
        change(_fifteen, _none),
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.removed)
            .having((m) => m.undoTo, 'undoTo', _fifteen),
      );
    });

    test('a dollar amount with the switch on is its own line', () {
      expect(
        change(_none, _dollars, showMarkup: true),
        isA<MarkupMessage>().having(
          (m) => m.kind,
          'kind',
          MarkupMessageKind.rateAddedOwnLine,
        ),
      );
    });

    test('a dollar amount with the switch off is split across the prices', () {
      expect(
        change(_none, _dollars),
        isA<MarkupMessage>().having(
          (m) => m.kind,
          'kind',
          MarkupMessageKind.rateSplitAcrossPrices,
        ),
      );
    });
  });

  group('to Overall from Per category', () {
    test('names the last Overall rate and offers Per category back', () {
      final message = change(_materialsOnly, _fifteen);

      expect(
        message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.overallOn)
            .having((m) => m.rate, 'rate', const PercentMarkupRate(15))
            .having((m) => m.undoTo, 'undoTo', _materialsOnly),
      );
    });

    test('a form Apply that leaves every row at zero says removed', () {
      final message = change(
        _materialsOnly,
        _none,
        source: MarkupChangeSource.formApply,
      );

      expect(
        message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.removed)
            .having((m) => m.undoTo, 'undoTo', _materialsOnly),
      );
    });

    test('a form Apply with no old Overall rate shows no message', () {
      const neverOverall = AppliedMarkup(
        mode: MarkupMode.perCategory,
        perCategory: {MarkupCategory.material: PercentMarkupRate(20)},
      );

      final message = change(
        neverOverall,
        neverOverall.copyWith(
          mode: MarkupMode.overall,
          lastOverall: const PercentMarkupRate(15),
        ),
        source: MarkupChangeSource.formApply,
      );

      expect(message, isNull);
    });

    test('a form Apply from Overall with no old Overall rate still names the '
        'new rate', () {
      const never = AppliedMarkup(mode: MarkupMode.overall);

      final message = change(
        never,
        _fifteen,
        source: MarkupChangeSource.formApply,
      );

      expect(
        message,
        isA<MarkupMessage>().having(
          (m) => m.kind,
          'kind',
          MarkupMessageKind.rateAdded,
        ),
      );
    });

    test('a form Apply with an old Overall rate of 0% names the new rate', () {
      final message = change(
        _materialsOnly.copyWith(lastOverall: PercentMarkupRate.zero),
        _materialsOnly.copyWith(
          mode: MarkupMode.overall,
          lastOverall: const PercentMarkupRate(15),
        ),
        source: MarkupChangeSource.formApply,
      );

      expect(
        message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.overallOn)
            .having((m) => m.rate, 'rate', const PercentMarkupRate(15)),
      );
    });

    test('names 0% when the old Overall rate was zero', () {
      final message = change(
        _materialsOnly,
        _materialsOnly.copyWith(
          mode: MarkupMode.overall,
          lastOverall: PercentMarkupRate.zero,
        ),
      );

      expect(
        message,
        isA<MarkupMessage>().having(
          (m) => m.rate,
          'rate',
          PercentMarkupRate.zero,
        ),
      );
    });
  });

  group('to Per category', () {
    test('the first Apply in the form shows no message', () {
      expect(
        change(_fifteen, _materialsOnly, source: MarkupChangeSource.formApply),
        isNull,
      );
    });

    test('a tab tap with saved rates names Per category', () {
      final held = _fifteen.copyWith(
        perCategory: const {MarkupCategory.material: PercentMarkupRate(20)},
      );

      final message = change(
        held,
        held.copyWith(mode: MarkupMode.perCategory),
        source: MarkupChangeSource.tab,
      );

      expect(
        message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.perCategoryOn)
            .having((m) => m.undoTo, 'undoTo', held),
      );
    });

    test('a tab tap with no Overall rate at all has no way back', () {
      const held = AppliedMarkup(
        mode: MarkupMode.overall,
        perCategory: {MarkupCategory.material: PercentMarkupRate(20)},
      );

      final message = change(
        held,
        held.copyWith(mode: MarkupMode.perCategory),
        source: MarkupChangeSource.tab,
      );

      expect(
        message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.perCategoryOn)
            .having((m) => m.undoTo, 'undoTo', isNull),
      );
    });

    test('a tab tap after an Overall rate of 0% has the way back', () {
      final held = _none.copyWith(
        perCategory: const {MarkupCategory.material: PercentMarkupRate(20)},
      );

      final message = change(
        held,
        held.copyWith(mode: MarkupMode.perCategory),
        source: MarkupChangeSource.tab,
      );

      expect(
        message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.perCategoryOn)
            .having((m) => m.undoTo, 'undoTo', held),
      );
    });

    test('a change of rows while on Per category keeps the way back', () {
      const held = AppliedMarkup(
        mode: MarkupMode.perCategory,
        perCategory: {MarkupCategory.material: PercentMarkupRate(20)},
      );

      final message = change(
        held,
        held.copyWith(
          perCategory: const {
            MarkupCategory.material: PercentMarkupRate(25),
            MarkupCategory.labor: PercentMarkupRate(10),
          },
        ),
      );

      expect(
        message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.perCategoryOn)
            .having((m) => m.undoTo, 'undoTo', held),
      );
    });

    test('Apply in the message names the one category that changed', () {
      final message = change(
        _fifteen,
        _materialsOnly,
        source: MarkupChangeSource.messageApply,
      );

      expect(
        message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.categoryApplied)
            .having((m) => m.category, 'category', MarkupCategory.material)
            .having((m) => m.rate, 'rate', const PercentMarkupRate(20))
            .having((m) => m.undoTo, 'undoTo', _fifteen),
      );
    });

    test('a form that sends every row names only the row that changed', () {
      const edited = AppliedMarkup(
        mode: MarkupMode.perCategory,
        lastOverall: PercentMarkupRate(15),
        perCategory: {
          MarkupCategory.material: PercentMarkupRate(25),
          MarkupCategory.labor: AmountMarkupRate(20000),
          MarkupCategory.equipment: PercentMarkupRate.zero,
        },
      );
      const before = AppliedMarkup(
        mode: MarkupMode.perCategory,
        lastOverall: PercentMarkupRate(15),
        perCategory: {
          MarkupCategory.material: PercentMarkupRate(20),
          MarkupCategory.labor: AmountMarkupRate(20000),
        },
      );

      final message = MarkupMessageMapper.forChange(
        before: before,
        after: edited,
        showMarkup: true,
        source: MarkupChangeSource.formApply,
      );

      expect(
        message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.categoryApplied)
            .having((m) => m.category, 'category', MarkupCategory.material),
      );
    });

    test('a form Apply on rates that already exist names the changed row', () {
      final message = change(
        _materialsOnly,
        _twoRows,
        source: MarkupChangeSource.formApply,
      );

      expect(
        message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.categoryApplied)
            .having((m) => m.category, 'category', MarkupCategory.labor),
      );
    });

    test('a chip or a Back to link never names a category', () {
      final held = _fifteen.copyWith(
        perCategory: const {MarkupCategory.material: PercentMarkupRate(20)},
      );

      final message = change(
        held,
        _twoRows.copyWith(lastOverall: const PercentMarkupRate(15)),
      );

      expect(
        message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.perCategoryOn)
            .having((m) => m.category, 'category', isNull),
      );
    });

    test('a form Apply that changes no row gives the general message', () {
      final held = _fifteen.copyWith(
        perCategory: const {MarkupCategory.material: PercentMarkupRate(20)},
      );

      final message = change(
        held,
        held.copyWith(mode: MarkupMode.perCategory),
        source: MarkupChangeSource.formApply,
      );

      expect(
        message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.perCategoryOn)
            .having((m) => m.undoTo, 'undoTo', held),
      );
    });

    test('Per category to Per category with no Overall rate can go back', () {
      const before = AppliedMarkup(
        mode: MarkupMode.perCategory,
        perCategory: {MarkupCategory.material: PercentMarkupRate(20)},
      );
      const after = AppliedMarkup(
        mode: MarkupMode.perCategory,
        perCategory: {
          MarkupCategory.material: PercentMarkupRate(20),
          MarkupCategory.labor: AmountMarkupRate(20000),
          MarkupCategory.equipment: PercentMarkupRate(10),
        },
      );

      final message = change(
        before,
        after,
        source: MarkupChangeSource.formApply,
      );

      expect(
        message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.perCategoryOn)
            .having((m) => m.undoTo, 'undoTo', before),
      );
    });

    test('two changed rows give the general message', () {
      final message = change(
        _fifteen.copyWith(
          perCategory: const {MarkupCategory.equipment: PercentMarkupRate(5)},
        ),
        _twoRows,
        source: MarkupChangeSource.formApply,
      );

      expect(
        message,
        isA<MarkupMessage>().having(
          (m) => m.kind,
          'kind',
          MarkupMessageKind.perCategoryOn,
        ),
      );
    });
  });

  group('switch', () {
    test('a % rate gives no message', () {
      expect(
        MarkupMessageMapper.forSwitch(
          markup: _fifteen,
          showMarkup: true,
          undoTo: _none,
        ),
        isNull,
      );
    });

    test('Per category gives no message', () {
      expect(
        MarkupMessageMapper.forSwitch(
          markup: _materialsOnly,
          showMarkup: true,
          undoTo: _none,
        ),
        isNull,
      );
    });

    test('a dollar amount says where the markup went', () {
      final on = MarkupMessageMapper.forSwitch(
        markup: _dollars,
        showMarkup: true,
        undoTo: _none,
      );
      final off = MarkupMessageMapper.forSwitch(
        markup: _dollars,
        showMarkup: false,
        undoTo: _none,
      );

      expect(
        on,
        isA<MarkupMessage>().having(
          (m) => m.kind,
          'kind',
          MarkupMessageKind.rateAddedOwnLine,
        ),
      );
      expect(
        off,
        isA<MarkupMessage>()
            .having(
              (m) => m.kind,
              'kind',
              MarkupMessageKind.rateSplitAcrossPrices,
            )
            .having((m) => m.undoTo, 'undoTo', _none),
      );
    });
  });
}
