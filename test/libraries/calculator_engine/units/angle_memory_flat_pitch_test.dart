import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();
  const parser = QuantityParser();
  const rules = DeterministicRules();

  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  ValueChip activeOf(Tape tape) {
    final chip = tape.active;
    if (chip == null) throw StateError('no active chip on ${tape.chips}');
    return chip;
  }

  RememberedAngle remembered(Angle answer) => const AngleMemory()
      .filedAnswer(answer, formatter: formatter)
      .offeredFor(PlainNumberKeys.pitch, rowHasAnswers: true)
      .single;

  final pitch = changed(
    const Tape().pressFunctionKey(
      PlainNumberKeys.pitch,
      keyWantsUnit: false,
      readsDegrees: true,
    ),
  );

  group('A remembered angle of 0° under Pitch (rule 4.16)', () {
    for (final (:angle, :text) in [
      (angle: const Angle(0), text: '0'),
      (
        angle: const Angle(0, spelling: AngleSpelling.degreesMinutesSeconds),
        text: '0°00\'00"',
      ),
    ]) {
      test('decision tree row 428: Pitch takes the remembered $text and '
          'offers the readings of a flat pitch', () {
        final tape = changed(pitch.recall(remembered(angle)));

        final chip = activeOf(tape);
        expect(chip.key, PlainNumberKeys.pitch);
        expect(chip.entry.text, text);
        expect(chip.value(parser), angle);
        expect(
          [
            for (final answer in rules.answersFor(tape.namedValues))
              '${answer.key}: ${formatter.format(answer.value)}',
          ],
          [
            'Pitch-degrees: 0°',
            'Pitch-rise per 12in run: 0in/12in',
            'Pitch-grade: 0%',
          ],
        );
      });
    }

    test('decision tree row 428: the 0° that ASIN of 0 answers goes into '
        'Pitch', () {
      final arcsine = changed(
        changed(const Tape().typeDigit('0')).pressTrigKey(TrigFunction.arcsine),
      );
      final answer = arcsine.chips.last;
      if (answer is! ResultChip) fail('no answer on ${arcsine.chips}');
      final angle = answer.value;
      if (angle is! Angle) fail('not an angle: $angle');

      final tape = changed(pitch.recall(remembered(angle)));

      expect(activeOf(tape).entry.text, '0');
    });

    test('decision tree row 263: a negative angle very near 0° is still '
        'refused, and Pitch stays empty', () {
      expect(
        pitch.recall(remembered(const Angle(-0.01))),
        const TapeRefused(TapeRefusal.pitchNeedsAnAngleOfZeroOrMore),
      );
      expect(activeOf(pitch).entry.isEmpty, isTrue);
    });
  });
}
