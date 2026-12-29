import 'dart:convert';

import 'package:async/async.dart';
import 'package:construculator/libraries/calculation/data/data_source/powersync_local_calculation_session_data_source.dart';
import 'package:construculator/libraries/calculation/data/models/tape_chip_codec.dart';
import 'package:construculator/libraries/calculation/data/repositories/calculation_session_repository_impl.dart';
import 'package:construculator/libraries/calculation/domain/entities/calculation_session.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_calculation_sessions_database.dart';

void main() {
  late FakeCalculationSessionsDatabase database;
  late PowerSyncLocalCalculationSessionDataSource dataSource;
  late FakeSupabaseWrapper supabase;
  late FakeClockImpl clock;
  late CalculationSessionRepositoryImpl repository;
  final banked = DateTime.utc(2026, 11, 25, 9, 30);

  Matcher isRight(Object? value) => predicate<Either<Failure, Object?>>(
    (result) => result.fold((_) => false, (v) => v == value),
    'Right($value)',
  );

  Matcher isLeft(CalculatorErrorType errorType) =>
      predicate<Either<Failure, Object?>>(
        (result) => result.fold(
          (f) => f == CalculatorFailure(errorType: errorType),
          (_) => false,
        ),
        'Left(CalculatorFailure($errorType))',
      );

  final notFound = isLeft(CalculatorErrorType.notFound);
  final notSignedIn = isLeft(CalculatorErrorType.notSignedIn);
  final storageError = isLeft(CalculatorErrorType.storageError);

  Tape pressed(String keys) {
    var tape = const Tape();
    for (final key in keys.split(' ')) {
      final outcome = switch (key) {
        'ft' => tape.pressUnit(Unit.foot),
        'in' => tape.pressUnit(Unit.inch),
        '×' => tape.pressOperator(Operator.multiply),
        '÷' => tape.pressOperator(Operator.divide),
        '+' => tape.pressOperator(Operator.add),
        '=' => tape.pressEquals(),
        '(' => tape.pressBracket(),
        _ when key.startsWith('[') => tape.pressFunctionKey(
          key.substring(1, key.length - 1),
        ),
        _ => tape.typeDigit(key),
      };
      tape = (outcome as TapeChanged).tape;
    }
    return tape;
  }

  Tape rectangle() {
    final typed = pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in');
    final area = const DeterministicRules()
        .answersFor(typed.namedValues)
        .firstWhere((answer) => answer.key == 'Area');
    return Tape(
      chips: [
        ...typed.chips,
        ResultChip(key: 'Area', value: area.value),
      ],
      preferences: typed.preferences,
    );
  }

  T right<T>(Either<Failure, T> either) =>
      either.fold((failure) => throw StateError('$failure'), (value) => value);

  setUp(() {
    database = FakeCalculationSessionsDatabase();
    dataSource = PowerSyncLocalCalculationSessionDataSource(database: database);
    clock = FakeClockImpl(banked);
    supabase = FakeSupabaseWrapper(clock: clock)..setInternalUserId('user-1');
    repository = CalculationSessionRepositoryImpl(
      dataSource: dataSource,
      supabaseWrapper: supabase,
      clock: clock,
    );
  });

  tearDown(() async {
    repository.dispose();
    await database.closeChanges();
    supabase.dispose();
  });

  group('CalculationSessionRepositoryImpl', () {
    test('banking a tape that ends on a result keeps the result, its text '
        'and the whole tape, stamped now, under the signed-in user', () async {
      final tape = rectangle();
      final session = right(await repository.bankSession(tape));
      expect(session.creatorUserId, 'user-1');
      expect(session.title, isNull);
      expect(session.resultText, '410.67ft²');
      expect(
        session.result,
        isA<Area>().having((area) => area.unit, 'unit', Unit.foot),
      );
      expect(session.createdAt, banked);
      expect(session.updatedAt, banked);
      expect(session.lastCalculationAt, banked);
      expect(await repository.watchSessions().first, [session]);

      final row = database.tables['calculator_tapes']!.single;
      expect(row['session_id'], session.id);
      expect(row['schema_version'], TapeChipCodec.schemaVersion);
      final json = jsonDecode(row['computation'] as String);
      expect(
        [for (final chip in json['chips'] as List) chip['text']],
        ['22ft', '18ft 8in', '410.67ft²'],
      );
      expect(TapeChipCodec.decode(row['computation'] as String), tape.chips);
    });

    test('a plain number whose decimals end within six is written with all of '
        'them, in the history and on the tape (number display rules of 17 '
        'December 2026, part N4)', () async {
      final session = right(await repository.bankSession(pressed('1 ÷ 8 =')));
      expect(session.resultText, '0.125');
      final row = database.tables['calculator_tapes']!.single;
      final json = jsonDecode(row['computation'] as String);
      expect((json['chips'] as List).last['text'], '0.125');
    });

    test('a result is written with the decimals typed on the way to it, in '
        'the history and on the tape', () async {
      final session = right(
        await repository.bankSession(
          pressed('0 . 3 9 9 5 ft × 0 . 3 9 9 5 ft ='),
        ),
      );
      expect(session.resultText, '0.1596ft²');
      final row = database.tables['calculator_tapes']!.single;
      final json = jsonDecode(row['computation'] as String);
      expect((json['chips'] as List).last['text'], '0.1596ft²');
    });

    test('a tape banked without a result, or ending on an operator, a '
        'bracket or an error, has no result text (term 2.19, "Not '
        'finished"), and every chip still carries its text', () async {
      for (final (tape, texts) in [
        (pressed('[Length] 2 2 ft'), ['22ft']),
        (pressed('2 + 3 ×'), ['2', '+3', '×']),
        (pressed('2 + ( 3'), ['2', '+(3']),
      ]) {
        final session = right(
          await repository.bankSession(tape, title: 'Draft'),
        );
        expect(session.resultText, isNull, reason: texts.join(' '));
        expect(session.result, isNull);
        expect(session.title, 'Draft');
        final row = database.tables['calculator_tapes']!.last;
        final json = jsonDecode(row['computation'] as String);
        expect([for (final chip in json['chips'] as List) chip['text']], texts);
      }
    });

    test('banking an empty tape is a session with no result and an empty '
        'chip list in its row', () async {
      final session = right(await repository.bankSession(const Tape()));
      expect(session.result, isNull);
      expect(session.resultText, isNull);
      expect(session.title, isNull);
      final row = database.tables['calculator_tapes']!.single;
      expect(jsonDecode(row['computation'] as String)['chips'], isEmpty);
      final restored = right(
        await repository.restoreTape(
          session.id,
          preferences: CalculatorPreferences.defaults,
        ),
      );
      expect(restored.chips, isEmpty);
    });

    test('the same tape banked twice is two sessions with their own ids, '
        'both listed', () async {
      final tape = pressed('2 + 3 =');
      final first = right(await repository.bankSession(tape));
      final second = right(await repository.bankSession(tape));
      expect(first.id, isNot(second.id));
      expect(
        (await repository.watchSessions().first).map((s) => s.id),
        containsAll([first.id, second.id]),
      );
      expect(database.tables['calculator_sessions'], hasLength(2));
      expect(database.tables['calculator_tapes'], hasLength(2));
    });

    test('a result that an operator and a number continue is not the '
        'session\'s result: the chain is not finished', () async {
      final session = right(
        await repository.bankSession(pressed('2 + 3 = + 4')),
      );
      expect(session.resultText, isNull);
      expect(session.result, isNull);
    });

    test('a banked tape is restored chip for chip under the settings in '
        'force now, and the settings never change a stored value (rule '
        '4.14)', () async {
      final tape = rectangle();
      final session = right(await repository.bankSession(tape));
      const metric = CalculatorPreferences(system: MeasurementSystem.metric);
      final restored = right(
        await repository.restoreTape(session.id, preferences: metric),
      );
      expect(restored.chips, tape.chips);
      expect(restored.preferences, metric);
      expect(
        restored.chips.last,
        ResultChip(key: 'Area', value: session.result!),
      );
    });

    test('a result saved before the calculator had a limit opens as Too large '
        'when it is above it (CA-1201)', () async {
      final session = right(await repository.bankSession(pressed('2 + 3 =')));
      final row = database.tables['calculator_tapes']!.single;
      const huge = ResultChip(key: Tape.calcKey, value: Scalar(1e20));
      row['computation'] = TapeChipCodec.encode(const [huge]);
      final restored = right(
        await repository.restoreTape(
          session.id,
          preferences: CalculatorPreferences.defaults,
        ),
      );
      expect(restored.chips, const [
        ErrorChip(CalculationError.outOfRange, replacesAResult: true),
      ]);
    });

    test('the watch lists the signed-in user\'s sessions newest first, and '
        'follows a bank, a rename and a delete', () async {
      // ignore: no_direct_instantiation, reason: StreamQueue is a test utility from package:async
      final events = StreamQueue(repository.watchSessions());
      expect(await events.next, isEmpty);
      final first = right(await repository.bankSession(pressed('2 + 3 =')));
      expect(await events.next, [first]);
      clock.advance(const Duration(minutes: 1));
      final second = right(await repository.bankSession(pressed('4 × 5 =')));
      expect(await events.next, [second, first]);
      clock.advance(const Duration(minutes: 1));
      expect(await repository.renameSession(first.id, 'Hall'), isRight(null));
      final renamed = await events.next;
      expect(renamed.map((s) => s.title), ['Hall', null].reversed);
      expect(renamed.last.updatedAt, banked.add(const Duration(minutes: 2)));
      expect(await repository.deleteSession(second.id), isRight(null));
      expect((await events.next).map((s) => s.id), [first.id]);
      await events.cancel();
    });

    test('every session handed out carries its tape as typed, in the chip '
        'texts written at the bank: the bank\'s answer, a read, a watch and '
        'a search', () async {
      final open = right(await repository.bankSession(pressed('1 2 × 5 +')));
      final named = right(
        await repository.bankSession(pressed('3 × 4 ='), title: 'Hall'),
      );
      expect(open.typedTape, '12 × 5 +');
      expect(named.typedTape, '3 × 4 12');
      expect(right(await repository.getSession(open.id)).typedTape, '12 × 5 +');
      expect((await repository.watchSessions().first).map((s) => s.typedTape), [
        '3 × 4 12',
        '12 × 5 +',
      ]);
      expect(right(await repository.search('hall')), [named]);
    });

    test('a change to the list reads the tapes as typed in one query, '
        'not one per session', () async {
      for (final keys in ['2 + 3 =', '4 × 5 =', '7 +']) {
        right(await repository.bankSession(pressed(keys)));
      }
      // ignore: no_direct_instantiation, reason: StreamQueue is a test utility from package:async
      final events = StreamQueue(repository.watchSessions());
      final listed = await events.next;
      expect(listed, hasLength(3));
      database.reads.clear();

      final renamed = listed.last.id;
      expect(await repository.renameSession(renamed, 'Hall'), isRight(null));
      expect((await events.next).last.title, 'Hall');

      expect(
        database.reads.where((sql) => sql.contains('FROM calculator_tapes')),
        hasLength(1),
      );
      await events.cancel();
    });

    test('getSession and search read the signed-in user\'s sessions; a '
        'session that is gone is notFound', () async {
      final session = right(
        await repository.bankSession(pressed('2 + 3 ='), title: 'Hall'),
      );
      expect(await repository.getSession(session.id), isRight(session));
      expect(right(await repository.search('hall')), [session]);
      expect(right(await repository.search('garage')), isEmpty);
      expect(await repository.getSession('ghost'), notFound);
      expect(await repository.renameSession('ghost', 'Hall'), notFound);
      expect(await repository.deleteSession('ghost'), notFound);
      expect(
        await repository.restoreTape(
          'ghost',
          preferences: CalculatorPreferences.defaults,
        ),
        notFound,
      );
    });

    test('nobody signed in: the watch is empty, even over a row left on the '
        'phone with no owner, and a bank or a search is refused as '
        'notSignedIn without a write', () async {
      right(await repository.bankSession(pressed('2 + 3 =')));
      database.tables['calculator_sessions']!.single['creator_user_id'] = '';
      supabase.setInternalUserId(null);
      expect(await repository.watchSessions().first, isEmpty);
      expect(await repository.bankSession(pressed('2 + 3 =')), notSignedIn);
      expect(await repository.search('hall'), notSignedIn);
      expect(database.tables['calculator_sessions']!, hasLength(1));
    });

    test('another user\'s sessions are not listed, and a session banked '
        'before sign-out is still there once the same user is back', () async {
      final mine = right(await repository.bankSession(pressed('2 + 3 =')));
      supabase.setInternalUserId('user-2');
      expect(await repository.watchSessions().first, isEmpty);
      right(await repository.bankSession(pressed('4 × 5 =')));
      supabase.setInternalUserId(null);
      expect(await repository.watchSessions().first, isEmpty);
      supabase.setInternalUserId('user-1');
      expect(await repository.watchSessions().first, [mine]);
    });

    test(
      'a session deleted once is gone: deleting it again is notFound',
      () async {
        final session = right(await repository.bankSession(pressed('2 + 3 =')));
        expect(await repository.deleteSession(session.id), isRight(null));
        expect(await repository.deleteSession(session.id), notFound);
        expect(await repository.getSession(session.id), notFound);
      },
    );

    test('a session whose tape row is gone still reads, with no tape as '
        'typed, but its tape is notFound', () async {
      final session = right(await repository.bankSession(pressed('2 + 3 =')));
      database.tables['calculator_tapes']!.removeWhere(
        (row) => row['session_id'] == session.id,
      );
      expect(
        await repository.getSession(session.id),
        isRight(session.copyWith(typedTape: '')),
      );
      expect(
        await repository.restoreTape(
          session.id,
          preferences: CalculatorPreferences.defaults,
        ),
        notFound,
      );
    });

    test('a session row this build cannot read is a storageError', () async {
      final session = right(await repository.bankSession(pressed('2 + 3 =')));
      database.tables['calculator_sessions']!.single['created_at'] = 'x';
      expect(await repository.getSession(session.id), storageError);
      expect(await repository.search(''), storageError);
    });

    test('a tape this build cannot read is notFound, so it is never '
        'half-restored', () async {
      final session = right(await repository.bankSession(pressed('2 + 3 =')));
      final row = database.tables['calculator_tapes']!.single;
      row['computation'] = '{"schema_version":2,"chips":[]}';
      row['schema_version'] = 2;
      expect(
        await repository.restoreTape(
          session.id,
          preferences: CalculatorPreferences.defaults,
        ),
        notFound,
      );
      row['computation'] = 'not json';
      expect(
        await repository.restoreTape(
          session.id,
          preferences: CalculatorPreferences.defaults,
        ),
        notFound,
      );
    });

    test('what the store throws is a storageError', () async {
      final session = right(await repository.bankSession(pressed('2 + 3 =')));
      database.writeError = StateError('full');
      expect(await repository.bankSession(pressed('2 + 3 =')), storageError);
      expect(await repository.renameSession(session.id, 'Hall'), storageError);
      expect(await repository.deleteSession(session.id), storageError);
      database.writeError = null;
      database.readError = StateError('locked');
      expect(await repository.getSession(session.id), storageError);
      expect(await repository.search('hall'), storageError);
      expect(
        await repository.restoreTape(
          session.id,
          preferences: CalculatorPreferences.defaults,
        ),
        storageError,
      );
    });

    test(
      'a session banked under a local-time clock is stamped in UTC, so '
      'it equals the session read back and the one the watch lists',
      () async {
        final localClock = FakeClockImpl(DateTime(2026, 11, 25, 9, 30));
        final local = CalculationSessionRepositoryImpl(
          dataSource: dataSource,
          supabaseWrapper: supabase,
          clock: localClock,
        );
        final session = right(await local.bankSession(pressed('2 + 3 =')));
        expect(session.createdAt.isUtc, isTrue);
        expect(session.createdAt, localClock.now().toUtc());
        expect(await local.getSession(session.id), isRight(session));
        expect(await local.watchSessions().first, [session]);
        localClock.advance(const Duration(minutes: 1));
        expect(await local.renameSession(session.id, 'Hall'), isRight(null));
        expect(
          right(await local.getSession(session.id)).updatedAt,
          localClock.now().toUtc(),
        );
      },
    );

    test('nobody signed in: reading, renaming, restoring or deleting a '
        'session by id is notSignedIn, and the session stays', () async {
      final session = right(
        await repository.bankSession(pressed('2 + 3 ='), title: 'Hall'),
      );
      supabase.setInternalUserId(null);
      expect(await repository.getSession(session.id), notSignedIn);
      expect(await repository.renameSession(session.id, 'Garage'), notSignedIn);
      expect(
        await repository.restoreTape(
          session.id,
          preferences: CalculatorPreferences.defaults,
        ),
        notSignedIn,
      );
      expect(await repository.deleteSession(session.id), notSignedIn);
      supabase.setInternalUserId('user-1');
      expect(await repository.getSession(session.id), isRight(session));
      expect(database.tables['calculator_tapes'], hasLength(1));
    });

    test('another user\'s session is notFound to a read, a rename, a '
        'restore or a delete by id, and stays as banked', () async {
      final session = right(
        await repository.bankSession(pressed('2 + 3 ='), title: 'Hall'),
      );
      supabase.setInternalUserId('user-2');
      expect(await repository.getSession(session.id), notFound);
      expect(await repository.renameSession(session.id, 'Garage'), notFound);
      expect(
        await repository.restoreTape(
          session.id,
          preferences: CalculatorPreferences.defaults,
        ),
        notFound,
      );
      expect(await repository.deleteSession(session.id), notFound);
      supabase.setInternalUserId('user-1');
      expect(await repository.getSession(session.id), isRight(session));
      expect(database.tables['calculator_tapes'], hasLength(1));
    });

    test('an open watch follows the sign-in: empty after a sign-out, the new '
        'user\'s sessions after a sign-in as another user, and no store '
        'watch is left once it is cancelled', () async {
      supabase.setInternalUserId('user-2');
      final theirs = right(await repository.bankSession(pressed('4 × 5 =')));
      supabase.setInternalUserId('user-1');
      final mine = right(await repository.bankSession(pressed('2 + 3 =')));
      // ignore: no_direct_instantiation, reason: StreamQueue is a test utility from package:async
      final events = StreamQueue(repository.watchSessions());
      expect(await events.next, [mine]);
      supabase
        ..setInternalUserId(null)
        ..setCurrentUser(null);
      expect(await events.next, isEmpty);
      expect(database.isWatched, isFalse);
      supabase
        ..setInternalUserId('user-2')
        ..setCurrentUser(FakeUser(id: 'user-2', createdAt: '2026-11-25'));
      expect(await events.next, [theirs]);
      await events.cancel();
      expect(database.isWatched, isFalse);
    });

    test('an auth event for the user already signed in, or an error on the '
        'auth stream, leaves the watch on that user\'s list', () async {
      final first = right(await repository.bankSession(pressed('2 + 3 =')));
      // ignore: no_direct_instantiation, reason: StreamQueue is a test utility from package:async
      final events = StreamQueue(repository.watchSessions());
      expect(await events.next, [first]);
      supabase
        ..setCurrentUser(FakeUser(id: 'user-1', createdAt: '2026-11-25'))
        ..setAuthStreamError('refresh failed');
      clock.advance(const Duration(minutes: 1));
      final second = right(await repository.bankSession(pressed('4 × 5 =')));
      expect(await events.next, [second, first]);
      await events.cancel();
    });

    test('a store that refuses a read while a watch is open hands the watch '
        'a storageError failure, not the store\'s error', () async {
      final session = right(await repository.bankSession(pressed('2 + 3 =')));
      final sessions = repository.watchSessions();
      final watched = expectLater(
        sessions,
        emitsInOrder([
          [session],
          emitsError(
            const CalculatorFailure(
              errorType: CalculatorErrorType.storageError,
            ),
          ),
        ]),
      );
      await expectLater(sessions, emits([session]));
      database.readError = StateError('locked');
      database.notifyChanged('calculator_sessions');
      await watched;
      database.readError = null;
    });

    test('dispose twice does not throw', () async {
      repository.dispose();
      expect(repository.dispose, returnsNormally);
    });

    test('dispose ends the watches handed out', () async {
      final sessions = repository.watchSessions();
      final ended = expectLater(
        sessions,
        emitsInOrder([<CalculationSession>[], emitsDone]),
      );
      await expectLater(sessions, emits(<CalculationSession>[]));
      repository.dispose();
      await ended;
    });

    test('dispose completes without throwing when the store refuses to let '
        'a watch go, and the watch still ends', () async {
      final sessions = repository.watchSessions();
      final ended = expectLater(
        sessions,
        emitsInOrder([<CalculationSession>[], emitsDone]),
      );
      await expectLater(sessions, emits(<CalculationSession>[]));
      database.cancelError = StateError('busy');
      expect(repository.dispose, returnsNormally);
      await ended;
      database.cancelError = null;
    });
  });
}
