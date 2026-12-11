import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/features/calculator/presentation/formatters/size_entry_parser.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

void main() {
  group('CalculatorLabelFormatter.suggestionSemantics (CA-1073, product '
      'decision of 6 December 2026, item 1)', () {
    final labels = CalculatorLabelFormatter(AppLocalizationsEn());

    CalculatorSuggestion conversion(Quantity value, String text) =>
        CalculatorSuggestion(
          key: null,
          value: value,
          kind: CalculatorSuggestionKind.conversion,
          text: text,
        );

    test('a conversion is read as it shows, with its unit only, then the '
        'unit in words, its power included', () {
      for (final (value, text, label) in [
        (const Length(768 * 22, unit: Unit.foot), '22ft', '22ft, in feet'),
        (
          const Length(768 * 22, unit: Unit.footInch),
          '22ft 0in',
          '22ft 0in, in feet and inches',
        ),
        (const Area(180.0 * 4096 * 144), '180ft²', '180ft², in square feet'),
        (
          const Area(15.12 * 2519.685 * 2519.685, unit: Unit.metre),
          '15.12m²',
          '15.12m², in square meters',
        ),
        (
          const Volume(40, unit: Unit.yard),
          '1.48yd³',
          '1.48yd³, in cubic yards',
        ),
        (
          const Volume(40, unit: Unit.boardFoot),
          '480bf',
          '480bf, in board feet',
        ),
        (
          const Area(43560.0 * 4096 * 144, unit: Unit.acre),
          '1acre',
          '1acre, in acres',
        ),
        (
          const Weight(7800, unit: Unit.kilogram),
          '35.38kg',
          '35.38kg, in kilograms',
        ),
        (const Angle(38.5), '38.5°', '38.5°, in degrees'),
        (
          const Angle(38.5, spelling: AngleSpelling.degreesMinutesSeconds),
          '38°30′00″',
          '38°30′00″, in degrees, minutes and seconds',
        ),
      ]) {
        expect(
          labels.suggestionSemantics(conversion(value, text)),
          label,
          reason: text,
        );
      }
    });

    test('zero and a negative value are read the same way, and a scalar has '
        'no unit to read', () {
      expect(
        labels.suggestionSemantics(conversion(const Volume(0), '0ft³')),
        '0ft³, in cubic feet',
      );
      expect(
        labels.suggestionSemantics(
          conversion(const Length(-768, unit: Unit.foot), '-1ft'),
        ),
        '-1ft, in feet',
      );
      expect(
        labels.suggestionSemantics(conversion(const Scalar(3), '3')),
        isNull,
      );
    });

    test('any other chip keeps the label it shows', () {
      for (final kind in [
        CalculatorSuggestionKind.answer,
        CalculatorSuggestionKind.runningTotal,
        CalculatorSuggestionKind.materialCount,
      ]) {
        expect(
          labels.suggestionSemantics(
            CalculatorSuggestion(
              key: 'Area',
              value: const Area(180.0 * 4096 * 144),
              kind: kind,
              text: '180ft²',
            ),
          ),
          isNull,
          reason: kind.name,
        );
      }
    });
  });

  group('CalculatorLabelFormatter.valueText', () {
    test('reads Error under an error chip and the state\'s text otherwise', () {
      final l10n = AppLocalizationsEn();
      final labels = CalculatorLabelFormatter(l10n);
      const five = ValueChip(
        entry: EntryBuffer([Token(digits: '5')]),
        isActive: false,
      );
      final failed = CalculatorState.initial().copyWith(
        tape: const Tape(
          chips: [five, ErrorChip(CalculationError.divisionByZero)],
        ),
      );
      expect(failed.valueReadsError, isTrue);
      expect(labels.valueText(failed), l10n.calculatorValueError);
      expect(labels.valueText(failed), 'Error');
      final typed = CalculatorState.initial().copyWith(
        tape: const Tape(chips: [five]),
      );
      expect(typed.valueReadsError, isFalse);
      expect(labels.valueText(typed), '5');
      final reopened = CalculatorState.initial().copyWith(
        tape: const Tape(
          chips: [
            five,
            ErrorChip(CalculationError.divisionByZero),
            ValueChip(operator: Operator.divide),
          ],
        ),
      );
      expect(
        reopened.valueReadsError,
        isTrue,
        reason: 'the divisor ÷ 0 reopened is empty, so the error still reads',
      );
      expect(labels.valueText(reopened), 'Error');
      final retyped = CalculatorState.initial().copyWith(
        tape: const Tape(
          chips: [
            five,
            ErrorChip(CalculationError.divisionByZero),
            ValueChip(
              operator: Operator.divide,
              entry: EntryBuffer([Token(digits: '2')]),
            ),
          ],
        ),
      );
      expect(retyped.valueReadsError, isFalse);
      expect(labels.valueText(retyped), '2');
    });

    test('reads no Error under a chip that is not the divisor ÷ 0 reopened: a '
        'key after an error chip, or a step inside a bracket that took the '
        'divisor\'s place', () {
      const five = ValueChip(
        entry: EntryBuffer([Token(digits: '5')]),
        isActive: false,
      );
      final width = CalculatorState.initial().copyWith(
        tape: const Tape(
          chips: [
            five,
            ErrorChip(CalculationError.dimensionError),
            ValueChip(key: 'Width'),
          ],
        ),
      );
      expect(width.valueReadsError, isFalse);
      final grouped = CalculatorState.initial().copyWith(
        tape: const Tape(
          chips: [
            five,
            ErrorChip(CalculationError.divisionByZero),
            BracketChip(
              operator: Operator.divide,
              inner: [
                ValueChip(
                  entry: EntryBuffer([Token(digits: '3')]),
                  isActive: false,
                ),
                ValueChip(operator: Operator.multiply),
              ],
              isOpen: true,
            ),
          ],
        ),
      );
      expect(grouped.valueReadsError, isFalse);
    });
  });

  test('the keyboard\'s visible words come from l10n (CA-1370)', () {
    final l10n = AppLocalizationsEn();
    final labels = CalculatorLabelFormatter(l10n).keyboardLabels;

    expect(
      (
        labels.viewAll,
        labels.functionKeys,
        labels.groupHeader('Shapes'),
        labels.measurementSystem,
        labels.imperial,
        labels.metric,
      ),
      (
        l10n.calculatorViewAllButton,
        l10n.calculatorFunctionKeysTitle,
        l10n.calculatorGroupHeader('Shapes'),
        l10n.calculatorMeasurementSystem,
        l10n.calculatorUnitSystemImperial,
        l10n.calculatorUnitSystemMetric,
      ),
    );
  });

  group('CalculatorLabelFormatter: a count says what it counts (rule 4.7; '
      'rows 217, 218)', () {
    PieceSize sheet() => PieceSize(
      width: const Length(48 * Length.ticksPerInch, unit: Unit.inch),
      height: const Length(96 * Length.ticksPerInch, unit: Unit.inch),
    );

    test('the value row of an accepted sheet count reads 12.83 Sheets, and '
        'every other value reads as it is', () {
      final l10n = AppLocalizationsEn();
      final labels = CalculatorLabelFormatter(l10n);
      final counted = CalculatorState.initial().copyWith(
        tape: Tape(
          chips: [
            ResultChip(
              key: Trade.drywall.resultKey,
              value: const Scalar(12.83),
              size: sheet(),
            ),
          ],
        ),
      );

      expect(labels.valueText(counted), l10n.calculatorValueSheets('12.83'));
      expect(labels.valueText(counted), '12.83 Sheets');
      expect(labels.countText(Trade.drywall.resultKey, '5.63'), '5.63 Sheets');
      expect(labels.countText(Trade.drywall.offerKey, '5.63'), '5.63');
      expect(labels.countText('Area', '180ft²'), '180ft²');
      expect(labels.countText(null, '12'), '12');
    });

    test('the tape chip of a sheet count reads 12.83 Sheets under Number of '
        'sheets, dashed while a chip before it is edited too; the dash a '
        'reopened bracket puts in its place stays a dash, and another chip '
        'under the same key keeps its text', () {
      final l10n = AppLocalizationsEn();
      final labels = CalculatorLabelFormatter(l10n);

      final localized = labels.localizeChips([
        CoreCalculatorChip(
          type: CoreCalculatorChipType.result,
          label: Trade.drywall.resultKey,
          value: '12.83',
        ),
        CoreCalculatorChip(
          type: CoreCalculatorChipType.dashed,
          label: Trade.drywall.resultKey,
          value: '5.63',
        ),
        CoreCalculatorChip(
          type: CoreCalculatorChipType.result,
          label: Trade.drywall.resultKey,
          value: CalculatorState.staleResultDash,
        ),
        const CoreCalculatorChip(
          type: CoreCalculatorChipType.result,
          label: 'Area',
          value: '180ft²',
        ),
        CoreCalculatorChip(
          type: CoreCalculatorChipType.result,
          label: Trade.drywall.resultKey,
        ),
      ]);

      expect(
        [for (final chip in localized) chip.value],
        ['12.83 Sheets', '5.63 Sheets', '—', '180ft²', null],
      );
      expect(localized.first.label, l10n.calculatorAnswerNumberOfSheets);
    });

    test('an area the Drywal key named reads Drywall covered area, from '
        'the strings', () {
      final l10n = AppLocalizationsEn();
      final labels = CalculatorLabelFormatter(l10n);

      expect(
        labels.displayLabel(Trade.drywall.coveredAreaKey),
        l10n.calculatorAnswerDrywallCoveredArea,
      );
      expect(
        labels.displayLabel(Trade.drywall.coveredAreaKey),
        'Drywall covered area',
      );
    });

    test('a stored size is drawn as an editable pill under its name, with '
        'the tap it was given', () {
      final l10n = AppLocalizationsEn();
      final labels = CalculatorLabelFormatter(l10n);
      var taps = 0;

      final sheetSize = labels.dependentKey(
        const CalculatorStoredSizePill(
          id: DependentKeyId.sheetSize,
          sizeText: '48in x 96in',
        ),
        onPressed: () => taps++,
      );
      final pieceSize = labels.dependentKey(
        const CalculatorStoredSizePill(
          id: DependentKeyId.pieceSize,
          sizeText: '8in x 16in',
        ),
        onPressed: () {},
      );
      sheetSize.onPressed!();

      expect(sheetSize.label, l10n.calculatorPillSheetSize);
      expect(sheetSize.value, '48in x 96in');
      expect(sheetSize.kind, CoreDependentKeyKind.editable);
      expect(sheetSize.semanticsHint, l10n.calculatorPillEditSizeHint);
      expect(taps, 1);
      expect(pieceSize.label, l10n.calculatorPillPieceSize);
      expect(pieceSize.value, '8in x 16in');
    });
  });

  group('CalculatorLabelFormatter keyboard semantics (CA-1198)', () {
    final l10n = AppLocalizationsEn();
    final labels = CalculatorLabelFormatter(l10n);
    final semantics = labels.keyboardSemantics(isKeypadFolded: false);

    test('each key is read in the app\'s words, built from what it shows', () {
      expect(
        semantics.digitLabel(DigitType.seven),
        l10n.calculatorKeyDigitSemantics(DigitType.seven.label),
      );
      expect(
        semantics.operatorLabel(OperatorType.add),
        l10n.calculatorKeyOperatorSemantics(OperatorType.add.symbol),
      );
      expect(
        semantics.unitLabel(UnitType.feet),
        l10n.calculatorKeyUnitSemantics(UnitType.feet.label),
      );
      expect(
        semantics.resultLabel('='),
        l10n.calculatorKeyResultSemantics('='),
      );
      expect(semantics.resultHint, l10n.calculatorKeyResultHint);
    });

    test('each control key has its own label and hint', () {
      expect(
        [
          for (final action in const [
            ControlAction.delete,
            ControlAction.clearAll,
            ControlAction.paren,
          ])
            (semantics.controlLabel(action), semantics.controlHint(action)),
        ],
        [
          (l10n.calculatorKeyDeleteSemantics, l10n.calculatorKeyDeleteHint),
          (l10n.calculatorKeyClearAllSemantics, l10n.calculatorKeyClearAllHint),
          (l10n.calculatorBracketKeySemantics, l10n.calculatorBracketKeyHint),
        ],
      );
    });

    test('the fold handle is read by what a tap on it will do: "Hide keypad" '
        'while the keys are up and "Show keypad" while the keypad is folded '
        '(Section 1.4, decision tree row 412; CA-1535)', () {
      expect(
        [
          labels.keyboardSemantics(isKeypadFolded: false).dragHandle,
          labels.keyboardSemantics(isKeypadFolded: true).dragHandle,
        ],
        [
          l10n.calculatorKeypadHandleHideSemantics,
          l10n.calculatorKeypadHandleShowSemantics,
        ],
      );
    });

    test('View all, the unit switch and a group are read in the app\'s '
        'words', () {
      expect(semantics.viewAllLabel, l10n.calculatorViewAllSemantics);
      expect(semantics.viewAllHint, l10n.calculatorViewAllHint);
      expect(
        semantics.unitSystemSwitch,
        l10n.calculatorUnitSystemSwitchSemantics,
      );
      expect(
        semantics.groupHeader('Shapes'),
        l10n.calculatorGroupHeaderSemantics('Shapes'),
      );
      expect(
        semantics.reorderHandle('Shapes'),
        l10n.calculatorReorderGroupSemantics('Shapes'),
      );
    });
  });

  group('CalculatorLabelFormatter toasts (Section 5)', () {
    final l10n = AppLocalizationsEn();
    final labels = CalculatorLabelFormatter(l10n);

    test('the editing guard is titled "Finish this value first" and names '
        'the incomplete number, or says the value is empty', () {
      const dangling = CalculatorFinishValueToast(value: '18');
      expect(labels.toastTitle(dangling), l10n.calculatorToastFinishValueTitle);
      expect(
        labels.toastBody(dangling),
        l10n.calculatorToastFinishValueBody('18'),
      );
      expect(labels.toastBody(dangling), contains("18 isn't complete"));

      const empty = CalculatorFinishValueToast(value: '');
      expect(labels.toastTitle(empty), l10n.calculatorToastFinishValueTitle);
      expect(labels.toastBody(empty), l10n.calculatorToastValueEmptyBody);
      expect(labels.toastBody(empty), contains('empty'));
    });

    test('⌫ on the emptied first chip reads as one sentence, the doc\'s', () {
      const toast = CalculatorTypeNewFirstValueToast();
      expect(labels.toastTitle(toast), isNull);
      expect(
        labels.toastBody(toast),
        'Type a new first value, or press C to start again.',
      );
    });

    test('a unit is spelled out by its engine id', () {
      expect(labels.unitName(Unit.yard), 'yards');
      expect(labels.unitName(Unit.pound), 'pounds');
      expect(labels.unitName(Unit.metricTon), 'metric tons');
      expect(labels.unitName(Unit.footInch), 'feet and inches');
    });

    test('every unit the engine knows is spelled out, none by its raw id', () {
      for (final unit in Unit.values) {
        expect(labels.unitName(unit), isNot(unit.name), reason: unit.name);
        expect(labels.unitName(unit), isNotEmpty, reason: unit.name);
      }
    });

    test('a unit key of the Unit group is named by its face, as the doc '
        'points at it ("Press ⌫ to remove Lbs"); a unit column key by its '
        'name', () {
      expect(labels.unitKeyFace(Unit.pound), l10n.calculatorKeyLbs);
      expect(labels.unitKeyFace(Unit.kilogram), l10n.calculatorKeyKg);
      expect(labels.unitKeyFace(Unit.ton), l10n.calculatorKeyTons);
      expect(labels.unitKeyFace(Unit.metricTon), l10n.calculatorKeyMetricTons);
      expect(labels.unitKeyFace(Unit.boardFoot), l10n.calculatorKeyBdFt);
      expect(labels.unitKeyFace(Unit.metre), l10n.calculatorKeyMetre);
      expect(labels.unitKeyFace(Unit.centimetre), l10n.calculatorKeyCentimetre);
      expect(labels.unitKeyFace(Unit.millimetre), l10n.calculatorKeyMillimetre);
      expect(labels.unitKeyFace(Unit.foot), labels.unitName(Unit.foot));
    });

    test('"Can\'t append <unit> here" is titled with the unit spelled out and '
        'says what cannot continue with it', () {
      const toast = CalculatorCannotAppendUnitToast(
        value: '18ft 8in 78',
        unit: Unit.yard,
      );
      expect(
        labels.toastTitle(toast),
        l10n.calculatorToastCannotAppendTitle('yards'),
      );
      expect(
        labels.toastBody(toast),
        l10n.calculatorToastCannotAppendBody('18ft 8in 78', 'yards'),
      );
      expect(labels.toastBody(toast), contains('steps down'));
    });

    test('a field of the size editor that spells no size is answered in the '
        'words of its reason, and one that spells a size in none (B1, B2)', () {
      expect(
        labels.sizeEntryError(
          const SizeEntryLength(
            Length(48 * Length.ticksPerInch, unit: Unit.inch),
          ),
          field: 'Length',
        ),
        isNull,
      );
      expect(
        labels.sizeEntryError(
          const SizeEntryRefused(SizeEntryRefusal.zero),
          field: 'Length',
        ),
        'Size must be more than zero.',
      );
      expect(
        labels.sizeEntryError(
          const SizeEntryRefused(SizeEntryRefusal.unfinished),
          field: 'Length',
        ),
        'Finish this value first',
      );
      expect(
        labels.sizeEntryError(
          const SizeEntryRefused(SizeEntryRefusal.unitUsedTwice),
          field: 'Length',
        ),
        'Finish this value first',
        reason: 'a refusal that names no unit has no words of its own',
      );
    });

    test('each refusal of a size field says what to do next, in the words '
        'of term 2.16 (B3, B4)', () {
      const parser = SizeEntryParser();
      String? error(String field) => labels.sizeEntryError(
        parser.read(field, MeasurementSystem.imperial),
        field: 'Length',
      );

      expect(error('4Feet20CM'), 'Use feet and inches, or m and cm.');
      expect(error('6Inch4Feet'), 'Type feet first, then inches.');
      expect(
        error('0.0001Inch'),
        '0.0001in rounds to 0in. Type a bigger size.',
      );
      expect(
        error('99999999999999Inch'),
        'Over 19,999,999.99. Type a smaller size.',
      );
      expect(error('8'), '8 has no unit yet. Press a unit key.');
      expect(error('0Feet'), 'Size must be more than zero.');
      expect(error(''), 'Size must be more than zero.');
    });

    test('the same mistakes in the other units are named for those units', () {
      const parser = SizeEntryParser();
      String? error(String field) => labels.sizeEntryError(
        parser.read(field, MeasurementSystem.metric),
        field: 'Length',
      );

      expect(
        error('1M1M'),
        'Length has M twice. Press ⌫ to remove the second M. Then press CM '
        'for 1m 1cm.',
      );
      expect(
        error('5CM5CM'),
        'Length has CM twice. Press ⌫ to remove the second CM. Then press '
        'MM for 5cm 5mm.',
      );
      expect(
        error('2Yards2Yards'),
        'Length has Yards twice. Press ⌫ to remove the second Yards. Then '
        'press Feet for 2yd 2ft.',
      );
      expect(
        error('4Inch4Inch'),
        'Length has Inch twice. A length takes one Inch. Press ⌫ to remove '
        'the second Inch.',
      );
      expect(
        error('4MM4MM'),
        'Length has MM twice. A length takes one MM. Press ⌫ to remove the '
        'second MM.',
      );
      expect(error('20CM1M'), 'Type m first, then cm.');
      expect(error('4Feet4Yards'), 'Type yards first, then feet.');
      expect(error('0.4MM'), '0.4mm rounds to 0mm. Type a bigger size.');
    });

    group('a unit pressed again names the field, the key and how many times '
        'it was pressed (B6; term 2.16, owner\'s words of 2 December)', () {
      const parser = SizeEntryParser();

      test('4 [Feet] 4 [Feet] in Length', () {
        expect(
          labels.sizeEntryError(
            parser.read('4 Feet 4 Feet ', MeasurementSystem.imperial),
            field: 'Length',
          ),
          'Length has Feet twice. Press ⌫ to remove the second Feet. Then '
          'press Inch for 4ft 4in.',
        );
      });

      test('1 [M] [M] in Length', () {
        expect(
          labels.sizeEntryError(
            parser.read('1 M M ', MeasurementSystem.metric),
            field: 'Length',
          ),
          'Length has M twice. A length takes one M. Press ⌫ to remove the '
          'second M.',
        );
      });

      test('1 [M] [M] [M] in Length', () {
        expect(
          labels.sizeEntryError(
            parser.read('1 M M M ', MeasurementSystem.metric),
            field: 'Length',
          ),
          'Length has M 3 times. A length takes one M. Press ⌫ twice to '
          'remove the extra M.',
        );
      });

      test('1 [M] [M] [M] as CoreUI 0.106 writes it, "1MMM", and four Ms '
          'with no spaces', () {
        String? error(String field) => labels.sizeEntryError(
          parser.read(field, MeasurementSystem.metric),
          field: 'Length',
        );

        expect(
          error('1MMM'),
          'Length has M 3 times. A length takes one M. Press ⌫ twice to '
          'remove the extra M.',
        );
        expect(
          error('1MMMM'),
          'Length has M 4 times. A length takes one M. Press ⌫ 3 times to '
          'remove the extra M.',
        );
      });

      test('the Width field is named Width, and 4 presses ask for ⌫ 3 '
          'times', () {
        expect(
          labels.sizeEntryError(
            parser.read('1 M M M M ', MeasurementSystem.metric),
            field: 'Width',
          ),
          'Width has M 4 times. A length takes one M. Press ⌫ 3 times to '
          'remove the extra M.',
        );
      });
    });

    test('a fraction after feet says "Finish the fraction", as = does on the '
        'tape (B7; Section 6)', () {
      const parser = SizeEntryParser();
      for (final text in ['4Feet1/2', '5Feet3/4']) {
        expect(
          labels.sizeEntryError(
            parser.read(text, MeasurementSystem.imperial),
            field: 'Length',
          ),
          'Finish the fraction. Press a unit key: 1 [/] 2 [Inch] → 1/2in.',
          reason: text,
        );
      }
    });

    test('"Calculation can\'t be processed" names the two values with their '
        'kinds, the running result first, then the next step: a tap on the '
        'value after the error chip, ⌫ inside a bracket (CA-1551; Section '
        '5.3; decision tree row 598)', () {
      const pounds = Weight(7800, unit: Unit.pound);
      const feet = Length(12 * Length.ticksPerFoot, unit: Unit.foot);
      const landed = CalculatorIncompatibleKindsToast(
        left: pounds,
        leftText: '78lbs',
        right: feet,
        rightText: '12ft',
        insideABracket: false,
      );

      expect(labels.toastTitle(landed), "Calculation can't be processed");
      expect(
        labels.toastBody(landed),
        '78lbs is a weight and 12ft is a length. Tap 12ft to change it.',
      );
      expect(
        labels.toastBody(
          const CalculatorIncompatibleKindsToast(
            left: Length(6 * Length.ticksPerFoot, unit: Unit.foot),
            leftText: '6ft',
            right: Weight(200, unit: Unit.pound),
            rightText: '2lbs',
            insideABracket: true,
          ),
        ),
        '6ft is a length and 2lbs is a weight. Press ⌫ to change 2lbs.',
      );
    });

    test('"Calculation can\'t be processed" says which value has no unit, '
        'never "plain number" (CA-1551; decision tree row 598)', () {
      expect(
        labels.toastBody(
          const CalculatorIncompatibleKindsToast(
            left: Length(Length.ticksPerFoot, unit: Unit.foot),
            leftText: '1ft',
            right: Scalar(2),
            rightText: '2',
            insideABracket: true,
          ),
        ),
        '1ft has a unit and 2 has none. Press ⌫ to change 2.',
      );
      expect(
        labels.toastBody(
          const CalculatorIncompatibleKindsToast(
            left: Scalar(5),
            leftText: '5',
            right: Length(3 * Length.ticksPerFoot, unit: Unit.foot),
            rightText: '3ft',
            insideABracket: true,
          ),
        ),
        '5 has no unit and 3ft has a unit. Press ⌫ to change 3ft.',
      );
      expect(
        labels.toastBody(
          const CalculatorIncompatibleKindsToast(
            left: Scalar(78),
            leftText: '78',
            right: Length(12 * Length.ticksPerFoot, unit: Unit.foot),
            rightText: '12ft',
            insideABracket: false,
          ),
        ),
        '78 has no unit and 12ft has a unit. Tap 12ft to change it.',
      );
    });

    test('in a chip edit the ending names the edited chip, and an edit that '
        'breaks a later step says where the running result comes from '
        '(CA-1551; decision tree rows 416 and 598, K12)', () {
      const feet = Length(5 * Length.ticksPerFoot, unit: Unit.foot);
      expect(
        labels.toastBody(
          const CalculatorIncompatibleKindsToast(
            left: Weight(200, unit: Unit.pound),
            leftText: '2lbs',
            right: feet,
            rightText: '5ft',
            insideABracket: false,
            editedText: '2lbs',
          ),
        ),
        '2lbs is a weight and 5ft is a length. Press ⌫ to change 2lbs.',
      );
      expect(
        labels.toastBody(
          const CalculatorIncompatibleKindsToast(
            left: Weight(1200, unit: Unit.pound),
            leftText: '12lbs',
            right: Length(3 * Length.ticksPerFoot, unit: Unit.foot),
            rightText: '3ft',
            insideABracket: false,
            editedText: '6lbs',
            leftSource: '6lbs × 2',
          ),
        ),
        '6lbs × 2 is 12lbs, a weight. 3ft is a length. Press ⌫ to change '
        '6lbs.',
      );
      expect(
        labels.toastBody(
          const CalculatorIncompatibleKindsToast(
            left: feet,
            leftText: '5ft',
            right: Scalar(2),
            rightText: '2',
            insideABracket: false,
            editedText: '5ft',
            leftSource: '5ft × 1',
          ),
        ),
        '5ft has a unit and 2 has none. Press ⌫ to change 5ft.',
        reason: 'a value with no unit keeps its own sentence',
      );
    });

    test('each kind reads as row 598 words it: a length, an area, a volume '
        '(board feet too), a weight, an angle; never "dimensions"', () {
      expect(
        labels.clashKind(const Length(768, unit: Unit.footInch)),
        'a length',
      );
      expect(labels.clashKind(const Length(768, unit: Unit.metre)), 'a length');
      expect(labels.clashKind(const Area(1)), 'an area');
      expect(labels.clashKind(const Area(1, unit: Unit.acre)), 'an area');
      expect(labels.clashKind(const Volume(1)), 'a volume');
      expect(
        labels.clashKind(const Volume(1, unit: Unit.boardFoot)),
        'a volume',
      );
      expect(labels.clashKind(const Weight(1, unit: Unit.ton)), 'a weight');
      expect(labels.clashKind(const Angle(30)), 'an angle');
      expect(
        labels.toastBody(
          const CalculatorIncompatibleKindsToast(
            left: Area(12),
            leftText: '12ft²',
            right: Angle(30),
            rightText: '30°',
            insideABracket: false,
          ),
        ),
        '12ft² is an area and 30° is an angle. Tap 30° to change it.',
      );
    });

    test('a number with no unit has no kind word: it reads as a neutral '
        '"a value", never the engine\'s name for it', () {
      expect(labels.clashKind(const Scalar(2)), 'a value');
    });

    test('"Size not added" tells the user the store refused the size (N2)', () {
      const toast = CalculatorSizeNotAddedToast();
      expect(labels.toastTitle(toast), 'Size not added');
      expect(labels.toastBody(toast), 'This size was not added. Try again.');
    });

    test('a trade key that cannot count says why, in the doc\'s words: '
        '"Area must be more than zero", "No sheet sizes" and "No block or '
        'brick sizes" (CA-1478; Sections 21.3 and 1.4; row 599)', () {
      const zero = CalculatorAreaMoreThanZeroToast();
      const noSheets = CalculatorNoSizesToast(Trade.drywall);
      const noPieces = CalculatorNoSizesToast(Trade.masonry);

      expect(labels.toastTitle(zero), 'Area must be more than zero');
      expect(
        labels.toastBody(zero),
        'This area has no count. Tap a chip to change a number, or press C '
        'to start a new entry.',
      );
      expect(labels.toastTitle(noSheets), 'No sheet sizes');
      expect(labels.toastTitle(noPieces), 'No block or brick sizes');
      expect(
        labels.toastBody(noSheets),
        'Drag the keypad down and tap + Add size.',
      );
      expect(labels.toastBody(noPieces), labels.toastBody(noSheets));
    });

    test('"Length must be more than zero" and "Volume must be more than '
        'zero" (CA-1582; Section 21.3; row 407)', () {
      const length = CalculatorLengthMoreThanZeroToast();
      const volume = CalculatorVolumeMoreThanZeroToast();

      expect(labels.toastTitle(length), 'Length must be more than zero');
      expect(
        labels.toastBody(length),
        'This length has no footing, fence or count. Tap a chip to change a '
        'number, or press C to start a new entry.',
      );
      expect(labels.toastTitle(volume), 'Volume must be more than zero');
      expect(
        labels.toastBody(volume),
        'This volume has no weight. Tap a chip to change a number, or press '
        'C to start a new entry.',
      );
    });

    test('"{Key} needs a length / an area / a volume" writes the key in full, '
        'names the value shown with its kind, and drops "Then press {Key}." '
        'when the body would go over 14 words, × being no word (K13; decision '
        'tree row 623)', () {
      expect(
        labels.toastTitle(
          const CalculatorMaterialsKeyNeedsToast(key: MaterialsKey.footing),
        ),
        'Footing needs a length',
      );
      expect(
        labels.toastTitle(
          const CalculatorMaterialsKeyNeedsToast(key: MaterialsKey.masonry),
        ),
        'Masonry needs an area',
      );
      expect(
        labels.toastTitle(
          const CalculatorMaterialsKeyNeedsToast(key: MaterialsKey.drywall),
        ),
        'Drywall needs an area',
      );
      expect(
        labels.toastTitle(
          const CalculatorMaterialsKeyNeedsToast(key: MaterialsKey.weight),
        ),
        'Weight needs a volume',
      );
      expect(
        labels.toastBody(
          const CalculatorMaterialsKeyNeedsToast(
            key: MaterialsKey.fence,
            amount: Weight(500, unit: Unit.pound),
            amountText: '5lbs',
          ),
        ),
        '5lbs is a weight. Type a Length first, such as Length 75ft.',
      );
      expect(
        labels.toastBody(
          const CalculatorMaterialsKeyNeedsToast(
            key: MaterialsKey.quantityAtSpacing,
          ),
        ),
        'Type a Length first, such as Length 75ft. Then press Qty@OC.',
      );
      expect(
        labels.toastBody(
          const CalculatorMaterialsKeyNeedsToast(key: MaterialsKey.weight),
        ),
        'Work out a volume first, such as 18ft × 4ft × 2ft. Then press Weight.',
        reason: '13 words without the two × signs, so the key stays',
      );
      expect(
        labels.toastBody(
          const CalculatorMaterialsKeyNeedsToast(
            key: MaterialsKey.masonry,
            amount: Angle(30),
            amountText: '30°',
          ),
        ),
        '30° is an angle. Work out an area first, such as 18ft × 4ft.',
        reason: '16 words with "Then press Masonry.", so it is dropped',
      );
      expect(CalculatorLabelFormatter.needsBodyMostWords, 14);
    });

    test('"Then press {Key}." stays at exactly 14 words and goes at 15: an '
        'amount written with no letter or digit counts as no word', () {
      expect(
        labels.toastBody(
          const CalculatorMaterialsKeyNeedsToast(
            key: MaterialsKey.fence,
            amount: Weight(500, unit: Unit.pound),
            amountText: '–',
          ),
        ),
        '– is a weight. Type a Length first, such as Length 75ft. Then press '
        'Fence.',
        reason: '3 + 8 + 3 = 14 words',
      );
      expect(
        labels.toastBody(
          const CalculatorMaterialsKeyNeedsToast(
            key: MaterialsKey.fence,
            amount: Weight(500, unit: Unit.pound),
            amountText: '5lbs',
          ),
        ),
        '5lbs is a weight. Type a Length first, such as Length 75ft.',
        reason: '4 + 8 + 3 = 15 words',
      );
    });

    test('a typed area refused next to named sizes says so in the tree\'s '
        'words: two sizes name themselves and the value that stays, and the '
        'title names the unit key by its face; one size names itself, and a '
        'volume next to Height says Height goes with the area (rows 585 and '
        '619)', () {
      const twoSizes = CalculatorBesideNamedSizesToast(
        unit: Unit.inch,
        sizesMakeAnArea: true,
        sizeKeys: ['Length', 'Height'],
        sizeValues: ['20in', '9in'],
        number: '50',
        value: '50in',
      );
      const threeSizes = CalculatorBesideNamedSizesToast(
        unit: Unit.foot,
        sizesMakeAnArea: true,
        sizeKeys: ['Length', 'Width', 'Height'],
        sizeValues: ['2ft', '3ft', '4ft'],
        number: '7.5',
        value: '7.5ft',
      );
      const riseAndRun = CalculatorBesideNamedSizesToast(
        unit: Unit.foot,
        sizeKeys: ['Rise', 'Run', 'Diag'],
        sizeValues: ['3ft', '4ft', '5ft'],
        number: '2.5',
        value: '2.5ft',
      );
      const oneSize = CalculatorBesideNamedSizesToast(
        unit: Unit.inch,
        sizeKeys: ['Length'],
        sizeValues: ['3in'],
        number: '2',
        value: '2in',
      );
      const diag = CalculatorBesideNamedSizesToast(
        unit: Unit.foot,
        sizeKeys: ['Diag'],
        sizeValues: ['5ft'],
        number: '0',
        value: '0ft',
      );
      const volume = CalculatorBesideNamedSizesToast(
        unit: Unit.inch,
        sizeKeys: ['Height'],
        sizeValues: ['9in'],
        number: '50',
        value: '50in²',
        raisesToAVolume: true,
      );
      const yards = CalculatorBesideNamedSizesToast(
        unit: Unit.yard,
        sizeKeys: ['Length', 'Width'],
        sizeValues: ['2yd', '3yd'],
        number: '4',
        value: '4yd',
      );

      expect(labels.toastTitle(twoSizes), 'Last Inch press did nothing');
      expect(
        labels.toastBody(twoSizes),
        'Length 20in and Height 9in already make an area. 50 stays 50in.',
      );
      expect(labels.toastTitle(threeSizes), 'Last Feet press did nothing');
      expect(
        labels.toastBody(threeSizes),
        'Length 2ft and Width 3ft already make an area. 7.5 stays 7.5ft.',
      );
      expect(labels.toastTitle(riseAndRun), 'Last Feet press did nothing');
      expect(
        labels.toastBody(riseAndRun),
        'Rise 3ft and Run 4ft do not go with 2.5ft². Press × to multiply.',
      );
      expect(labels.toastTitle(oneSize), 'Last Inch press did nothing');
      expect(
        labels.toastBody(oneSize),
        'Length 3in does not go with 2in². 2 stays 2in. Press × to multiply.',
      );
      expect(labels.toastTitle(diag), 'Last Feet press did nothing');
      expect(
        labels.toastBody(diag),
        'Diag 5ft does not go with 0ft². 0 stays 0ft. Press × to multiply.',
      );
      expect(labels.toastTitle(volume), 'Last Inch press did nothing');
      expect(
        labels.toastBody(volume),
        'Height 9in goes with 50in², not 50in³. Press = for the volume.',
      );
      expect(labels.toastTitle(yards), 'Last Yards press did nothing');
      expect(
        labels.toastBody(
          const CalculatorBesideNamedSizesToast(
            unit: Unit.inch,
            sizeKeys: [],
            sizeValues: [],
            number: '2',
            value: '2in',
          ),
        ),
        isEmpty,
      );
    });

    test('a unit key under Sides names the key and the count, and points at '
        'Diameter, or at = once Diameter or Radius is on the tape (decision '
        'tree row 595; acceptance criterion 7)', () {
      const metres = CalculatorSidesTakesACountToast(
        unit: Unit.metre,
        count: '6',
        hasItsSize: false,
      );
      const boardFeet = CalculatorSidesTakesACountToast(
        unit: Unit.boardFoot,
        count: '12',
        hasItsSize: true,
      );

      expect(labels.toastTitle(metres), 'Last m press did nothing');
      expect(
        labels.toastBody(metres),
        'Sides is a count. 6 means 6 sides. For the size, press Diameter.',
      );
      expect(labels.toastTitle(boardFeet), 'Last Bd Ft press did nothing');
      expect(
        labels.toastBody(boardFeet),
        'Sides is a count. 12 means 12 sides, with no unit. Press = for the '
        'answer.',
      );
    });

    test('Length or Width after a typed area names the key and the area '
        '(decision tree row 597; acceptance criterion 6)', () {
      const length = CalculatorOnlyHeightGoesWithAnAreaToast(
        key: 'Length',
        area: '2in²',
      );
      const width = CalculatorOnlyHeightGoesWithAnAreaToast(
        key: 'Width',
        area: '180ft²',
      );

      expect(labels.toastTitle(length), 'Last Length press did nothing');
      expect(
        labels.toastBody(length),
        'Only Height goes with 2in². Press Height for a volume, or press × '
        'to multiply.',
      );
      expect(labels.toastTitle(width), 'Last Width press did nothing');
      expect(
        labels.toastBody(width),
        'Only Height goes with 180ft². Press Height for a volume, or press × '
        'to multiply.',
      );
    });

    test('Width after a typed area and Height names the volume the two make, '
        'Height first (review of 18 December 2026)', () {
      const width = CalculatorAreaAndHeightMakeAVolumeToast(
        key: 'Width',
        height: '9ft',
        area: '50ft²',
        volume: '16.67yd³',
      );

      expect(labels.toastTitle(width), 'Last Width press did nothing');
      expect(
        labels.toastBody(width),
        'Height 9ft and 50ft² already make a volume. Press = for 16.67yd³.',
      );
    });

    test('a compound part with no unit yet is titled by its number and told '
        'the key that closes it, "or =" only under a dimension key with an '
        'inch part under 12; = on a part too large keeps the title and names '
        'only the unit key (decision tree rows 77, 101, 337 and 547)', () {
      const bare = CalculatorPartHasNoUnitYetToast(
        number: '5',
        value: '12ft 5in',
        unit: Unit.inch,
        offersEquals: false,
      );
      const named = CalculatorPartHasNoUnitYetToast(
        number: '8',
        value: '10ft 8in',
        unit: Unit.inch,
        offersEquals: true,
      );
      const tooLarge = CalculatorPartHasNoUnitYetToast(
        number: '50',
        value: '9ft 50in',
        unit: Unit.inch,
        offersEquals: false,
      );
      const metric = CalculatorPartHasNoUnitYetToast(
        number: '5',
        value: '1m 5cm',
        unit: Unit.centimetre,
        offersEquals: false,
      );
      const onEquals = CalculatorPartHasNoUnitYetToast(
        number: '55',
        value: '12ft 55in',
        unit: Unit.inch,
        offersEquals: false,
        refusedEquals: true,
      );

      expect(labels.toastTitle(bare), '5 has no unit yet');
      expect(
        labels.toastBody(bare),
        'Press Inch for 12ft 5in. Or press ⌫, then + or ×.',
      );
      expect(labels.toastTitle(named), '8 has no unit yet');
      expect(
        labels.toastBody(named),
        'Press Inch or = for 10ft 8in. Or press ⌫, then + or ×.',
      );
      expect(labels.toastTitle(tooLarge), '50 has no unit yet');
      expect(
        labels.toastBody(tooLarge),
        'Press Inch for 9ft 50in. Or press ⌫, then + or ×.',
      );
      expect(
        labels.toastBody(metric),
        'Press cm for 1m 5cm. Or press ⌫, then + or ×.',
      );
      expect(labels.toastTitle(onEquals), '55 has no unit yet');
      expect(labels.toastBody(onEquals), 'Press Inch for 12ft 55in.');
    });

    test('a metric key on a part typed after feet reads "Can\'t append '
        '<unit> here" / "A value stays in one system. …", and a weight key '
        '"Can\'t add a weight here" / "<typed> is a length. …" (decision '
        'tree rows 69 and 73)', () {
      const metres = CalculatorPartRefusesUnitToast(
        refusedUnit: Unit.metre,
        typed: '12ft 5',
        value: '12ft 5in',
        unit: Unit.inch,
      );
      const centimetres = CalculatorPartRefusesUnitToast(
        refusedUnit: Unit.centimetre,
        typed: '3yd 2',
        value: '3yd 2ft',
        unit: Unit.foot,
      );
      const pounds = CalculatorPartRefusesUnitToast(
        refusedUnit: Unit.pound,
        typed: '12ft 5',
        value: '12ft 5in',
        unit: Unit.inch,
      );

      expect(labels.toastTitle(metres), "Can't append meters here");
      expect(
        labels.toastBody(metres),
        'A value stays in one system. Press Inch to finish 12ft 5in.',
      );
      expect(labels.toastTitle(centimetres), "Can't append centimeters here");
      expect(
        labels.toastBody(centimetres),
        'A value stays in one system. Press Feet to finish 3yd 2ft.',
      );
      expect(labels.toastTitle(pounds), "Can't add a weight here");
      expect(
        labels.toastBody(pounds),
        '12ft 5 is a length. Press Inch to finish 12ft 5in.',
      );
    });

    test('"<Key> takes a length, not <kind>" names the key and the kind of '
        'the unit pressed, and its body the key to remove, then Feet or Inch '
        '(B2; product decision of 13 November 2026)', () {
      const pounds = CalculatorNeedsLengthToast(key: 'Width', unit: Unit.pound);
      expect(
        labels.toastTitle(pounds),
        l10n.calculatorToastNeedsLengthTitle(
          l10n.calculatorKeyWidth,
          l10n.calculatorUnitKind('weight'),
        ),
      );
      expect(labels.toastTitle(pounds), 'Width takes a length, not weight');
      expect(
        labels.toastBody(pounds),
        l10n.calculatorToastNeedsLengthBody(l10n.calculatorKeyLbs),
      );
      expect(labels.toastBody(pounds), contains('remove Lbs'));

      const boardFeet = CalculatorNeedsLengthToast(
        key: 'Width',
        unit: Unit.boardFoot,
      );
      expect(
        labels.toastTitle(boardFeet),
        'Width takes a length, not board feet',
      );
      expect(
        labels.toastBody(boardFeet),
        'Press ⌫ to remove Bd Ft, then press Feet or Inch.',
      );
      expect(labels.unitKind(Unit.kilogram), 'weight');
      expect(labels.unitKind(Unit.acre), 'an area');
      expect(l10n.calculatorUnitKind('volume'), 'a volume');
      expect(labels.unitKind(Unit.boardFoot), 'board feet');
    });

    test('"Pitch cannot use <kind>" names a weight or board feet, and its '
        'body the two keys that finish the number typed (B3; rule 4.10)', () {
      const pounds = CalculatorPitchUnitToast(unit: Unit.pound, value: '6');
      expect(labels.toastTitle(pounds), 'Pitch cannot use a weight');
      expect(
        labels.toastBody(pounds),
        'Press Inch for 6in/12in. Press = for 6 degrees.',
      );
      expect(
        labels.toastTitle(
          const CalculatorPitchUnitToast(unit: Unit.metricTon, value: '6'),
        ),
        'Pitch cannot use a weight',
      );
      const boardFeet = CalculatorPitchUnitToast(
        unit: Unit.boardFoot,
        value: '4.5',
      );
      expect(labels.toastTitle(boardFeet), 'Pitch cannot use board feet');
      expect(
        labels.toastBody(boardFeet),
        'Press Inch for 4.5in/12in. Press = for 4.5 degrees.',
      );
    });

    test('"<Key> keeps <value>" says what the unit would make the value', () {
      const toast = CalculatorKeepsLengthToast(
        key: 'Width',
        unit: Unit.inch,
        value: '4in',
      );
      expect(
        labels.toastTitle(toast),
        l10n.calculatorToastKeepsLengthTitle(l10n.calculatorKeyWidth, '4in'),
      );
      expect(
        labels.toastBody(toast),
        l10n.calculatorToastKeepsLengthBody(
          'inches',
          '4in',
          l10n.calculatorKeyWidth,
        ),
      );
      expect(labels.toastBody(toast), contains('would make this 4in²'));
    });

    test(
      'on an Imperial phone a weight or board feet under a plain Pitch '
      'rise names the full key and says the number stays a rise (CA-1541)',
      () {
        for (final (unit, title, body) in const [
          (
            Unit.pound,
            'Pitch cannot use a weight',
            '8 stays as 8in/12in. Pounds is a weight, not a pitch.',
          ),
          (
            Unit.kilogram,
            'Pitch cannot use a weight',
            '8 stays as 8in/12in. Kilograms is a weight, not a pitch.',
          ),
          (
            Unit.ton,
            'Pitch cannot use a weight',
            '8 stays as 8in/12in. Tons is a weight, not a pitch.',
          ),
          (
            Unit.metricTon,
            'Pitch cannot use a weight',
            '8 stays as 8in/12in. Metric tons is a weight, not a pitch.',
          ),
          (
            Unit.boardFoot,
            'Pitch cannot use board feet',
            '8 stays as 8in/12in. Board feet is not a pitch.',
          ),
        ]) {
          final toast = CalculatorPitchUnitToast(
            unit: unit,
            value: '8',
            readsRise: true,
          );
          expect(labels.toastTitle(toast), title, reason: unit.name);
          expect(labels.toastBody(toast), body, reason: unit.name);
        }
        expect(
          labels.toastBody(
            const CalculatorPitchUnitToast(unit: Unit.pound, value: '30'),
          ),
          'Press Inch for 30in/12in. Press = for 30 degrees.',
          reason: 'a number read as degrees keeps the rule 4.10 words',
        );
      },
    );

    test('under Pitch the "keeps" Alert has the row 456 words', () {
      const toast = CalculatorKeepsLengthToast(
        key: 'Pitch',
        unit: Unit.inch,
        value: '6in',
      );
      expect(labels.toastTitle(toast), 'Pitch keeps 6in');
      expect(
        labels.toastBody(toast),
        'Pressing inches again would make this 6in² — Pitch can\'t hold an '
        'area or volume.',
      );
    });

    test('the point or the D:M:S key refused on a third minutes digit is '
        'titled "Minutes have two digits" and its body names ⌫, not the key '
        'just refused (rules 4.10, 4.12)', () {
      const toast = CalculatorMinutesThirdDigitToast();
      expect(labels.toastTitle(toast), 'Minutes have two digits');
      expect(labels.toastBody(toast), 'Press ⌫ to remove a digit.');
      expect(
        labels.toastBody(toast),
        isNot(labels.toastBody(const CalculatorMinutesTwoDigitsToast())),
      );
    });

    test('"Editing this group" is one sentence saying how to close it', () {
      const toast = CalculatorEditingGroupToast();
      expect(labels.toastTitle(toast), isNull);
      expect(labels.toastBody(toast), l10n.calculatorToastEditingGroup);
      expect(labels.toastBody(toast), contains('Press ( ) to close it'));
    });

    test('a removed result is one sentence naming the result by its label', () {
      const toast = CalculatorResultRemovedToast(keys: ['Arcsine']);
      expect(labels.toastTitle(toast), isNull);
      expect(
        labels.toastBody(toast),
        l10n.calculatorToastResultRemoved(labels.displayLabel('Arcsine')),
      );
      expect(labels.toastBody(toast), contains('removed'));
    });

    test('two removed results are both named, and more than two the first '
        'and how many more (Section 5.5)', () {
      const two = CalculatorResultRemovedToast(keys: ['Diagonal', 'Calc']);
      expect(
        labels.toastBody(two),
        l10n.calculatorToastResultsRemovedBoth(
          labels.displayLabel('Diagonal'),
          labels.displayLabel('Calc'),
        ),
      );
      expect(labels.toastBody(two), contains('Diagonal and Calc removed'));
      const three = CalculatorResultRemovedToast(
        keys: ['Diagonal', 'Calc', 'Calc'],
      );
      expect(
        labels.toastBody(three),
        l10n.calculatorToastResultsRemovedMore(
          labels.displayLabel('Diagonal'),
          2,
        ),
      );
      expect(labels.toastBody(three), contains('and 2 more removed'));
    });

    test('CA-1094: with no strip note there are no note words, so the strip '
        'shows its suggestions or its placeholder (Section 1.8)', () {
      expect(labels.noteText(null), isNull);
    });

    test('CA-1376: the percent tip says what it adds or takes off, of the '
        'total or of the bracket, in full up to 52 characters and in its '
        'short form past them (Section 1.8)', () {
      CalculatorPercentTipNote tip({
        bool adds = true,
        bool bracket = false,
        String total = '1,500',
        String amount = '150',
      }) => CalculatorPercentTipNote(
        addsToTheTotal: adds,
        percent: '10%',
        total: total,
        amount: amount,
        ofTheBracket: bracket,
      );

      expect(labels.noteText(tip()), 'Adds 10% of the total 1,500 = 150.');
      expect(
        labels.noteText(tip(bracket: true)),
        'Adds 10% of the bracket 1,500 = 150.',
      );
      expect(
        labels.noteText(tip(adds: false)),
        'Takes off 10% of the total 1,500 = 150.',
      );
      expect(
        labels.noteText(tip(adds: false, bracket: true)),
        'Takes off 10% of the bracket 1,500 = 150.',
      );
      final atTheLimit = tip(total: '12345678901234', amount: '123456789012');
      expect(labels.noteText(atTheLimit), hasLength(52));
      expect(labels.noteText(atTheLimit), startsWith('Adds 10% of the total'));
      expect(
        labels.noteText(tip(total: '123456789012345', amount: '123456789012')),
        'Adds 10% of the total so far.',
      );
      expect(
        labels.noteText(
          tip(adds: false, total: '1234567890', amount: '123456789012'),
        ),
        'Takes off 10% of the total so far.',
      );
    });

    test('CA-1514, CA-1515: the bracket key inside an edit and a strip chip '
        'on a waiting operator read in the words of Sections 5.5 and 5.1', () {
      expect(
        labels.toastTitle(const CalculatorFinishTheEditToast()),
        'Finish the edit first',
      );
      expect(
        labels.toastBody(const CalculatorFinishTheEditToast()),
        'Tap the chip again to finish the edit, then press ( ).',
      );
      expect(
        labels.toastTitle(const CalculatorTypeANumberFirstToast(operator: '×')),
        'Type a number first',
      );
      expect(
        labels.toastBody(const CalculatorTypeANumberFirstToast(operator: '×')),
        'Type the number after ×, or press ⌫.',
      );
      expect(
        labels.toastBody(const CalculatorTypeANumberFirstToast(operator: '+')),
        'Type the number after +, or press ⌫.',
      );
      expect(
        labels.toastBody(const CalculatorTypeANumberFirstToast(operator: '÷')),
        'Type the number after ÷, or press ⌫.',
      );
      expect(
        labels.toastBody(const CalculatorTypeANumberFirstToast(operator: '−')),
        'Type the number after −, or press ⌫.',
      );
      for (final toast in const [
        CalculatorEqualsNeedsANumberToast(operator: '×'),
        CalculatorBracketNeedsANumberToast(operator: '×'),
      ]) {
        expect(labels.toastTitle(toast), 'Type a number first');
      }
      expect(
        labels.toastBody(
          const CalculatorEqualsNeedsANumberToast(operator: '×'),
        ),
        'Type the number after ×, then press =.',
      );
      expect(
        labels.toastBody(
          const CalculatorEqualsNeedsANumberToast(operator: '+'),
        ),
        'Type the number after +, then press =.',
      );
      expect(
        labels.toastBody(
          const CalculatorBracketNeedsANumberToast(operator: '×'),
        ),
        'Type the number after ×, then press ( ).',
      );
      expect(
        labels.toastBody(
          const CalculatorBracketNeedsANumberToast(operator: '+'),
        ),
        'Type the number after +, then press ( ).',
      );
    });

    test('S2b (CA-1091): the "Saved to history" card has no title, names '
        'the result beside its message, and says carried forward (Section '
        '1.7, term 2.19, rule 4.9)', () {
      const banked = CalculatorSavedToHistoryToast(
        resultKey: 'Calc',
        resultText: '60ft²',
        carriedForward: false,
      );
      expect(labels.toastTitle(banked), isNull);
      expect(labels.toastBody(banked), 'Saved to history');
      expect(labels.toastHighlight(banked), 'Calc 60ft²');
      expect(
        labels.toastHighlight(
          const CalculatorSavedToHistoryToast(
            resultKey: 'Calc',
            resultText: '60ft²',
            carriedForward: true,
          ),
        ),
        'Calc 60ft² carried forward',
      );
      expect(
        labels.toastHighlight(
          const CalculatorSavedToHistoryToast(
            resultKey: null,
            resultText: null,
            carriedForward: false,
          ),
        ),
        isNull,
      );
      expect(
        labels.toastHighlight(const CalculatorEditingGroupToast()),
        isNull,
      );
    });

    test('CA-1091: the card of a tape that ended in an error names its keys '
        'and the error\'s own words, as the error chip reads them (decision '
        'tree rows 35 and 153)', () {
      expect(
        labels.toastHighlight(
          const CalculatorSavedToHistoryToast(
            resultKey: null,
            resultText: '9999999ft × 9999999',
            error: CalculationError.outOfRange,
            carriedForward: false,
          ),
        ),
        '9999999ft × 9999999 = Too large',
      );
      expect(
        labels.toastHighlight(
          const CalculatorSavedToHistoryToast(
            resultKey: 'Calc',
            resultText: '5ft 0in × 9999999',
            error: CalculationError.outOfRange,
            carriedForward: true,
          ),
        ),
        'Calc 5ft 0in × 9999999 = Too large carried forward',
      );
      expect(
        labels.toastHighlight(
          const CalculatorSavedToHistoryToast(
            resultKey: null,
            resultText: '7lbs ÷ 12ft',
            error: CalculationError.dimensionError,
            carriedForward: false,
          ),
        ),
        '7lbs ÷ 12ft = Dimension Error',
      );
    });

    test('CA-1376: each percent Alert reads in the words of rule 4.12', () {
      final words = {
        const CalculatorPercentNeedsANumberToast(operator: '−'): (
          'Type a number first',
          'Type the number after −, then press %.',
        ),
        const CalculatorPercentNeedsAnOperatorToast(insideABracket: true): (
          '% needs an operator first',
          'Press ) and +, −, × or ÷, then the percent.',
        ),
        const CalculatorPercentNeedsAnOperatorToast(insideABracket: false): (
          '% needs an operator first',
          'Press +, −, × or ÷, then the percent.',
        ),
        const CalculatorAlreadyAPercentToast(): (
          'Already a percent',
          'Press +, −, × or ÷ to go on, or ⌫ to remove the %.',
        ),
        const CalculatorPercentTakesNoUnitToast(): (
          'That number is a percent',
          'A percent has no unit. Press +, −, × or ÷ to go on.',
        ),
        const CalculatorPercentHasNoUnitToast(): (
          'A percent has no unit',
          'Press ⌫ to remove the unit, then press %.',
        ),
        const CalculatorPercentDividesByZeroToast(bracket: '(2−2)'): (
          'Cannot divide by zero',
          'The bracket (2−2) is 0. Press ⌫ to change the bracket.',
        ),
      };
      for (final MapEntry(key: toast, value: (title, body)) in words.entries) {
        expect(labels.toastTitle(toast), title, reason: '$toast');
        expect(labels.toastBody(toast), body, reason: '$toast');
      }
    });

    test('= on a pitch or a slope warning repeats the note, title then body, '
        'and a Sides count no polygon has reads as its own note (Section '
        '1.8; decision tree rows 339, 375; CA-1094)', () {
      final words = {
        CalculatorRangeWarning.pitchUnderRightAngle: (
          'A pitch must be under 90°',
          'Edit the Pitch chip.',
        ),
        CalculatorRangeWarning.pitchAtLeastZero: (
          'A pitch must be 0° or more',
          'Edit the Pitch chip.',
        ),
        CalculatorRangeWarning.flatPitchHasNoRun: (
          'A flat pitch has no run',
          'Edit the Pitch chip.',
        ),
        CalculatorRangeWarning.slopeAboveZero: (
          'Slope must be more than 0%',
          'Edit the Slope chip.',
        ),
      };
      expect(words.keys.toSet(), CalculatorRangeWarning.values.toSet());
      for (final MapEntry(key: warning, value: (title, body))
          in words.entries) {
        final toast = CalculatorRangeWarningToast(warning);
        expect(labels.toastTitle(toast), title, reason: warning.name);
        expect(labels.toastBody(toast), body, reason: warning.name);
      }
      expect(
        labels.noteText(const CalculatorSidesNotWholeNote()),
        'Sides needs a whole number, 3 or more.',
      );
      expect(
        labels.noteText(const CalculatorSlopeOutOfRangeNote()),
        'Slope must be more than 0%. Edit the Slope chip.',
      );
    });
  });

  group('CalculatorLabelFormatter.localizeChips with a chip tap', () {
    final l10n = AppLocalizationsEn();
    final labels = CalculatorLabelFormatter(l10n);
    const chips = [
      CoreCalculatorChip(type: CoreCalculatorChipType.editable, value: '22ft'),
      CoreCalculatorChip(type: CoreCalculatorChipType.active, value: '18'),
      CoreCalculatorChip(type: CoreCalculatorChipType.result, value: '396ft²'),
      CoreCalculatorChip(type: CoreCalculatorChipType.dashed, value: '396ft²'),
    ];

    test('a value chip taps back with its own index; a result chip, dashed '
        'or not, takes no tap', () {
      final tapped = <int>[];
      final localized = labels.localizeChips(chips, onChipTap: tapped.add);

      localized[0].onTap!();
      localized[1].onTap!();
      expect(tapped, [0, 1]);
      expect(localized[2].onTap, isNull);
      expect(localized[3].onTap, isNull);
    });

    test('a finished chip says a tap edits it, the chip being typed or '
        'edited that a tap finishes the edit, and a result says nothing', () {
      final localized = labels.localizeChips(chips, onChipTap: (_) {});

      expect(localized[0].tapSemanticLabel, l10n.calculatorChipTapToEdit);
      expect(localized[1].tapSemanticLabel, l10n.calculatorChipTapToFinish);
      expect(
        localized[1].tapSemanticLabel,
        isNot(equals(localized[0].tapSemanticLabel)),
      );
      expect(localized[2].tapSemanticLabel, isNull);
      expect(localized[3].tapSemanticLabel, isNull);
    });

    test('a bracket chip taps back too: a closed one says a tap edits it, '
        'the open one that a tap closes it (Section 7)', () {
      final tapped = <int>[];
      final localized = labels.localizeChips(const [
        CoreCalculatorChip(
          type: CoreCalculatorChipType.bracketClosed,
          value: '3×4',
        ),
        CoreCalculatorChip(
          type: CoreCalculatorChipType.bracketOpen,
          value: '3×',
        ),
      ], onChipTap: tapped.add);

      localized[0].onTap!();
      localized[1].onTap!();
      expect(tapped, [0, 1]);
      expect(localized[0].tapSemanticLabel, l10n.calculatorChipTapToEdit);
      expect(localized[1].tapSemanticLabel, l10n.calculatorChipTapToClose);
      expect(
        localized[1].tapSemanticLabel,
        isNot(equals(localized[0].tapSemanticLabel)),
      );
    });

    test('without a tap handler the chips keep their own taps and hints', () {
      final localized = labels.localizeChips(chips);

      expect(localized.map((chip) => chip.onTap), everyElement(isNull));
      expect(
        localized.map((chip) => chip.tapSemanticLabel),
        everyElement(isNull),
      );
    });
  });

  group('CalculatorLabelFormatter.localizeChips', () {
    test(
      'translates the label and carries every other field over as it is',
      () {
        final l10n = AppLocalizationsEn();
        final labels = CalculatorLabelFormatter(l10n);
        void onTap() {}
        void onLongPress() {}
        final chip = CoreCalculatorChip(
          key: const ValueKey('chip_width'),
          type: CoreCalculatorChipType.result,
          label: 'Width',
          value: '18ft 8in',
          factor: CoreIcons.cross,
          onTap: onTap,
          tapSemanticLabel: 'Edit the width',
          onLongPress: onLongPress,
          longPressSemanticLabel: 'Remove the width',
          semanticsLabel: 'Width 18 feet 8 inches',
          inert: true,
        );

        final localized = labels.localizeChips([chip]).single;

        expect(localized.label, l10n.calculatorKeyWidth);
        expect(localized.key, chip.key);
        expect(localized.type, chip.type);
        expect(localized.value, chip.value);
        expect(localized.factor, chip.factor);
        expect(localized.onTap, same(onTap));
        expect(localized.tapSemanticLabel, chip.tapSemanticLabel);
        expect(localized.onLongPress, same(onLongPress));
        expect(localized.longPressSemanticLabel, chip.longPressSemanticLabel);
        expect(localized.semanticsLabel, chip.semanticsLabel);
        expect(localized.inert, chip.inert);
      },
    );

    test('gives a bracket chip a worded screen-reader label, the open and '
        'the closed bracket apart, since the chip\'s own would read the same '
        'for both', () {
      final l10n = AppLocalizationsEn();
      final labels = CalculatorLabelFormatter(l10n);
      const open = CoreCalculatorChip(
        type: CoreCalculatorChipType.bracketOpen,
        value: '3×4',
      );
      const closed = CoreCalculatorChip(
        type: CoreCalculatorChipType.bracketClosed,
        value: '3×4',
      );

      final localized = labels.localizeChips([open, closed]);

      expect(
        localized[0].semanticsLabel,
        l10n.calculatorBracketOpenSemantics('3×4'),
      );
      expect(
        localized[1].semanticsLabel,
        l10n.calculatorBracketClosedSemantics('3×4'),
      );
      expect(
        localized[0].semanticsLabel,
        isNot(equals(localized[1].semanticsLabel)),
      );
    });

    test('a bracket led by an operator is read with it, as a value chip is, '
        'whichever of the four operators its factor draws', () {
      final l10n = AppLocalizationsEn();
      final labels = CalculatorLabelFormatter(l10n);
      const leads = {
        CoreIcons.addOperator: '+',
        CoreIcons.subtractOperator: '−',
        CoreIcons.multiplyOperator: '×',
        CoreIcons.divide: '÷',
      };

      for (final MapEntry(key: factor, value: symbol) in leads.entries) {
        final localized = labels.localizeChips([
          CoreCalculatorChip(
            type: CoreCalculatorChipType.bracketOpen,
            value: '3×4',
            factor: factor,
          ),
          CoreCalculatorChip(
            type: CoreCalculatorChipType.bracketClosed,
            value: '3×4',
            factor: factor,
          ),
        ]);

        expect(
          localized[0].semanticsLabel,
          '$symbol${l10n.calculatorBracketOpenSemantics('3×4')}',
          reason: 'open bracket after $symbol',
        );
        expect(
          localized[1].semanticsLabel,
          '$symbol${l10n.calculatorBracketClosedSemantics('3×4')}',
          reason: 'closed bracket after $symbol',
        );
      }
    });

    test('a bracket just opened, with nothing inside yet, is read with an '
        'empty inside rather than the word null', () {
      final l10n = AppLocalizationsEn();
      const open = CoreCalculatorChip(type: CoreCalculatorChipType.bracketOpen);

      final localized = CalculatorLabelFormatter(l10n).localizeChips([open]);

      expect(
        localized.single.semanticsLabel,
        l10n.calculatorBracketOpenSemantics(''),
      );
      expect(localized.single.semanticsLabel, isNot(contains('null')));
    });

    test('leaves a chip with no label unlabelled', () {
      final labels = CalculatorLabelFormatter(AppLocalizationsEn());
      const chip = CoreCalculatorChip(
        type: CoreCalculatorChipType.editable,
        value: '+(3×4)',
      );

      expect(labels.localizeChips([chip]).single.label, isNull);
    });
  });
  group('CalculatorLabelFormatter.historySessions', () {
    // the app's localizations delegates load the dates of each locale; a
    // test with no app loads them itself
    setUpAll(initializeDateFormatting);

    final l10n = AppLocalizationsEn();
    final labels = CalculatorLabelFormatter(l10n);
    const chips = [
      CoreCalculatorChip(
        label: 'Length',
        value: '12ft',
        type: CoreCalculatorChipType.editable,
      ),
      CoreCalculatorChip(
        label: 'Calc',
        value: '60ft²',
        type: CoreCalculatorChipType.result,
      ),
    ];
    final banked = DateTime.utc(2025, 12, 31, 12);

    test('a card banked today reads Today, and one banked on another day '
        'reads that day in the locale (Section 1.6)', () {
      final sessions = labels.historySessions([
        CalculatorHistoryCard(
          id: 'session-2',
          isToday: true,
          bankedAt: banked,
          chips: chips,
          resultText: '60ft²',
        ),
        CalculatorHistoryCard(
          id: 'session-1',
          isToday: false,
          bankedAt: banked,
          chips: chips,
          resultText: '5',
        ),
      ]);

      expect(
        [for (final session in sessions) session.id],
        ['session-2', 'session-1'],
      );
      expect(sessions.first.dateLabel, l10n.calculatorHistoryToday);
      expect(sessions.first.dateLabel, 'Today');
      expect(sessions.last.dateLabel, 'Dec 31, 2025');
      expect(sessions.first.value, '60ft²');
      expect(sessions.last.value, '5');
    });

    test('a day is written in the locale of the translations, and each '
        'locale keeps its own way of writing it', () {
      CoreHistorySessionData pastCard(AppLocalizationsEn l10n) =>
          CalculatorLabelFormatter(l10n).historySessions([
            CalculatorHistoryCard(
              id: 'session-1',
              isToday: false,
              bankedAt: banked,
              chips: chips,
              resultText: '5',
            ),
          ]).single;

      expect(pastCard(AppLocalizationsEn('de')).dateLabel, '31. Dez. 2025');
      expect(pastCard(AppLocalizationsEn()).dateLabel, 'Dec 31, 2025');
    });

    test('the same cards are labelled once per locale: a second build reads '
        'the labels it made, and another locale labels them anew', () {
      final cards = [
        CalculatorHistoryCard(
          id: 'session-1',
          isToday: false,
          bankedAt: banked,
          chips: chips,
          resultText: '5',
        ),
      ];
      final english = labels.historySessions(cards);

      expect(identical(labels.historySessions(cards), english), isTrue);
      final german = CalculatorLabelFormatter(
        AppLocalizationsEn('de'),
      ).historySessions(cards);
      expect(german.single.dateLabel, '31. Dez. 2025');
      expect(labels.historySessions(cards).single.dateLabel, 'Dec 31, 2025');
    });

    test('the chips of a card are read in the words of the locale, with no '
        'tap on them', () {
      final session = labels.historySessions([
        CalculatorHistoryCard(
          id: 'session-1',
          isToday: true,
          bankedAt: banked,
          chips: chips,
          resultText: '60ft²',
        ),
      ]).single;

      expect(
        [for (final chip in session.chipsList) chip.label],
        [l10n.calculatorKeyLength, l10n.calculatorResultCalc],
      );
      expect(
        [for (final chip in session.chipsList) chip.value],
        ['12ft', '60ft²'],
      );
      expect(
        [for (final chip in session.chipsList) chip.onTap],
        [isNull, isNull],
      );
    });

    test('a tape banked without a result has an empty value', () {
      final session = labels.historySessions([
        CalculatorHistoryCard(
          id: 'session-1',
          isToday: true,
          bankedAt: banked,
          chips: chips,
          resultText: null,
        ),
      ]).single;

      expect(session.value, '');
    });
  });
}
