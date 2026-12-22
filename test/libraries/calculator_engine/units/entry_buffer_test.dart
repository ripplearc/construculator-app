import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  EntryBuffer changed(EntryOutcome outcome) {
    if (outcome case EntryChanged(:final buffer)) return buffer;
    throw StateError('expected the buffer to change, got $outcome');
  }

  EntryBuffer type(String keys, [EntryBuffer start = const EntryBuffer()]) {
    var buffer = start;
    for (final key in keys.split('')) {
      buffer = changed(
        key == '/' ? buffer.typeFraction() : buffer.typeDigit(key),
      );
    }
    return buffer;
  }

  group('EntryBuffer', () {
    group('typing digits', () {
      test('CA-1236: a digit past 19,999,999.99 is refused as Too large', () {
        const tooLarge = EntryRefused(EntryRefusal.tooLarge);
        final edge = type('19999999');
        expect(edge.typeDigit('9'), tooLarge);
        expect(type('.99', edge).text, '19999999.99');
        expect(type('.99', edge).typeDigit('1'), tooLarge);
        expect(type('2000000').typeDigit('0'), tooLarge);
        final bottom = type('1/9999999');
        expect(bottom.typeDigit('9'), tooLarge);
        expect(type('1/19999999').typeDigit('9'), tooLarge);
        expect(type('1/19999999').text, '1/19999999');
        expect(type('1999999').typeDigit('9'), isA<EntryChanged>());
      });

      test('B6, R7: the sixteenth digit of one number is refused, every '
          'typed digit counted, the zeros that lead it included', () {
        const tooMany = EntryRefused(EntryRefusal.tooManyDigits);
        final fifteen = type('9999999.99999999');
        expect(fifteen.text, '9999999.99999999');
        expect(fifteen.typeDigit('9'), tooMany);
        expect(type('1.00000000000000').typeDigit('0'), tooMany);
        expect(type('1.00000000000000').typeDigit('1'), tooMany);
        expect(type('0.00000000000001').typeDigit('2'), tooMany);
        expect(type('007.000000000000').text, '007.000000000000');
        expect(type('007.000000000000').typeDigit('1'), tooMany);
        expect(type('1.0000000000000').typeDigit('1'), isA<EntryChanged>());
        expect(type('0.0000000000000').typeDigit('1'), isA<EntryChanged>());
      });

      test('R7: the 0 the tape writes for a leading point was not typed and '
          'does not count, before or after a backspace', () {
        const tooMany = EntryRefused(EntryRefusal.tooManyDigits);
        expect(type('.000000000000001').text, '0.000000000000001');
        expect(type('.000000000000001').typeDigit('1'), tooMany);
        expect(type('.00000000000000').typeDigit('1'), isA<EntryChanged>());
        final left = changed(type('.').backspace());
        expect(left.text, '0');
        expect(
          type('.00000000000000', left).typeDigit('1'),
          isA<EntryChanged>(),
        );
        expect(type('.000000000000001', left).typeDigit('1'), tooMany);
      });

      test('fills the open number and echoes it', () {
        final buffer = type('22');
        expect(buffer, const EntryBuffer([Token(digits: '22')]));
        expect(buffer.text, '22');
        expect(buffer.isOpen, isTrue);
        expect(buffer.isComplete, isFalse);
      });

      test('a leading point reads 0.', () {
        expect(type('.5').text, '0.5');
      });

      test('the tokens of a changed buffer cannot be altered from outside', () {
        final buffer = type('5');
        expect(
          () => buffer.tokens.add(const Token(digits: '9')),
          throwsUnsupportedError,
        );
        expect(buffer.text, '5');
      });

      test('a second point is refused', () {
        expect(
          type('30.4').typeDigit('.'),
          const EntryRefused(EntryRefusal.secondDecimalPoint),
        );
      });

      test('a digit after a finished token starts the next token', () {
        final width = changed(type('18').closeWith(Unit.foot));
        final compound = type('8', width);
        expect(compound.text, '18ft 8');
        expect(compound.tokens.length, 2);
      });

      test('a digit after a raised token starts a new token too', () {
        const cubic = EntryBuffer([
          Token(digits: '2511', unit: Unit.foot, power: 3),
        ]);
        expect(type('45', cubic).text, '2511ft³ 45');
      });
    });

    group('fractions', () {
      test('[/] splits the open number and digits fill the denominator', () {
        final buffer = type('7/16');
        expect(
          buffer,
          const EntryBuffer([Token(digits: '7', denominator: '16')]),
        );
        expect(buffer.text, '7/16');
      });

      test('reads 1ft 1/16in the way walkthrough 14.4 types it', () {
        final feet = changed(type('1').closeWith(Unit.foot));
        final inches = changed(type('1/16', feet).closeWith(Unit.inch));
        expect(inches.text, '1ft 1/16in');
        expect(inches.isComplete, isTrue);
      });

      test('[/] with nothing typed needs a numerator', () {
        expect(
          const EntryBuffer().typeFraction(),
          const EntryRefused(EntryRefusal.fractionNeedsNumerator),
        );
        expect(
          changed(type('18').closeWith(Unit.foot)).typeFraction(),
          const EntryRefused(EntryRefusal.fractionNeedsNumerator),
        );
      });

      test('[/] a second time must finish the fraction first', () {
        expect(
          type('7/').typeFraction(),
          const EntryRefused(EntryRefusal.fractionAlreadyOpen),
        );
      });

      test('[/] on a finished fraction wants the unit key (CA-1234)', () {
        expect(
          type('7/16').typeFraction(),
          const EntryRefused(EntryRefusal.fractionNeedsUnit),
        );
      });

      test('a decimal cannot take a fraction', () {
        expect(
          type('7.5').typeFraction(),
          const EntryRefused(EntryRefusal.decimalCannotTakeFraction),
        );
      });

      test('a point cannot go into a denominator', () {
        expect(
          type('7/1').typeDigit('.'),
          const EntryRefused(EntryRefusal.decimalInDenominator),
        );
      });
    });

    group('closing with a unit', () {
      test('closes the open number', () {
        final buffer = changed(type('22').closeWith(Unit.foot));
        expect(
          buffer,
          const EntryBuffer([Token(digits: '22', unit: Unit.foot)]),
        );
        expect(buffer.text, '22ft');
        expect(buffer.isComplete, isTrue);
      });

      test('inches after feet make a compound, 18ft 8in', () {
        final feet = changed(type('18').closeWith(Unit.foot));
        final compound = changed(type('8', feet).closeWith(Unit.inch));
        expect(compound.text, '18ft 8in');
      });

      test(
        'a carry that would push the part above '
        'the limit is refused as Too large, and the buffer stays as typed',
        () {
          const tooLarge = EntryRefused(EntryRefusal.tooLarge);
          final atTheLimit = changed(type('19999999').closeWith(Unit.foot));
          expect(type('12', atTheLimit).closeWith(Unit.inch), tooLarge);
          expect(type('24', atTheLimit).closeWith(Unit.inch), tooLarge);
          expect(
            type('11', atTheLimit).closeWith(Unit.inch),
            isA<EntryChanged>(),
          );
          expect(
            changed(type('11', atTheLimit).closeWith(Unit.inch)).text,
            '19999999ft 11in',
          );
          final oneBelow = changed(type('19999998').closeWith(Unit.foot));
          expect(
            type('12', oneBelow).closeWith(Unit.inch),
            isA<EntryCarried>().having(
              (c) => c.buffer.text,
              'text',
              '19999999ft 0in',
            ),
          );
          expect(
            type('23', oneBelow).closeWith(Unit.inch),
            isA<EntryCarried>(),
          );
          expect(type('24', oneBelow).closeWith(Unit.inch), tooLarge);
          final metres = changed(type('19999999').closeWith(Unit.metre));
          expect(type('100', metres).closeWith(Unit.centimetre), tooLarge);
          expect(
            type('99', metres).closeWith(Unit.centimetre),
            isA<EntryChanged>(),
          );
          final twoLevels = changed(
            type(
              '99',
              changed(type('19999999').closeWith(Unit.metre)),
            ).closeWith(Unit.centimetre),
          );
          expect(type('10', twoLevels).closeWith(Unit.millimetre), tooLarge);
          final afterYards = changed(
            type(
              '19999999',
              changed(type('1.5').closeWith(Unit.yard)),
            ).closeWith(Unit.foot),
          );
          expect(type('12', afterYards).closeWith(Unit.inch), tooLarge);
          final afterMetres = changed(
            type(
              '19999999',
              changed(type('1.5').closeWith(Unit.metre)),
            ).closeWith(Unit.centimetre),
          );
          expect(type('10', afterMetres).closeWith(Unit.millimetre), tooLarge);
        },
      );

      test('the Read-as pill keeps the mark of a '
          'number that started with a point, so its 0 stays uncounted', () {
        const tooMany = EntryRefused(EntryRefusal.tooManyDigits);
        const pilled = EntryBuffer([
          Token(
            digits: '0.5',
            unit: Unit.inch,
            typedAs: '0.5',
            startedWithPoint: true,
          ),
        ]);
        final fourteenMore = type('1' * 14, pilled);
        expect(fourteenMore.text, '0.5${'1' * 14}');
        expect(fourteenMore.typeDigit('1'), tooMany);
        const typedZero = EntryBuffer([
          Token(digits: '0.5', unit: Unit.inch, typedAs: '0.5'),
        ]);
        expect(type('1' * 13, typedZero).typeDigit('1'), tooMany);
        const ratio = EntryBuffer([
          Token(digits: '65.', typedAs: '0.65', startedWithPoint: true),
        ]);
        expect(
          type('1' * 13, ratio).typeDigit('1'),
          tooMany,
          reason: 'a slope ratio shows no 0 the tape wrote',
        );
      });

      test('centimetres after metres make a compound, 1m 20cm', () {
        final metres = changed(type('1').closeWith(Unit.metre));
        expect(
          changed(type('20', metres).closeWith(Unit.centimetre)).text,
          '1m 20cm',
        );
      });

      test('a part typed after whole feet or metres belongs to the compound: '
          'any key but the one that steps down is refused (Section 6; '
          'decision tree row 101)', () {
        const refused = EntryRefused(EntryRefusal.compoundPartNeedsItsUnit);
        final feet = changed(type('18').closeWith(Unit.foot));
        expect(type('8', feet).closeWith(Unit.centimetre), refused);
        expect(type('8', feet).closeWith(Unit.yard), refused);
        expect(type('8', feet).closeWith(Unit.foot), refused);
        expect(type('8', feet).closeWith(Unit.pound), refused);
        expect(type('8', feet).closeWith(Unit.millimetre), refused);
        expect(changed(type('8', feet).closeWith(Unit.inch)).text, '18ft 8in');
        final metres = changed(type('1').closeWith(Unit.metre));
        expect(type('20', metres).closeWith(Unit.inch), refused);
        expect(type('20', metres).closeWith(Unit.metre), refused);
        expect(
          changed(type('20', metres).closeWith(Unit.centimetre)).text,
          '1m 20cm',
        );
        final inches = changed(type('7').closeWith(Unit.inch));
        expect(type('8', inches).closeWith(Unit.foot), isA<EntrySplit>());
      });

      test('the part being typed names the unit it waits for, and whether = '
          'closes it: an inch part under a foot does, one of a foot or more '
          'and a metric part do not (rule 4.5; decision tree rows 77, 79, '
          '101; CA-1548)', () {
        final feet = changed(type('12').closeWith(Unit.foot));
        expect(type('5', feet).openPartUnit, Unit.inch);
        expect(type('5', feet).openInchPartFitsAFoot, isTrue);
        expect(type('55', feet).openPartUnit, Unit.inch);
        expect(type('55', feet).openInchPartFitsAFoot, isFalse);
        expect(type('12', feet).openInchPartFitsAFoot, isFalse);
        final yards = changed(type('3').closeWith(Unit.yard));
        expect(type('2', yards).openPartUnit, Unit.foot);
        final metres = changed(type('1').closeWith(Unit.metre));
        expect(type('5', metres).openPartUnit, Unit.centimetre);
        expect(type('5', metres).openInchPartFitsAFoot, isFalse);
        final centimetres = changed(
          type('5', metres).closeWith(Unit.centimetre),
        );
        expect(type('3', centimetres).openPartUnit, Unit.millimetre);
        expect(type('12').openPartUnit, isNull);
        expect(feet.openPartUnit, isNull);
        expect(
          changed(type('5', feet).closeWith(Unit.inch)).openPartUnit,
          isNull,
        );
        expect(changed(type('1', feet).typeFraction()).openPartUnit, isNull);
        final inches = changed(type('7').closeWith(Unit.inch));
        expect(type('8', inches).openPartUnit, isNull);
        const squareFeet = EntryBuffer([
          Token(digits: '180', unit: Unit.foot, power: 2),
        ]);
        expect(type('5', squareFeet).openPartUnit, isNull);
        expect(type('5').openInchPartFitsAFoot, isFalse);
        final decimalFeet = changed(type('12.5').closeWith(Unit.foot));
        expect(type('55', decimalFeet).openInchPartFitsAFoot, isFalse);
        expect(type('12', decimalFeet).openInchPartFitsAFoot, isFalse);
        expect(type('11.5', decimalFeet).openInchPartFitsAFoot, isTrue);
      });

      test('a unit that cannot continue a value that takes no part starts a '
          'new value', () {
        final pounds = changed(type('5').closeWith(Unit.pound));
        expect(
          type('8', pounds).closeWith(Unit.centimetre),
          EntrySplit(
            finished: pounds,
            started: const EntryBuffer([
              Token(digits: '8', unit: Unit.centimetre),
            ]),
          ),
        );
        expect(type('8', pounds).closeWith(Unit.yard), isA<EntrySplit>());
        expect(type('8', pounds).closeWith(Unit.foot), isA<EntrySplit>());
        final split = type('8', pounds).closeWith(Unit.kilogram) as EntrySplit;
        expect(
          () => split.finished.tokens.add(const Token(digits: '9')),
          throwsUnsupportedError,
        );
        expect(
          () => split.started.tokens.add(const Token(digits: '9')),
          throwsUnsupportedError,
        );
      });

      test('a ton accepted from the strip keeps the space the chip wrote, '
          'and a typed ton has none (Section 1.2)', () {
        const accepted = EntryBuffer([
          Token(digits: '2.5', unit: Unit.ton, unitAfterSpace: true),
        ]);
        expect(accepted.text, '2.5 ton');
        expect(changed(type('2.5').closeWith(Unit.ton)).text, '2.5ton');
        final reopened = changed(accepted.backspace());
        expect(reopened.text, '2.5');
        expect(
          changed(reopened.closeWith(Unit.ton)).text,
          '2.5ton',
          reason: 'the Tons key pressed on the number writes it the typed way',
        );
      });

      test('a zero whole part is written as the strip writes it: 0in 1/2 '
          'reads 0-1/2in, as 0ft 0-7/16in accepted from the strip does '
          '(walkthrough 21.2, step 18)', () {
        final zeroInches = changed(type('0').closeWith(Unit.inch));
        expect(
          changed(type('1/2', zeroInches).closeWith(Unit.inch)).text,
          '0-1/2in',
        );
        final feetAndZero = changed(
          type(
            '0',
            changed(type('5').closeWith(Unit.foot)),
          ).closeWith(Unit.inch),
        );
        expect(
          changed(type('1/2', feetAndZero).closeWith(Unit.inch)).text,
          '5ft 0-1/2in',
        );
        expect(zeroInches.text, '0in');
      });

      test('only [Inch] closes a fraction after whole inches as inches', () {
        final half = type('1/2', changed(type('7').closeWith(Unit.inch)));
        expect(
          half.closeWith(Unit.foot),
          const EntrySplit(
            finished: EntryBuffer([Token(digits: '7', unit: Unit.inch)]),
            started: EntryBuffer([
              Token(digits: '1', denominator: '2', unit: Unit.foot),
            ]),
          ),
        );
      });

      test('a fraction closed as inches after whole inches reads 7-1/2in', () {
        final inches = changed(type('7').closeWith(Unit.inch));
        final half = type('1/2', inches);
        expect(half.text, '7in 1/2');
        expect(changed(half.closeWith(Unit.inch)).text, '7-1/2in');
        final feet = changed(type('5').closeWith(Unit.foot));
        expect(
          changed(type('1/2', feet).closeWith(Unit.inch)).text,
          '5ft 1/2in',
        );
        final decimal = changed(type('7.5').closeWith(Unit.inch));
        expect(type('1/2', decimal).closeWith(Unit.inch), isA<EntrySplit>());
      });

      test('a part as large as the unit above it is carried up (CA-1234)', () {
        final feet = changed(type('18').closeWith(Unit.foot));
        expect(
          type('13', feet).closeWith(Unit.inch),
          const EntryCarried(
            EntryBuffer([
              Token(digits: '19', unit: Unit.foot),
              Token(digits: '1', unit: Unit.inch),
            ]),
          ),
        );
        String carried(EntryOutcome outcome) =>
            (outcome as EntryCarried).buffer.text;
        expect(carried(type('12', feet).closeWith(Unit.inch)), '19ft 0in');
        expect(carried(type('30', feet).closeWith(Unit.inch)), '20ft 6in');
        final metres = changed(type('1').closeWith(Unit.metre));
        expect(
          carried(type('100', metres).closeWith(Unit.centimetre)),
          '2m 0cm',
        );
        expect(
          carried(type('1000', metres).closeWith(Unit.millimetre)),
          '2m 0mm',
        );
        final yards = changed(type('2').closeWith(Unit.yard));
        expect(carried(type('3', yards).closeWith(Unit.foot)), '3yd 0ft');
      });

      test('the carry runs on up the ladder (CA-1234)', () {
        String carried(EntryOutcome outcome) =>
            (outcome as EntryCarried).buffer.text;
        final metres = changed(type('1').closeWith(Unit.metre));
        final centimetres = changed(
          type('95', metres).closeWith(Unit.centimetre),
        );
        expect(
          carried(type('100', centimetres).closeWith(Unit.millimetre)),
          '2m 5cm 0mm',
        );
        final yards = changed(type('2').closeWith(Unit.yard));
        final feet = changed(type('2', yards).closeWith(Unit.foot));
        expect(carried(type('24', feet).closeWith(Unit.inch)), '3yd 1ft 0in');
        expect(carried(type('13', feet).closeWith(Unit.inch)), '3yd 0ft 1in');
        final oneFoot = changed(type('1', yards).closeWith(Unit.foot));
        expect(
          carried(type('13', oneFoot).closeWith(Unit.inch)),
          '2yd 2ft 1in',
        );
      });

      test('a decimal part is carried on its whole inches', () {
        final feet = changed(type('18').closeWith(Unit.foot));
        String carried(EntryOutcome outcome) =>
            (outcome as EntryCarried).buffer.text;
        expect(carried(type('13.5', feet).closeWith(Unit.inch)), '19ft 1.5in');
        expect(
          carried(type('25.25', feet).closeWith(Unit.inch)),
          '20ft 1.25in',
        );
        expect(carried(type('12.', feet).closeWith(Unit.inch)), '19ft 0.in');
        expect(
          changed(type('11.9', feet).closeWith(Unit.inch)).text,
          '18ft 11.9in',
        );
        final metres = changed(type('1').closeWith(Unit.metre));
        expect(
          carried(type('100.5', metres).closeWith(Unit.centimetre)),
          '2m 0.5cm',
        );
      });

      test(
        'a smaller part, a fraction or a decimal above it is not carried',
        () {
          final feet = changed(type('18').closeWith(Unit.foot));
          expect(
            changed(type('11', feet).closeWith(Unit.inch)).text,
            '18ft 11in',
          );
          expect(
            changed(type('13/2', feet).closeWith(Unit.inch)).text,
            '18ft 13/2in',
          );
          final fractionFeet = changed(type('3/4').closeWith(Unit.foot));
          expect(
            changed(type('13', fractionFeet).closeWith(Unit.inch)).text,
            '3/4ft 13in',
          );
          final decimalFeet = changed(type('18.5').closeWith(Unit.foot));
          expect(
            changed(type('13', decimalFeet).closeWith(Unit.inch)).text,
            '18.5ft 13in',
          );
        },
      );

      test('a compound never crosses systems, even stepping down', () {
        const refused = EntryRefused(EntryRefusal.compoundPartNeedsItsUnit);
        final feet = changed(type('18').closeWith(Unit.foot));
        expect(type('8', feet).closeWith(Unit.millimetre), refused);
        final metres = changed(type('1').closeWith(Unit.metre));
        expect(type('20', metres).closeWith(Unit.inch), refused);
      });

      test('endsWithOpenInchPart names a plain number typed after feet and '
          'nothing else', () {
        final feet = changed(type('12').closeWith(Unit.foot));
        expect(type('5', feet).endsWithOpenInchPart, isTrue);
        expect(type('5.5', feet).endsWithOpenInchPart, isTrue);
        expect(feet.endsWithOpenInchPart, isFalse);
        expect(
          changed(type('5', feet).closeWith(Unit.inch)).endsWithOpenInchPart,
          isFalse,
        );
        expect(type('5/', feet).endsWithOpenInchPart, isFalse);
        expect(type('5').endsWithOpenInchPart, isFalse);
        final metres = changed(type('1').closeWith(Unit.metre));
        expect(type('20', metres).endsWithOpenInchPart, isFalse);
        final inches = changed(type('7').closeWith(Unit.inch));
        expect(type('1', inches).endsWithOpenInchPart, isFalse);
      });

      test('endsWithClosedInchFraction names a fraction the Inch key closed '
          'and not one the tape closed by itself', () {
        expect(
          changed(type('3/4').closeWith(Unit.inch)).endsWithClosedInchFraction,
          isTrue,
        );
        expect(
          changed(type('3').closeWith(Unit.inch)).endsWithClosedInchFraction,
          isFalse,
        );
        expect(type('3/4').endsWithClosedInchFraction, isFalse);
        final inches = changed(type('7').closeWith(Unit.inch));
        final mixed = changed(type('1/2', inches).closeWith(Unit.inch));
        expect(mixed.endsWithClosedInchFraction, isTrue);
        const closedByItself = EntryBuffer([
          Token(digits: '7', unit: Unit.inch),
          Token(digits: '1', denominator: '2', unit: Unit.inch, typedAs: '1/2'),
        ]);
        expect(
          closedByItself.endsWithClosedInchFraction,
          isFalse,
          reason: 'a fraction the tape closed by itself still takes digits',
        );
      });

      test('a cubic value never becomes a ft-in compound', () {
        const cubic = EntryBuffer([
          Token(digits: '2511', unit: Unit.foot, power: 3),
        ]);
        expect(
          type('45', cubic).closeWith(Unit.inch),
          const EntrySplit(
            finished: cubic,
            started: EntryBuffer([Token(digits: '45', unit: Unit.inch)]),
          ),
        );
      });

      test(
        'while re-editing a tapped chip the same press is refused in place',
        () {
          final feet = changed(type('18').closeWith(Unit.foot));
          expect(
            type('8', feet).closeWith(Unit.centimetre, editing: true),
            const EntryRefused(EntryRefusal.cannotAppendUnit),
          );
        },
      );

      test('a key that takes lengths refuses a weight unit', () {
        expect(
          type('5').closeWith(Unit.pound, holdsLengthOnly: true),
          const EntryRefused(EntryRefusal.needsLength),
        );
        expect(type('5').closeWith(Unit.pound), isA<EntryChanged>());
      });

      test('while re-editing, Width 18ft 8 [Lbs] needs a length', () {
        final feet = changed(type('18').closeWith(Unit.foot));
        expect(
          type(
            '8',
            feet,
          ).closeWith(Unit.pound, editing: true, holdsLengthOnly: true),
          const EntryRefused(EntryRefusal.tailNeedsLength),
        );
      });

      test(
        'on fresh entry too, Width 18ft 8 [Lbs] needs a length (CA-1234)',
        () {
          final feet = changed(type('18').closeWith(Unit.foot));
          final tail = type('8', feet);
          expect(
            tail.closeWith(Unit.pound, holdsLengthOnly: true),
            const EntryRefused(EntryRefusal.tailNeedsLength),
          );
          expect(
            changed(tail.closeWith(Unit.inch, holdsLengthOnly: true)).text,
            '18ft 8in',
          );
          expect(
            tail.closeWith(Unit.foot, holdsLengthOnly: true),
            const EntryRefused(EntryRefusal.compoundPartNeedsItsUnit),
          );
        },
      );

      test(
        'a fraction right after whole inches joins the compound (CA-1235)',
        () {
          final inches = changed(
            type(
              '7',
              changed(type('5').closeWith(Unit.foot)),
            ).closeWith(Unit.inch),
          );
          final half = type('1/2', inches);
          expect(half.endsWithFractionAfterWholeInches, isTrue);
          expect(half.endsWithUnitlessFraction, isTrue);
          expect(changed(half.closeWith(Unit.inch)).text, '5ft 7-1/2in');
          for (final before in [
            changed(type('5').closeWith(Unit.foot)),
            changed(type('7.5').closeWith(Unit.inch)),
            changed(type('7/16').closeWith(Unit.inch)),
            const EntryBuffer(),
          ]) {
            final fraction = type('1/2', before);
            expect(
              fraction.endsWithFractionAfterWholeInches,
              isFalse,
              reason: before.text,
            );
            expect(
              fraction.endsWithUnitlessFraction,
              isTrue,
              reason: before.text,
            );
          }
          expect(type('1/').endsWithUnitlessFraction, isFalse);
          expect(
            changed(type('1/2').closeWith(Unit.inch)).endsWithUnitlessFraction,
            isFalse,
          );
        },
      );

      test('a zero under the line is refused as it is typed (CA-1233)', () {
        expect(
          type('7/').typeDigit('0'),
          const EntryRefused(EntryRefusal.zeroDenominator),
        );
        for (final denominator in ['10', '16', '20', '100']) {
          expect(type('7/$denominator').text, '7/$denominator');
        }
      });

      test('a fraction over zero closes but is never complete', () {
        const overZero = EntryBuffer([Token(digits: '7', denominator: '0')]);
        final buffer = changed(overZero.closeWith(Unit.inch));
        expect(buffer.text, '7/0in');
        expect(buffer.isOpen, isFalse);
        expect(buffer.isComplete, isFalse);
      });

      test('a unit before the denominator must finish the fraction', () {
        expect(
          type('7/').closeWith(Unit.inch),
          const EntryRefused(EntryRefusal.finishTheFraction),
        );
      });

      test('a unit with no open number is not the buffer to close', () {
        expect(
          const EntryBuffer().closeWith(Unit.foot),
          const EntryRefused(EntryRefusal.nothingOpen),
        );
        expect(
          changed(type('22').closeWith(Unit.foot)).closeWith(Unit.inch),
          const EntryRefused(EntryRefusal.nothingOpen),
        );
      });
    });

    group('degrees, minutes and seconds (CA-1070)', () {
      EntryBuffer typeAngle(
        String keys, [
        EntryBuffer start = const EntryBuffer(),
      ]) {
        var buffer = start;
        for (final key in keys.split('')) {
          buffer = changed(
            key == ':'
                ? buffer.closeDegreesMinutesSeconds()
                : buffer.typeDigit(key, readsAngles: true),
          );
        }
        return buffer;
      }

      test('a second point re-reads the number as degrees and minutes, and '
          'the digits go on into the seconds (S85)', () {
        expect(typeAngle('23.16').text, '23.16');
        final promoted = typeAngle('23.16.');
        expect(promoted.text, '23°16\'00"');
        expect(promoted.isDegreesMinutesSeconds, isTrue);
        expect(promoted.tokens.single.minutes, '16');
        expect(promoted.tokens.single.seconds, '');
        expect(typeAngle('23.16.45').text, '23°16\'45"');
        expect(
          typeAngle('23.16.45').tokens.single.value,
          23 + 16 / 60 + 45 / 3600,
        );
      });

      test('a second point is refused where the number cannot be an angle', () {
        expect(
          type('30.4').typeDigit('.', readsAngles: false),
          const EntryRefused(EntryRefusal.secondDecimalPoint),
        );
        final compound = changed(type('18').closeWith(Unit.foot));
        expect(
          type('8.5', compound).typeDigit('.', readsAngles: true),
          const EntryRefused(EntryRefusal.secondDecimalPoint),
        );
      });

      test('rule 4.10 (CA-1372): the point that would close minutes of 60 or '
          'more is refused, and nothing carries into the degrees; a third '
          'decimal under 60 is refused as minutes with a third digit (R2, '
          'F6)', () {
        final decimal = typeAngle('30.89');
        expect(
          decimal.typeDigit('.', readsAngles: true),
          const EntryRefused(EntryRefusal.partOfSixtyOrMore),
        );
        expect(
          decimal.closeDegreesMinutesSeconds(),
          const EntryRefused(EntryRefusal.partOfSixtyOrMore),
        );
        expect(
          typeAngle('30.600').typeDigit('.', readsAngles: true),
          const EntryRefused(EntryRefusal.partOfSixtyOrMore),
          reason: 'R1 (F4): closing minutes of 60 or more says so first',
        );
        expect(
          typeAngle('30.059').typeDigit('.', readsAngles: true),
          const EntryRefused(EntryRefusal.minutesHaveAThirdDigit),
        );
        expect(
          typeAngle('30.059').closeDegreesMinutesSeconds(),
          const EntryRefused(EntryRefusal.minutesHaveAThirdDigit),
        );
        expect(
          typeAngle('30.060').typeDigit('.', readsAngles: true),
          const EntryRefused(EntryRefusal.minutesHaveAThirdDigit),
          reason:
              'R3: a leading 0 is a minute digit, so 060 is 06 and a '
              'third digit (rule 4.10)',
        );
        expect(
          typeAngle('30.0590').closeDegreesMinutesSeconds(),
          const EntryRefused(EntryRefusal.minutesHaveAThirdDigit),
        );
        expect(
          typeAngle('30.600').typeDigit('.', readsAngles: true),
          const EntryRefused(EntryRefusal.partOfSixtyOrMore),
        );
        expect(
          typeAngle('30.59.').tokens.single,
          const Token(
            digits: '30',
            minutes: '59',
            seconds: '',
            typedAs: '30.59',
          ),
        );
      });

      test('rule 4.10 (CA-1372): the digit that would make the minutes or '
          'the seconds 60 or more is refused at the key, and so is a third '
          'digit (decision tree rows 172 to 174, 177, 370)', () {
        expect(
          typeAngle('38:7').typeDigit('5'),
          const EntryRefused(EntryRefusal.partOfSixtyOrMore),
          reason: '38 [D:M:S] 7 then 5: the chip stays 38°7′',
        );
        expect(
          typeAngle('12:9').typeDigit('9'),
          const EntryRefused(EntryRefusal.partOfSixtyOrMore),
        );
        expect(typeAngle('12:59').text, '12°59\'00"');
        expect(
          typeAngle('38:59').typeDigit('0'),
          const EntryRefused(EntryRefusal.minutesHaveTwoDigits),
        );
        expect(
          typeAngle('30:5:12').typeDigit('3'),
          const EntryRefused(EntryRefusal.secondsHaveTwoDigits),
        );
        expect(
          typeAngle('38:30:6').typeDigit('0'),
          const EntryRefused(EntryRefusal.partOfSixtyOrMore),
        );
        expect(typeAngle('38:30:59').text, '38°30\'59"');
        expect(typeAngle('38:0:0').text, '38°00\'0"');
        expect(typeAngle('0:00:00').sealed.text, '0°00\'00"');
      });

      test('a trailing point re-reads as whole degrees with no minutes', () {
        expect(typeAngle('8..').text, '8°00\'00"');
        expect(typeAngle('8..').tokens.single.value, 8);
      });

      test('the D:M:S key closes one segment per press (walkthrough 16.3)', () {
        expect(typeAngle('38:').text, '38°');
        expect(typeAngle('38:30').text, '38°30\'00"');
        expect(typeAngle('38:30:').text, '38°30\'00"');
        expect(typeAngle('38:30:45').text, '38°30\'45"');
        expect(typeAngle('38:30:45').tokens.single.value, 38.5125);
      });

      test('the D:M:S key on a decimal closes the minutes, and on a trailing '
          'point leaves them open', () {
        expect(typeAngle('38.3:').text, '38°03\'00"');
        expect(typeAngle('38.3:').tokens.single.seconds, '');
        expect(typeAngle('38.:').text, '38°');
        expect(typeAngle('38.:').tokens.single.minutes, '');
      });

      test('a fourth segment is refused without eating the third (S90), and '
          'so is a third point: an angle has three parts (rule 4.10, '
          'decision tree row 176; CA-1372)', () {
        final full = typeAngle('38:30:45');
        expect(
          full.closeDegreesMinutesSeconds(),
          const EntryRefused(EntryRefusal.angleHasThreeParts),
        );
        expect(
          full.typeDigit('.', readsAngles: true),
          const EntryRefused(EntryRefusal.angleHasThreeParts),
        );
        final open = typeAngle('38:30:');
        expect(
          open.closeDegreesMinutesSeconds(),
          const EntryRefused(EntryRefusal.angleHasThreeParts),
        );
      });

      test('the padding is the seal (S113): closed minutes read two digits, '
          'open ones do not, seconds never', () {
        expect(typeAngle('38:5').text, '38°5\'00"');
        expect(typeAngle('38:59').text, '38°59\'00"');
        expect(typeAngle('38:5:').text, '38°05\'00"');
        expect(typeAngle('38:5:9').text, '38°05\'9"');
      });

      test('an open seconds field shows exactly what was typed, a single '
          'digit unpadded', () {
        expect(typeAngle('38:30:5').text, '38°30\'5"');
        expect(typeAngle('0:0:1').text, '0°00\'1"');
      });

      test('rule 4.16: an entry read off the formatter is written as given: '
          'the minus stays in front of the whole angle and two-digit seconds '
          'stay two digits', () {
        EntryBuffer filed(String degrees, String minutes, String seconds) =>
            EntryBuffer(
              List.unmodifiable([
                Token(digits: degrees, minutes: minutes, seconds: seconds),
              ]),
            );
        expect(filed('-11', '32', '13').text, '-11°32\'13"');
        expect(filed('-0', '00', '04').text, '-0°00\'04"');
        expect(filed('-30', '30', '15').text, '-30°30\'15"');
        expect(filed('-1', '00', '02').text, '-1°00\'02"');
        expect(filed('38', '30', '04').text, '38°30\'04"');
        expect(
          filed('-11', '32', '13').tokens.single.value,
          closeTo(-11.53694, 1e-5),
        );
      });

      group('the seal (rule 4.10: a key that leaves the chip closes the '
          'open field)', () {
        test('an open minutes field closes with its padding, and the '
            'seconds read 00', () {
          final sealed = typeAngle('38:15').sealed;
          expect(sealed.text, '38°15\'00"');
          expect(
            sealed.tokens.single,
            const Token(
              digits: '38',
              minutes: '15',
              seconds: '',
              padsSeconds: true,
            ),
          );
          expect(typeAngle('38:5').sealed.text, '38°05\'00"');
          expect(typeAngle('38:').sealed.text, '38°00\'00"');
        });

        test('typed seconds pad to two digits', () {
          expect(typeAngle('38:5:9').sealed.text, '38°05\'09"');
          expect(typeAngle('38:30:59').sealed.text, '38°30\'59"');
          expect(typeAngle('0:0:0').sealed.text, '0°00\'00"');
        });

        test('a one-digit seconds field pads to two at the seal', () {
          expect(typeAngle('0:1:1').sealed.text, '0°01\'01"');
        });

        test('whole degrees alone seal to three fields: 38 [D:M:S] is '
            '38°00\'00"', () {
          final sealed = typeAngle('38:').sealed;
          expect(sealed.text, '38°00\'00"');
          expect(sealed.tokens.single.value, 38);
        });

        test('the seal writes no padding into the token: the minutes and '
            'the seconds keep what was typed, none included, and the text '
            'pads them (CA-1585; Section 6)', () {
          expect(
            typeAngle('38:').sealed.tokens.single,
            const Token(
              digits: '38',
              minutes: '',
              seconds: '',
              padsSeconds: true,
            ),
          );
          expect(
            typeAngle('38:5:9').sealed.tokens.single,
            const Token(
              digits: '38',
              minutes: '5',
              seconds: '9',
              padsSeconds: true,
            ),
          );
          expect(typeAngle('38:5:9').sealed.text, '38°05\'09"');
        });

        test('two typed digits need no padding, so the seal returns the '
            'buffer itself, a 0 included (CA-1585)', () {
          for (final keys in ['38:30:05', '38:30:00', '38:30:45']) {
            final typed = typeAngle(keys);
            expect(identical(typed.sealed, typed), isTrue, reason: keys);
            expect(identical(typed.reopened, typed), isTrue, reason: keys);
          }
        });

        test('reopened, the seconds read as typed: 05 and 00 keep their '
            'zeros and refuse a third digit, 5 and 0 take a second one '
            '(CA-1585; Section 6; rule 4.10)', () {
          for (final (keys, reopened) in const [
            ('38:30:05', '38°30\'05"'),
            ('38:30:00', '38°30\'00"'),
          ]) {
            final buffer = typeAngle(keys).sealed.reopened;
            expect(buffer.text, reopened);
            expect(
              buffer.typeDigit('3'),
              const EntryRefused(EntryRefusal.secondsHaveTwoDigits),
              reason: keys,
            );
          }
          for (final (keys, reopened, next) in const [
            ('38:30:5', '38°30\'5"', '38°30\'53"'),
            ('38:30:0', '38°30\'0"', '38°30\'03"'),
            ('38:30:', '38°30\'00"', '38°30\'3"'),
          ]) {
            final buffer = typeAngle(keys).sealed.reopened;
            expect(buffer, isNot(typeAngle(keys).sealed));
            expect(buffer.text, reopened);
            expect(changed(buffer.typeDigit('3')).text, next, reason: keys);
          }
          expect(type('38').reopened, type('38'));
          expect(const EntryBuffer().reopened, const EntryBuffer());
        });

        test('a digit on seconds a key closed is the third one, since the '
            'padding fills the field: 38°30\'05" then 3 is refused (rule '
            '4.10)', () {
          for (final keys in ['38:30:5', '38:30:', '38:']) {
            expect(
              typeAngle(keys).sealed.typeDigit('3'),
              const EntryRefused(EntryRefusal.secondsHaveTwoDigits),
              reason: keys,
            );
          }
        });

        test('the value and the way back are what they were', () {
          final sealed = typeAngle('45.2.').sealed;
          expect(sealed.tokens.single.value, 45 + 2 / 60);
          expect(sealed.tokens.single.typedAs, '45.2');
          expect(typeAngle('38:30:45').sealed.tokens.single.value, 38.5125);
        });

        test('a minus on the degrees stays on the whole angle', () {
          const negative = EntryBuffer([
            Token(digits: '-30', minutes: '15', seconds: ''),
          ]);
          expect(negative.sealed.text, '-30°15\'00"');
          expect(negative.sealed.tokens.single.value, -30.25);
        });

        test('a buffer that is not an angle is unchanged, and sealing twice '
            'changes nothing', () {
          final plain = type('38');
          expect(plain.sealed, plain);
          expect(const EntryBuffer().sealed, const EntryBuffer());
          final feet = changed(type('18').closeWith(Unit.foot));
          expect(feet.sealed, feet);
          final sealed = typeAngle('38:5:9').sealed;
          expect(identical(sealed.sealed, sealed), isTrue);
        });

        test('past 2⁵³ seconds the fields are padded and left as typed', () {
          const typed = EntryBuffer([
            Token(digits: '150119987579015', minutes: '4', seconds: '7'),
          ]);
          expect(typed.sealed.text, '150119987579015°04\'07"');
        });

        test('R2 (review of 3 Dec, F5): ⌫ out of empty seconds leaves the '
            'minutes as typed, a 0 included, and a third digit is refused', () {
          final reopened = changed(typeAngle('38:05.').backspace());
          expect(
            reopened.tokens.single,
            const Token(digits: '38', minutes: '05'),
          );
          expect(reopened.text, '38°05\'00"');
          expect(
            reopened.typeDigit('3'),
            const EntryRefused(EntryRefusal.minutesHaveTwoDigits),
          );
          expect(
            changed(typeAngle('38:00.').backspace()).tokens.single.minutes,
            '00',
          );
          final emptied = changed(typeAngle('38:').sealed.backspace());
          expect(emptied.tokens.single, const Token(digits: '38', minutes: ''));
          expect(typeAngle('45', emptied).text, '38°45\'00"');
        });

        test('⌫ on a sealed angle takes the last digit typed, never the '
            'padding: 38°30\'05" typed with one digit is left with empty '
            'seconds, typed with two with the 0 (CA-1585; Section 6)', () {
          final padded = changed(typeAngle('38:30:5').sealed.backspace());
          expect(
            padded.tokens.single,
            const Token(digits: '38', minutes: '30', seconds: ''),
          );
          expect(changed(padded.typeDigit('7')).text, '38°30\'7"');
          final typedZero = changed(typeAngle('38:30:05').sealed.backspace());
          expect(typedZero.text, '38°30\'0"');
          expect(changed(typedZero.typeDigit('7')).text, '38°30\'07"');
        });
      });

      test('a point on an angle is the key: it opens the next segment, and '
          'a third one is refused', () {
        expect(typeAngle('38:30.45').text, '38°30\'45"');
        expect(typeAngle('38.30.45').text, '38°30\'45"');
        final full = typeAngle('38:30:45');
        expect(
          full.typeDigit('.', readsAngles: true),
          const EntryRefused(EntryRefusal.angleHasThreeParts),
        );
      });

      test('the degrees are never touched by the seal, however large', () {
        expect(typeAngle('19999999:32:').text, '19999999°32\'00"');
        expect(typeAngle('19999999:4:7').sealed.text, '19999999°04\'07"');
      });

      test('one angle spells the same whether typed or computed (S113)', () {
        const formatter = QuantityFormatter();
        for (final digits in ['45.2', '12.1', '6.0', '30.59', '38.5']) {
          final entry = typeAngle('$digits:');
          final spelled = formatter.format(
            Angle(
              entry.tokens.single.value,
              spelling: AngleSpelling.degreesMinutesSeconds,
            ),
          );
          expect(entry.text, spelled, reason: digits);
        }
      });

      test('the way back: the D:M:S key keeps the typed digits, a segment '
          'digit typed or removed forgets them, reopening keeps them', () {
        final closed = typeAngle('45.2:');
        expect(closed.tokens.single.typedAs, '45.2');
        expect(typeAngle('45.2:5').tokens.single.typedAs, isNull);
        final reopened = changed(closed.backspace());
        expect(reopened.text, '45°2\'00"');
        expect(reopened.tokens.single.typedAs, '45.2');
        final shortened = changed(reopened.backspace());
        expect(shortened.text, '45°');
        expect(shortened.tokens.single.typedAs, isNull);
        expect(
          typeAngle('38:').tokens.single.typedAs,
          isNull,
          reason: 'a whole number has one reading, so no way back',
        );
        expect(typeAngle('38.:').tokens.single.typedAs, '38.');
        expect(typeAngle('38.:3').tokens.single.typedAs, isNull);
        final reclosed = changed(
          changed(typeAngle('38.30:').backspace()).closeDegreesMinutesSeconds(),
        );
        expect(reclosed.text, '38°30\'00"');
        expect(
          reclosed.tokens.single.typedAs,
          '38.30',
          reason: 'the key re-closes the same digits',
        );
        expect(
          const Token(digits: '38', minutes: '30', typedAs: '38.30'),
          isNot(const Token(digits: '38', minutes: '30')),
          reason: 'two tokens that differ only in the way back are not equal',
        );
      });

      test('segments past 2⁵³ minutes are left as typed', () {
        const huge = EntryBuffer([
          Token(digits: '99999999999999999', minutes: '5', seconds: ''),
        ]);
        expect(huge.text, '99999999999999999°05\'00"');
        expect(typeAngle('9', huge).text, '99999999999999999°05\'9"');
      });

      test(
        'the key needs an open number, and a fraction cannot be an angle',
        () {
          expect(
            const EntryBuffer().closeDegreesMinutesSeconds(),
            const EntryRefused(EntryRefusal.nothingOpen),
          );
          expect(
            changed(
              type('38').closeWith(Unit.foot),
            ).closeDegreesMinutesSeconds(),
            const EntryRefused(EntryRefusal.nothingOpen),
          );
          expect(
            type('7/16').closeDegreesMinutesSeconds(),
            const EntryRefused(EntryRefusal.fractionNeedsUnit),
          );
          expect(
            typeAngle('38:').typeFraction(),
            const EntryRefused(EntryRefusal.decimalCannotTakeFraction),
          );
        },
      );

      test('an angle is refused a unit: it is already an angle', () {
        expect(
          typeAngle('38:30').closeWith(Unit.foot),
          const EntryRefused(EntryRefusal.alreadyAnAngle),
        );
        expect(typeAngle('38:30').isOpen, isTrue);
        expect(typeAngle('38:30').isComplete, isFalse);
      });

      test('backspace steps back through the segments', () {
        var buffer = typeAngle('38:30:45');
        buffer = changed(buffer.backspace());
        expect(buffer.text, '38°30\'4"');
        buffer = changed(buffer.backspace());
        expect(buffer.tokens.single.seconds, '');
        buffer = changed(buffer.backspace());
        expect(buffer.tokens.single.seconds, isNull);
        expect(buffer.text, '38°30\'00"');
        buffer = changed(buffer.backspace());
        expect(buffer.text, '38°3\'00"');
        buffer = changed(buffer.backspace());
        expect(buffer.text, '38°');
        buffer = changed(buffer.backspace());
        expect(buffer, type('38'));
        expect(buffer.isDegreesMinutesSeconds, isFalse);
      });
    });

    group('backspace', () {
      test('unwinds Width 18ft 8in one token at a time (S07)', () {
        final feet = changed(type('18').closeWith(Unit.foot));
        var buffer = changed(type('8', feet).closeWith(Unit.inch));
        final steps = <String>[];
        for (var i = 0; i < 5; i++) {
          buffer = changed(buffer.backspace());
          steps.add(buffer.text);
        }
        expect(steps, ['18ft 8', '18ft', '18', '1', '']);
        expect(buffer.isEmpty, isTrue);
      });

      test('unwinds the power first: in³ → in² → in', () {
        var buffer = const EntryBuffer([
          Token(digits: '2', unit: Unit.inch, power: 3),
        ]);
        buffer = changed(buffer.backspace());
        expect(buffer.text, '2in²');
        buffer = changed(buffer.backspace());
        expect(buffer.text, '2in');
        buffer = changed(buffer.backspace());
        expect(buffer.text, '2');
      });

      test('unwinds a fraction digit by digit, then the [/]', () {
        var buffer = type('7/16');
        final steps = <String>[];
        for (var i = 0; i < 4; i++) {
          buffer = changed(buffer.backspace());
          steps.add(buffer.text);
        }
        expect(steps, ['7/1', '7/', '7', '']);
      });

      test('leaves the 0 of a leading point, as the prototype does', () {
        var buffer = type('.');
        buffer = changed(buffer.backspace());
        expect(buffer.text, '0');
        buffer = changed(buffer.backspace());
        expect(buffer.isEmpty, isTrue);
      });

      test('has nothing to delete on an empty buffer', () {
        expect(
          const EntryBuffer().backspace(),
          const EntryRefused(EntryRefusal.nothingToDelete),
        );
      });
    });

    test('echoes every spelling the tape shows', () {
      const buffer = EntryBuffer([Token(digits: '12', unit: Unit.metricTon)]);
      expect(buffer.text, '12 m tons');
      expect(
        const EntryBuffer([Token(digits: '4', unit: Unit.yard, power: 2)]).text,
        '4yd²',
      );
    });

    test('outcomes compare by what they carry', () {
      final digits = int.parse('22').toString();
      expect(
        EntryChanged(EntryBuffer([Token(digits: digits)])),
        const EntryChanged(EntryBuffer([Token(digits: '22')])),
      );
      final reason = EntryRefusal.values[int.parse('0')];
      expect(
        EntryRefused(reason),
        const EntryRefused(EntryRefusal.fractionNeedsNumerator),
      );
      expect(
        EntryCarried(EntryBuffer([Token(digits: digits)])),
        const EntryCarried(EntryBuffer([Token(digits: '22')])),
      );
    });

    test('is equal to another buffer with the same tokens', () {
      final digits = int.parse('22').toString();
      expect(
        EntryBuffer([Token(digits: digits)]),
        const EntryBuffer([Token(digits: '22')]),
      );
    });
  });
}
