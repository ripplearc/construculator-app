import 'package:async/async.dart';
import 'package:construculator/features/calculator/domain/entities/history_entry.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_history_usecase.dart';
import 'package:construculator/libraries/calculation/testing/fake_calculation_session_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeCalculationSessionRepository history;
  late FakeClockImpl clock;
  late WatchHistoryUseCase useCase;
  const imperial = CalculatorPreferences();
  const metric = CalculatorPreferences(system: MeasurementSystem.metric);

  Tape pressed(String keys) {
    var tape = const Tape();
    for (final key in keys.split(' ')) {
      final outcome = switch (key) {
        'ft' => tape.pressUnit(Unit.foot),
        '+' => tape.pressOperator(Operator.add),
        '=' => tape.pressEquals(),
        _ => tape.typeDigit(key),
      };
      tape = (outcome as TapeChanged).tape;
    }
    return tape;
  }

  setUp(() {
    // History is the calculation library's, so its fake stands in for it.
    history = FakeCalculationSessionRepository()
      ..now = DateTime(2026, 1, 1, 10);
    clock = FakeClockImpl(DateTime(2026, 1, 1, 18));
    // ignore: no_direct_instantiation
    useCase = WatchHistoryUseCase(repository: history, clock: clock);
  });

  tearDown(() => history.dispose());

  group('WatchHistoryUseCase', () {
    test('answers the sessions newest first, each with its tape restored '
        'under the preferences asked for (Section 1.6; rule 4.14)', () async {
      await history.bankSession(pressed('1 + 1 ='));
      await history.bankSession(pressed('1 2 ft'));

      final entries = await useCase(preferences: metric).first;

      expect(
        [for (final entry in entries) entry.session.id],
        ['session-2', 'session-1'],
      );
      expect(entries.first.tape.chips, pressed('1 2 ft').chips);
      expect(entries.first.tape.preferences, metric);
      expect(entries.last.tape.chips, pressed('1 + 1 =').chips);
      expect(entries.first.session, history.sessions.first);
    });

    test('dates a session Today when it was banked on the day it is read, '
        'by the clock, and not otherwise', () async {
      await history.bankSession(pressed('1 + 1 ='));
      history.now = DateTime(2025, 12, 30, 12);
      await history.bankSession(pressed('2 + 2 ='));

      final entries = await useCase(preferences: imperial).first;

      expect(
        {for (final entry in entries) entry.session.id: entry.isToday},
        {'session-1': true, 'session-2': false},
      );
    });

    test('a session dated Today on one day is dated by day once the clock '
        'has moved on', () async {
      await history.bankSession(pressed('1 + 1 ='));
      clock.set(DateTime(2026, 1, 2, 0, 1));

      final entries = await useCase(preferences: imperial).first;

      expect(entries.single.isToday, isFalse);
    });

    test('a session on the same day of another month, or on the same date '
        'of another year, is not dated Today', () async {
      history.now = DateTime(2026, 2, 1, 12);
      await history.bankSession(pressed('1 + 1 ='));
      history.now = DateTime(2025, 3, 1, 12);
      await history.bankSession(pressed('2 + 2 ='));
      clock.set(DateTime(2026, 3, 1, 12));

      final entries = await useCase(preferences: imperial).first;

      expect(
        {for (final entry in entries) entry.session.id: entry.isToday},
        {'session-1': false, 'session-2': false},
      );
    });

    test('answers again after every bank and delete, so the stage follows '
        'the store', () async {
      // ignore: no_direct_instantiation, reason: StreamQueue is a test utility from package:async
      final answers = StreamQueue(useCase(preferences: imperial));
      expect(await answers.next, isEmpty);
      await history.bankSession(pressed('1 + 1 ='));
      expect((await answers.next).single.session.id, 'session-1');
      await history.deleteSession('session-1');
      expect(await answers.next, isEmpty);
      await answers.cancel();
    });

    test('reads a session\'s tape once: a later change reads only the '
        'session it brings', () async {
      await history.bankSession(pressed('1 + 1 ='));
      // ignore: no_direct_instantiation, reason: StreamQueue is a test utility from package:async
      final answers = StreamQueue(useCase(preferences: imperial));
      expect((await answers.next).single.tape.chips, pressed('1 + 1 =').chips);
      history.tapes['session-1'] = pressed('9 + 9 =');

      await history.bankSession(pressed('2 + 2 ='));
      final entries = await answers.next;

      expect(entries.first.tape.chips, pressed('2 + 2 =').chips);
      expect(entries.last.tape.chips, pressed('1 + 1 =').chips);
      await answers.cancel();
    });

    test('reads a session again once it is banked again at a new time', () async {
      await history.bankSession(pressed('1 + 1 ='));
      // ignore: no_direct_instantiation, reason: StreamQueue is a test utility from package:async
      final answers = StreamQueue(useCase(preferences: imperial));
      await answers.next;
      history.tapes['session-1'] = pressed('9 + 9 =');
      history.sessions[0] = history.sessions[0].copyWith(
        lastCalculationAt: DateTime(2026, 1, 1, 11),
      );

      history.signedIn = true;

      expect((await answers.next).single.tape.chips, pressed('9 + 9 =').chips);
      await answers.cancel();
    });

    test('asks again on the next change for a tape the store could not give '
        'back', () async {
      await history.bankSession(pressed('1 + 1 ='));
      final tape = history.tapes.remove('session-1')!;
      // ignore: no_direct_instantiation, reason: StreamQueue is a test utility from package:async
      final answers = StreamQueue(useCase(preferences: imperial));
      expect(await answers.next, isEmpty);
      history.tapes['session-1'] = tape;

      history.signedIn = true;

      expect((await answers.next).single.tape.chips, tape.chips);
      await answers.cancel();
    });

    test('forgets a session that leaves history, so a later session under '
        'its id is read afresh', () async {
      await history.bankSession(pressed('1 + 1 ='));
      // ignore: no_direct_instantiation, reason: StreamQueue is a test utility from package:async
      final answers = StreamQueue(useCase(preferences: imperial));
      await answers.next;
      history.reset();
      history.signedIn = true;
      expect(await answers.next, isEmpty);

      await history.bankSession(pressed('2 + 2 ='));

      final entries = await answers.next;
      expect(entries.single.session.id, 'session-1');
      expect(entries.single.tape.chips, pressed('2 + 2 =').chips);
      await answers.cancel();
    });

    test(
      'leaves out a session whose tape the store cannot give back',
      () async {
        await history.bankSession(pressed('1 + 1 ='));
        await history.bankSession(pressed('2 + 2 ='));
        history.tapes.remove('session-1');

        final entries = await useCase(preferences: imperial).first;

        expect(entries, hasLength(1));
        expect(entries.single.session.id, 'session-2');
      },
    );

    test('answers nothing while nobody is signed in', () async {
      await history.bankSession(pressed('1 + 1 ='));
      history.signedIn = false;

      expect(await useCase(preferences: imperial).first, isEmpty);
    });

    test('two entries are equal by session, tape and day', () async {
      await history.bankSession(pressed('1 + 1 ='));
      final session = history.sessions.single;
      final entry = HistoryEntry(
        session: session,
        tape: pressed('1 + 1 ='),
        isToday: true,
      );

      expect(
        entry,
        HistoryEntry(session: session, tape: pressed('1 + 1 ='), isToday: true),
      );
      expect(
        entry,
        isNot(
          HistoryEntry(
            session: session,
            tape: pressed('1 + 1 ='),
            isToday: false,
          ),
        ),
      );
    });
  });
}
