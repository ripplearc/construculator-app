import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculations/presentation/bloc/calculation_sessions_bloc/calculation_sessions_bloc.dart';
import 'package:construculator/libraries/calculation/domain/entities/calculation_session.dart';
import 'package:construculator/libraries/calculation/domain/repositories/calculation_session_repository.dart';
import 'package:construculator/libraries/calculation/testing/fake_calculation_session_repository.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../libraries/calculation/helpers/fake_calculation_sessions_database.dart';
import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../helpers/calculation_sessions_test_module.dart';

void main() {
  final today = DateTime(2026, 11, 25, 12);
  final yesterday = DateTime(2026, 11, 24, 12);
  final threeDaysAgo = DateTime(2026, 11, 22, 12);
  final database = FakeCalculationSessionsDatabase();
  final supabase = FakeSupabaseWrapper(clock: FakeClockImpl(today));
  final clock = FakeClockImpl(today);
  late CalculationSessionRepository repository;

  Future<CalculationSession> banked(
    String keys, {
    required DateTime at,
    String? title,
  }) async {
    clock.set(at);
    final result = await repository.bankSession(typedTape(keys), title: title);
    return result.fold(
      (failure) => throw StateError('$failure'),
      (session) => session,
    );
  }

  Future<CalculationSessionsLoaded> listed(CalculationSessionsBloc bloc) => bloc
      .stream
      .firstWhere((state) => state is CalculationSessionsLoaded)
      .then((state) => state as CalculationSessionsLoaded);

  List<List<String?>> namesByDay(CalculationSessionsState state) =>
      switch (state.days) {
        final days? => [
          for (final day in days) [for (final row in day.rows) row.name],
        ],
        null => const [],
      };

  Object? onlyStoredSessionId() => switch (database.tables) {
    {'calculator_sessions': [final row]} => row['id'],
    _ => null,
  };

  setUp(() {
    database.tables.clear();
    database.readError = null;
    database.writeError = null;
    database.writeGate = null;
    supabase.setInternalUserId('user-1');
    clock.set(today);
    Modular.init(
      CalculationSessionsTestModule(
        FakeAppBootstrapFactory.create(
          supabaseWrapper: supabase,
          powerSyncDatabase: database,
        ),
      ),
    );
    Modular.replaceInstance<Clock>(clock);
    repository = Modular.get<CalculationSessionRepository>();
  });

  tearDown(() {
    Modular.destroy();
  });

  tearDownAll(() async {
    await database.closeChanges();
    supabase.dispose();
  });

  group('CalculationSessionsBloc – the list by day', () {
    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'starts loading with nothing known and lists no section while the '
      'phone holds no session',
      build: () => Modular.get<CalculationSessionsBloc>(),
      act: (bloc) => bloc.add(const CalculationSessionsWatchStarted()),
      expect: () => const [
        CalculationSessionsLoading(),
        CalculationSessionsLoaded([]),
      ],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'groups the sessions by local calendar day, newest first in every '
      'section and across them, headed Today for today and by date for '
      'every earlier day, yesterday included',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () async {
        await banked('3 × 4 =', at: threeDaysAgo);
        await banked('2 + 2 =', at: yesterday);
        await banked('1 2 ft', at: today.subtract(const Duration(hours: 2)));
        await banked('5 × 5 =', at: today);
      },
      act: (bloc) => bloc.add(const CalculationSessionsWatchStarted()),
      verify: (bloc) {
        final days = (bloc.state as CalculationSessionsLoaded).days;
        expect(days.map((day) => day.label), [
          CalculationDayLabel.today,
          CalculationDayLabel.date,
          CalculationDayLabel.date,
        ]);
        expect(days.map((day) => day.day), [
          DateTime(2026, 11, 25),
          DateTime(2026, 11, 24),
          DateTime(2026, 11, 22),
        ]);
        expect(namesByDay(bloc.state), [
          ['25', '12ft'],
          ['4'],
          ['12'],
        ]);
      },
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a session banked half an hour before local midnight is in the day '
      'before, and one banked just after it is Today',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () async {
        await banked('3 × 4 =', at: DateTime(2026, 11, 24, 23, 30));
        await banked('2 + 2 =', at: DateTime(2026, 11, 25, 0, 10));
        clock.set(DateTime(2026, 11, 25, 0, 30));
      },
      act: (bloc) => bloc.add(const CalculationSessionsWatchStarted()),
      verify: (bloc) {
        final days = (bloc.state as CalculationSessionsLoaded).days;
        expect(days.map((day) => (day.day, day.label)), [
          (DateTime(2026, 11, 25), CalculationDayLabel.today),
          (DateTime(2026, 11, 24), CalculationDayLabel.date),
        ]);
        expect(namesByDay(bloc.state), [
          ['4'],
          ['12'],
        ]);
      },
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a session dated after today, as when the phone\'s clock was set '
      'back, is headed by its date and never as a second Today',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () async {
        await banked('3 × 4 =', at: today);
        await banked('2 + 2 =', at: DateTime(2026, 11, 27, 9));
        clock.set(today);
      },
      act: (bloc) => bloc.add(const CalculationSessionsWatchStarted()),
      verify: (bloc) {
        final days = (bloc.state as CalculationSessionsLoaded).days;
        expect(days.map((day) => (day.day, day.label)), [
          (DateTime(2026, 11, 27), CalculationDayLabel.date),
          (DateTime(2026, 11, 25), CalculationDayLabel.today),
        ]);
      },
    );
  });

  group('CalculationSessionsBloc – the day changes with no change to the '
      'list', () {
    final lateEvening = DateTime(2026, 11, 25, 23, 45);
    final nextMorning = DateTime(2026, 11, 26, 8);

    List<(DateTime, CalculationDayLabel)> headingsOf(
      CalculationSessionsState state,
    ) => switch (state.days) {
      final days? => [for (final day in days) (day.day, day.label)],
      null => const [],
    };

    ({CalculationSessionsBloc bloc, FakeCalculationSessionRepository sessions})
    listedInsideFakeAsync(FakeAsync async) {
      final sessions = FakeCalculationSessionRepository()..now = lateEvening;
      sessions.bankSession(typedTape('5 × 5 ='));
      clock.set(lateEvening);
      // ignore: no_direct_instantiation, reason: built inside fakeAsync on the calculation library's fake repository, so its midnight timer and its watch run on the fake clock, which Modular's registration can't do
      final bloc = CalculationSessionsBloc(repository: sessions, clock: clock);
      bloc.add(const CalculationSessionsWatchStarted());
      async.flushMicrotasks();
      return (bloc: bloc, sessions: sessions);
    }

    void closeInsideFakeAsync(FakeAsync async, CalculationSessionsBloc bloc) {
      unawaited(bloc.close());
      async.flushMicrotasks();
    }

    test('after midnight, yesterday\'s section is headed by its date like '
        'any older day, with no change to the list (a tape banked at 23:45, '
        'the tab still open at 08:00)', () {
      fakeAsync((async) {
        final (:bloc, sessions: _) = listedInsideFakeAsync(async);
        final beforeMidnight = headingsOf(bloc.state);

        clock.set(nextMorning);
        async.elapse(const Duration(minutes: 15));
        final afterMidnight = headingsOf(bloc.state);
        closeInsideFakeAsync(async, bloc);

        expect(beforeMidnight, [
          (DateTime(2026, 11, 25), CalculationDayLabel.today),
        ]);
        expect(afterMidnight, [
          (DateTime(2026, 11, 25), CalculationDayLabel.date),
        ]);
      });
    });

    test('the check is not made before midnight: one minute before it, '
        'the section is still headed Today', () {
      fakeAsync((async) {
        final (:bloc, sessions: _) = listedInsideFakeAsync(async);

        clock.set(nextMorning);
        async.elapse(const Duration(minutes: 14));
        final beforeMidnight = headingsOf(bloc.state);
        closeInsideFakeAsync(async, bloc);

        expect(beforeMidnight, [
          (DateTime(2026, 11, 25), CalculationDayLabel.today),
        ]);
      });
    });

    test('the check repeats every midnight: a session banked the next day '
        'is headed Today that day and by its date after the next midnight', () {
      fakeAsync((async) {
        final (:bloc, :sessions) = listedInsideFakeAsync(async);
        clock.set(DateTime(2026, 11, 26, 0, 0, 1));
        async.elapse(const Duration(minutes: 15));
        sessions.now = DateTime(2026, 11, 26, 9);
        clock.set(DateTime(2026, 11, 26, 9));
        sessions.bankSession(typedTape('2 + 2 ='));
        async.flushMicrotasks();
        final secondDay = headingsOf(bloc.state);

        clock.set(DateTime(2026, 11, 27, 0, 0, 1));
        async.elapse(const Duration(hours: 15));
        final thirdDay = headingsOf(bloc.state);
        closeInsideFakeAsync(async, bloc);

        expect(secondDay, [
          (DateTime(2026, 11, 26), CalculationDayLabel.today),
          (DateTime(2026, 11, 25), CalculationDayLabel.date),
        ]);
        expect(thirdDay, [
          (DateTime(2026, 11, 26), CalculationDayLabel.date),
          (DateTime(2026, 11, 25), CalculationDayLabel.date),
        ]);
      });
    });

    test('the check repeats every midnight with no change to the list: a '
        'session banked while the phone\'s clock ran a day ahead is headed '
        'by its date, then Today on its day, then by its date again', () {
      fakeAsync((async) {
        final (:bloc, :sessions) = listedInsideFakeAsync(async);
        sessions.now = DateTime(2026, 11, 26, 10);
        sessions.bankSession(typedTape('2 + 2 ='));
        async.flushMicrotasks();
        final firstDay = headingsOf(bloc.state);

        clock.set(DateTime(2026, 11, 26, 0, 0, 1));
        async.elapse(const Duration(minutes: 15));
        final secondDay = headingsOf(bloc.state);

        clock.set(DateTime(2026, 11, 27, 0, 0, 1));
        async.elapse(const Duration(days: 1));
        final thirdDay = headingsOf(bloc.state);
        closeInsideFakeAsync(async, bloc);

        expect(firstDay, [
          (DateTime(2026, 11, 26), CalculationDayLabel.date),
          (DateTime(2026, 11, 25), CalculationDayLabel.today),
        ]);
        expect(secondDay, [
          (DateTime(2026, 11, 26), CalculationDayLabel.today),
          (DateTime(2026, 11, 25), CalculationDayLabel.date),
        ]);
        expect(thirdDay, [
          (DateTime(2026, 11, 26), CalculationDayLabel.date),
          (DateTime(2026, 11, 25), CalculationDayLabel.date),
        ]);
      });
    });

    test('a day check sent by the page re-heads the last list at once', () {
      fakeAsync((async) {
        final (:bloc, sessions: _) = listedInsideFakeAsync(async);

        clock.set(nextMorning);
        bloc.add(const CalculationSessionsDayChecked());
        async.flushMicrotasks();
        final headings = headingsOf(bloc.state);
        closeInsideFakeAsync(async, bloc);

        expect(headings, [(DateTime(2026, 11, 25), CalculationDayLabel.date)]);
      });
    });

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a day check before any list is loaded changes nothing',
      build: () => Modular.get<CalculationSessionsBloc>(),
      act: (bloc) => bloc.add(const CalculationSessionsDayChecked()),
      expect: () => const <CalculationSessionsState>[],
    );

    test('once the bloc is closed no midnight check is left to reach it, '
        'after two changes to the list too: the section is still headed Today '
        'two days on', () {
      fakeAsync((async) {
        final (:bloc, :sessions) = listedInsideFakeAsync(async);
        sessions.bankSession(typedTape('2 + 2 ='));
        async.flushMicrotasks();
        closeInsideFakeAsync(async, bloc);
        final checksLeft = async.pendingTimers.length;

        clock.set(DateTime(2026, 11, 27, 8));
        async.elapse(const Duration(days: 2));

        expect(checksLeft, 0);
        expect(headingsOf(bloc.state), [
          (DateTime(2026, 11, 25), CalculationDayLabel.today),
        ]);
      });
    });
  });

  group('CalculationSessionsBloc – what a row reads', () {
    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a finished session reads its result, or its title when it has one; '
      'an unfinished one reads the tape as typed, or its title, and is '
      'marked Not finished',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () async {
        await banked('3 × 4 =', at: threeDaysAgo);
        await banked('5 × 5 =', at: yesterday, title: 'Deck');
        await banked('1 2 × 5 +', at: today.subtract(const Duration(hours: 1)));
        await banked('7 +', at: today, title: 'Fence');
      },
      act: (bloc) => bloc.add(const CalculationSessionsWatchStarted()),
      verify: (bloc) {
        final days = (bloc.state as CalculationSessionsLoaded).days;
        expect(
          [for (final day in days) ...day.rows],
          [
            isA<CalculationSessionRow>()
                .having((row) => row.name, 'name', 'Fence')
                .having((row) => row.isNotFinished, 'isNotFinished', isTrue),
            isA<CalculationSessionRow>()
                .having((row) => row.name, 'name', '12 × 5 +')
                .having((row) => row.isNotFinished, 'isNotFinished', isTrue),
            isA<CalculationSessionRow>()
                .having((row) => row.name, 'name', 'Deck')
                .having((row) => row.isNotFinished, 'isNotFinished', isFalse),
            isA<CalculationSessionRow>()
                .having((row) => row.name, 'name', '12')
                .having((row) => row.isNotFinished, 'isNotFinished', isFalse),
          ],
        );
      },
    );
  });

  group('CalculationSessionsBloc – a row with nothing to read', () {
    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'an unfinished session with no title whose tape cannot be read has no '
      'name, so its row reads Not finished alone (term 2.19)',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () async {
        await banked('7 +', at: today);
        database.tables.remove('calculator_tapes');
      },
      act: (bloc) => bloc.add(const CalculationSessionsWatchStarted()),
      verify: (bloc) {
        final row = (bloc.state as CalculationSessionsLoaded).days.single.rows;
        expect(row.single.name, isNull);
        expect(row.single.isNotFinished, isTrue);
      },
    );
  });

  group('CalculationSessionsBloc – the watch', () {
    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a tape banked in the calculator after the watch started joins the '
      'list without a restart (acceptance criterion 1)',
      build: () => Modular.get<CalculationSessionsBloc>(),
      act: (bloc) async {
        bloc.add(const CalculationSessionsWatchStarted());
        await listed(bloc);
        await banked('3 × 4 =', at: today);
      },
      skip: 2,
      expect: () => [
        isA<CalculationSessionsLoaded>().having(namesByDay, 'names by day', [
          ['12'],
        ]),
      ],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a restart keeps the last list on screen while it loads',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: (bloc) async {
        bloc.add(const CalculationSessionsWatchStarted());
        await listed(bloc);
        bloc.add(const CalculationSessionsWatchStarted());
      },
      skip: 1,
      expect: () => [
        isA<CalculationSessionsLoaded>(),
        isA<CalculationSessionsLoading>().having(namesByDay, 'names by day', [
          ['12'],
        ]),
        isA<CalculationSessionsLoaded>(),
      ],
    );

    test('a restart drops the watch it replaces, so once the bloc is '
        'closed no watch is left on the store', () async {
      await banked('3 × 4 =', at: today);
      final bloc = Modular.get<CalculationSessionsBloc>()
        ..add(const CalculationSessionsWatchStarted());
      await listed(bloc);
      bloc.add(const CalculationSessionsWatchStarted());
      await listed(bloc);
      expect(database.isWatched, isTrue);

      await bloc.close();

      expect(database.isWatched, isFalse);
    });

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a sign-out while the list is shown empties it',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: (bloc) async {
        bloc.add(const CalculationSessionsWatchStarted());
        await listed(bloc);
        supabase
          ..setInternalUserId(null)
          ..setCurrentUser(null);
      },
      skip: 2,
      expect: () => const [CalculationSessionsLoaded([])],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'with nobody signed in the list is empty',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () async {
        await banked('3 × 4 =', at: today);
        supabase.setInternalUserId(null);
      },
      act: (bloc) => bloc.add(const CalculationSessionsWatchStarted()),
      expect: () => const [
        CalculationSessionsLoading(),
        CalculationSessionsLoaded([]),
      ],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a watch that fails before any list says so with nothing known',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => database.readError = StateError('disk gone'),
      act: (bloc) => bloc.add(const CalculationSessionsWatchStarted()),
      expect: () => const [
        CalculationSessionsLoading(),
        CalculationSessionsError(),
      ],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a watch that fails after a list keeps the last list on screen',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () async {
        await banked('3 × 4 =', at: today);
        await banked('2 + 2 =', at: today);
      },
      act: (bloc) async {
        bloc.add(const CalculationSessionsWatchStarted());
        await listed(bloc);
        database.readError = StateError('disk gone');
        database.notifyChanged('calculator_sessions');
        await bloc.stream.firstWhere(
          (state) => state is CalculationSessionsError,
        );
      },
      skip: 2,
      expect: () => [
        isA<CalculationSessionsError>().having(namesByDay, 'names by day', [
          ['4', '12'],
        ]),
      ],
    );
  });

  group('CalculationSessionsBloc – opening a session', () {
    Future<String> openFirstRow(CalculationSessionsBloc bloc) async {
      bloc.add(const CalculationSessionsWatchStarted());
      final id = (await listed(bloc)).days.single.rows.single.sessionId;
      bloc.add(CalculationSessionOpened(id));
      return id;
    }

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'opening a listed session answers Opening with its id and is back on '
      'the list at once',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: openFirstRow,
      skip: 2,
      expect: () => [
        isA<CalculationSessionsOpening>()
            .having(
              (state) => state.sessionId,
              'sessionId',
              onlyStoredSessionId(),
            )
            .having(namesByDay, 'names by day', [
              ['12'],
            ]),
        isA<CalculationSessionsLoaded>().having(namesByDay, 'names by day', [
          ['12'],
        ]),
      ],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a second tap while the opened session is still open opens nothing; '
      'once it is left a tap opens again',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: (bloc) async {
        final id = await openFirstRow(bloc);
        bloc
          ..add(CalculationSessionOpened(id))
          ..add(const CalculationSessionOpenEnded())
          ..add(CalculationSessionOpened(id));
      },
      skip: 2,
      expect: () => [
        isA<CalculationSessionsOpening>(),
        isA<CalculationSessionsLoaded>(),
        isA<CalculationSessionsOpening>(),
        isA<CalculationSessionsLoaded>(),
      ],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a restart frees the taps held by a session opened before it',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: (bloc) async {
        final id = await openFirstRow(bloc);
        await listed(bloc);
        bloc.add(const CalculationSessionsWatchStarted());
        await listed(bloc);
        bloc.add(CalculationSessionOpened(id));
      },
      skip: 4,
      expect: () => [
        isA<CalculationSessionsLoading>(),
        isA<CalculationSessionsLoaded>(),
        isA<CalculationSessionsOpening>(),
        isA<CalculationSessionsLoaded>(),
      ],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a tap after the watch failed opens the session and keeps the error',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: (bloc) async {
        bloc.add(const CalculationSessionsWatchStarted());
        final id = (await listed(bloc)).days.single.rows.single.sessionId;
        database.readError = StateError('disk gone');
        database.notifyChanged('calculator_sessions');
        await bloc.stream.firstWhere(
          (state) => state is CalculationSessionsError,
        );
        bloc.add(CalculationSessionOpened(id));
      },
      skip: 3,
      expect: () => [
        isA<CalculationSessionsOpening>(),
        isA<CalculationSessionsError>().having(namesByDay, 'names by day', [
          ['12'],
        ]),
      ],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a tap during a restart opens the session and stays loading over the '
      'last list',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: (bloc) async {
        bloc.add(const CalculationSessionsWatchStarted());
        final id = (await listed(bloc)).days.single.rows.single.sessionId;
        bloc
          ..add(const CalculationSessionsWatchStarted())
          ..add(CalculationSessionOpened(id));
      },
      skip: 2,
      expect: () => [
        isA<CalculationSessionsLoading>(),
        isA<CalculationSessionsOpening>(),
        isA<CalculationSessionsLoading>().having(namesByDay, 'names by day', [
          ['12'],
        ]),
        isA<CalculationSessionsLoaded>(),
      ],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'opening an id the list does not hold does nothing',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: (bloc) async {
        bloc.add(const CalculationSessionsWatchStarted());
        await listed(bloc);
        bloc.add(const CalculationSessionOpened('session-gone'));
      },
      skip: 2,
      expect: () => const <CalculationSessionsState>[],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'opening before any list arrived does nothing',
      build: () => Modular.get<CalculationSessionsBloc>(),
      act: (bloc) => bloc.add(const CalculationSessionOpened('session-1')),
      expect: () => const <CalculationSessionsState>[],
    );
  });

  group('CalculationSessionsBloc – search', () {
    Future<void> bankThree() async {
      await banked('3 × 4 =', at: threeDaysAgo);
      await banked('2 + 2 =', at: yesterday, title: 'Drywall ceiling');
      await banked('1 2 ft', at: today);
    }

    Future<CalculationSessionsLoaded> watchedAndListed(
      CalculationSessionsBloc bloc,
    ) {
      bloc.add(const CalculationSessionsWatchStarted());
      return listed(bloc);
    }

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'lists only the sessions whose title or result text contains the '
      'query, whatever the case, and keeps their sections',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: bankThree,
      act: (bloc) async {
        await watchedAndListed(bloc);
        bloc.add(const CalculationSessionsSearchChanged('DRYWALL'));
        bloc.add(const CalculationSessionsSearchChanged('12'));
      },
      skip: 2,
      expect: () => [
        isA<CalculationSessionsLoaded>()
            .having((state) => state.query, 'query', 'DRYWALL')
            .having(
              (state) => state.days.single.day,
              'section',
              DateTime(2026, 11, 24),
            )
            .having(namesByDay, 'names by day', [
              ['Drywall ceiling'],
            ]),
        isA<CalculationSessionsLoaded>()
            .having((state) => state.query, 'query', '12')
            .having(
              (state) => state.days.single.day,
              'section',
              DateTime(2026, 11, 22),
            )
            .having(namesByDay, 'names by day', [
              ['12'],
            ]),
      ],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a query nothing matches lists no section under that query, and '
      'clearing it brings every session back (acceptance criterion 2)',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: bankThree,
      act: (bloc) async {
        await watchedAndListed(bloc);
        bloc.add(const CalculationSessionsSearchChanged('  joists '));
        bloc.add(const CalculationSessionsSearchChanged('  '));
      },
      skip: 2,
      expect: () => [
        const CalculationSessionsLoaded([], query: 'joists'),
        isA<CalculationSessionsLoaded>()
            .having((state) => state.query, 'query', '')
            .having((state) => state.days, 'days', hasLength(3)),
      ],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a tape banked while a query is typed joins the list only when it '
      'matches',
      build: () => Modular.get<CalculationSessionsBloc>(),
      act: (bloc) async {
        await watchedAndListed(bloc);
        bloc.add(const CalculationSessionsSearchChanged('25'));
        await bloc.stream.firstWhere((state) => state.query == '25');
        await banked('3 × 4 =', at: today);
        await banked('5 × 5 =', at: today);
      },
      skip: 3,
      // The 12 leaves the filtered list empty as it was, so the next
      // state is the 25's.
      expect: () => [
        isA<CalculationSessionsLoaded>().having(namesByDay, 'names by day', [
          ['25'],
        ]),
      ],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a query typed before any list arrived waits for the list and '
      'filters it',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: bankThree,
      act: (bloc) {
        bloc.add(const CalculationSessionsSearchChanged('4'));
        bloc.add(const CalculationSessionsWatchStarted());
      },
      expect: () => [
        const CalculationSessionsLoading(),
        isA<CalculationSessionsLoaded>()
            .having((state) => state.query, 'query', '4')
            .having(namesByDay, 'names by day', [
              ['Drywall ceiling'],
            ]),
      ],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'opening a matched session keeps the query on both states',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: bankThree,
      act: (bloc) async {
        await watchedAndListed(bloc);
        bloc.add(const CalculationSessionsSearchChanged('drywall'));
        final filtered =
            await bloc.stream.firstWhere((state) => state.query == 'drywall')
                as CalculationSessionsLoaded;
        bloc.add(
          CalculationSessionOpened(filtered.days.single.rows.single.sessionId),
        );
      },
      skip: 3,
      expect: () => [
        isA<CalculationSessionsOpening>().having(
          (state) => state.query,
          'query',
          'drywall',
        ),
        isA<CalculationSessionsLoaded>()
            .having((state) => state.query, 'query', 'drywall')
            .having((state) => state.days, 'days', hasLength(1)),
      ],
    );

    Future<void> failTheWatch(CalculationSessionsBloc bloc) async {
      final failed = bloc.stream.firstWhere(
        (state) => state is CalculationSessionsError,
      );
      database.readError = StateError('disk gone');
      database.notifyChanged('calculator_sessions');
      await failed;
    }

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a query typed after the watch failed filters the last list and keeps '
      'the error, and clearing it brings the last list back under the error',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: bankThree,
      act: (bloc) async {
        await watchedAndListed(bloc);
        await failTheWatch(bloc);
        bloc.add(const CalculationSessionsSearchChanged('drywall'));
        bloc.add(const CalculationSessionsSearchChanged(''));
      },
      skip: 3,
      expect: () => [
        isA<CalculationSessionsError>()
            .having((state) => state.query, 'query', 'drywall')
            .having(namesByDay, 'names by day', [
              ['Drywall ceiling'],
            ]),
        isA<CalculationSessionsError>()
            .having((state) => state.query, 'query', '')
            .having((state) => state.days, 'days', hasLength(3)),
      ],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a watch that fails, and one started again, keep the query with the '
      'filtered list',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: bankThree,
      act: (bloc) async {
        await watchedAndListed(bloc);
        bloc.add(const CalculationSessionsSearchChanged('drywall'));
        await bloc.stream.firstWhere((state) => state.query == 'drywall');
        await failTheWatch(bloc);
        database.readError = null;
        await watchedAndListed(bloc);
      },
      skip: 3,
      expect: () => [
        for (final matcher in [
          isA<CalculationSessionsError>(),
          isA<CalculationSessionsLoading>(),
          isA<CalculationSessionsLoaded>(),
        ])
          matcher.having((state) => state.query, 'query', 'drywall').having(
            namesByDay,
            'names by day',
            [
              ['Drywall ceiling'],
            ],
          ),
      ],
    );
  });

  group('CalculationSessionsBloc – rename', () {
    Future<CalculationSessionsLoaded> watchedAndListed(
      CalculationSessionsBloc bloc,
    ) {
      bloc.add(const CalculationSessionsWatchStarted());
      return listed(bloc);
    }

    String onlyId(CalculationSessionsLoaded loaded) =>
        loaded.days.single.rows.single.sessionId;

    TypeMatcher<CalculationSessionsRenameEnded> renameEnded(
      CalculationSessionRenameOutcome outcome,
    ) => isA<CalculationSessionsRenameEnded>().having(
      (state) => state.outcome,
      'outcome',
      outcome,
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a rename gives the session the trimmed name, reports done and the '
      'watch shows the new name',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: (bloc) async {
        final loaded = await watchedAndListed(bloc);
        bloc.add(CalculationSessionRenamed(onlyId(loaded), '  Deck joists '));
      },
      skip: 2,
      expect: () => [
        renameEnded(CalculationSessionRenameOutcome.done),
        isA<CalculationSessionsLoaded>(),
        isA<CalculationSessionsLoaded>().having(namesByDay, 'names by day', [
          ['Deck joists'],
        ]),
      ],
    );

    for (final (title, outcome) in [
      ('Deck', CalculationSessionRenameOutcome.done),
      ('12', CalculationSessionRenameOutcome.done),
      (' ', CalculationSessionRenameOutcome.emptyName),
    ]) {
      var renamed = '';
      blocTest<CalculationSessionsBloc, CalculationSessionsState>(
        'a rename to "$title" ends naming the save it answers',
        build: () => Modular.get<CalculationSessionsBloc>(),
        setUp: () async {
          await banked('5 × 5 =', at: yesterday);
          await banked('3 × 4 =', at: today);
        },
        act: (bloc) async {
          final loaded = await watchedAndListed(bloc);
          renamed = loaded.days.first.rows.single.sessionId;
          bloc.add(CalculationSessionRenamed(renamed, title));
        },
        verify: (bloc) => expect(renamed, isNotEmpty),
        expect: () => containsOnce(
          renameEnded(outcome).having(
            (state) => state.request,
            'request',
            CalculationSessionRenamed(renamed, title),
          ),
        ),
      );
    }

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'an empty name, spaces included, is refused before the store sees it',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: (bloc) async {
        final loaded = await watchedAndListed(bloc);
        bloc.add(CalculationSessionRenamed(onlyId(loaded), '   '));
      },
      skip: 2,
      expect: () => [
        renameEnded(CalculationSessionRenameOutcome.emptyName),
        isA<CalculationSessionsLoaded>(),
      ],
      verify: (_) {
        expect(database.tables['calculator_sessions'], [
          containsPair('title', isNull),
        ]);
      },
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a name the row already reads is done with no write, spaces around it '
      'included, so an untitled session keeps no title',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: (bloc) async {
        final loaded = await watchedAndListed(bloc);
        database.writeError = StateError('disk full');
        bloc.add(CalculationSessionRenamed(onlyId(loaded), ' 12 '));
      },
      skip: 2,
      expect: () => [
        renameEnded(CalculationSessionRenameOutcome.done),
        isA<CalculationSessionsLoaded>().having(namesByDay, 'names by day', [
          ['12'],
        ]),
      ],
      verify: (_) {
        expect(database.tables['calculator_sessions'], [
          containsPair('title', isNull),
        ]);
      },
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a session takes a name another session already has, and only it changes',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () async {
        await banked('3 × 4 =', at: yesterday, title: 'Deck');
        await banked('5 × 5 =', at: today);
      },
      act: (bloc) async {
        final loaded = await watchedAndListed(bloc);
        final newest = loaded.days.first.rows.single.sessionId;
        bloc.add(CalculationSessionRenamed(newest, 'Deck'));
      },
      skip: 4,
      expect: () => [
        isA<CalculationSessionsLoaded>().having(namesByDay, 'names by day', [
          ['Deck'],
          ['Deck'],
        ]),
      ],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a rename before the first list arrives reaches the store and ends over '
      'an empty list, then goes back to loading',
      build: () => Modular.get<CalculationSessionsBloc>(),
      act: (bloc) async {
        final session = await banked('3 × 4 =', at: today);
        bloc.add(CalculationSessionRenamed(session.id, 'Deck'));
      },
      expect: () => [
        renameEnded(
          CalculationSessionRenameOutcome.done,
        ).having((state) => state.days, 'days', isEmpty),
        const CalculationSessionsLoading(),
      ],
      verify: (_) {
        expect(database.tables['calculator_sessions'], [
          containsPair('title', 'Deck'),
        ]);
      },
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a rename the store refuses, or of a session that is gone, reports '
      'failed and keeps the list',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: (bloc) async {
        final loaded = await watchedAndListed(bloc);
        bloc.add(const CalculationSessionRenamed('session-gone', 'Deck'));
        await listed(bloc);
        database.writeError = StateError('disk full');
        bloc.add(CalculationSessionRenamed(onlyId(loaded), 'Deck'));
      },
      skip: 2,
      expect: () => [
        renameEnded(CalculationSessionRenameOutcome.failed),
        isA<CalculationSessionsLoaded>(),
        renameEnded(CalculationSessionRenameOutcome.failed),
        isA<CalculationSessionsLoaded>().having(namesByDay, 'names by day', [
          ['12'],
        ]),
      ],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a renamed session joins a search for its new name and leaves one it '
      'no longer matches, and the query stays on the state in between',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today, title: 'Deck'),
      act: (bloc) async {
        final loaded = await watchedAndListed(bloc);
        bloc.add(const CalculationSessionsSearchChanged('deck'));
        await bloc.stream.firstWhere((state) => state.query == 'deck');
        bloc.add(CalculationSessionRenamed(onlyId(loaded), 'Fence'));
        await bloc.stream.firstWhere(
          (state) =>
              state == const CalculationSessionsLoaded([], query: 'deck'),
        );
        bloc.add(const CalculationSessionsSearchChanged('fence'));
      },
      skip: 3,
      expect: () => [
        renameEnded(
          CalculationSessionRenameOutcome.done,
        ).having((state) => state.query, 'query', 'deck'),
        isA<CalculationSessionsLoaded>().having(namesByDay, 'names by day', [
          ['Deck'],
        ]),
        const CalculationSessionsLoaded([], query: 'deck'),
        isA<CalculationSessionsLoaded>().having(namesByDay, 'names by day', [
          ['Fence'],
        ]),
      ],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a rename refused after the watch failed keeps the error over the '
      'last list',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: (bloc) async {
        final loaded = await watchedAndListed(bloc);
        final failed = bloc.stream.firstWhere(
          (state) => state is CalculationSessionsError,
        );
        database.readError = StateError('disk gone');
        database.notifyChanged('calculator_sessions');
        await failed;
        bloc.add(CalculationSessionRenamed(onlyId(loaded), 'Deck'));
      },
      skip: 3,
      expect: () => [
        renameEnded(CalculationSessionRenameOutcome.failed),
        isA<CalculationSessionsError>().having(namesByDay, 'names by day', [
          ['12'],
        ]),
      ],
    );

    Future<void> savesEnded(CalculationSessionsBloc bloc, int count) => bloc
        .stream
        .where(
          (state) =>
              state is CalculationSessionsRenameEnded &&
              state.outcome != CalculationSessionRenameOutcome.emptyName,
        )
        .take(count)
        .drain<void>();

    // An empty name is answered at once and in its turn, so its answer says
    // that the store was asked for every Save sent before it.
    Future<void> theStoreWasAsked(CalculationSessionsBloc bloc, String id) {
      final answered = bloc.stream.firstWhere(
        (state) =>
            state is CalculationSessionsRenameEnded &&
            state.outcome == CalculationSessionRenameOutcome.emptyName,
      );
      bloc.add(CalculationSessionRenamed(id, ''));
      return answered;
    }

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'Save with the name the row still reads is written while an earlier '
      'Save of the same session is: Deck, then 12, reads 12',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: (bloc) async {
        final id = onlyId(await watchedAndListed(bloc));
        final written = Completer<void>();
        final ended = savesEnded(bloc, 2);
        database.writeGate = written.future;
        bloc.add(CalculationSessionRenamed(id, 'Deck'));
        bloc.add(CalculationSessionRenamed(id, '12'));
        await theStoreWasAsked(bloc, id);
        written.complete();
        await ended;
      },
      verify: (_) {
        expect(database.tables['calculator_sessions'], [
          containsPair('title', '12'),
        ]);
      },
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'of three Saves of one session the last one wins, also when it comes '
      'after the first is written and before the second is: Deck, Fence, '
      'then Deck reads Deck',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: (bloc) async {
        final id = onlyId(await watchedAndListed(bloc));
        final firstWritten = Completer<void>();
        final secondWritten = Completer<void>();
        final ended = savesEnded(bloc, 3);
        final readsDeck = bloc.stream.firstWhere(
          (state) => '${namesByDay(state)}' == '[[Deck]]',
        );
        database.writeGate = firstWritten.future;
        bloc.add(CalculationSessionRenamed(id, 'Deck'));
        await theStoreWasAsked(bloc, id);
        database.writeGate = secondWritten.future;
        bloc.add(CalculationSessionRenamed(id, 'Fence'));
        await theStoreWasAsked(bloc, id);
        firstWritten.complete();
        await readsDeck;
        bloc.add(CalculationSessionRenamed(id, 'Deck'));
        await theStoreWasAsked(bloc, id);
        secondWritten.complete();
        await ended;
      },
      verify: (_) {
        expect(database.tables['calculator_sessions'], [
          containsPair('title', 'Deck'),
        ]);
      },
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a name the row already reads is done at once while another session is '
      'being renamed',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () async {
        await banked('5 × 5 =', at: yesterday);
        await banked('3 × 4 =', at: today);
      },
      act: (bloc) async {
        final loaded = await watchedAndListed(bloc);
        final newest = loaded.days.first.rows.single.sessionId;
        final older = loaded.days.last.rows.single.sessionId;
        final written = Completer<void>();
        final ended = savesEnded(bloc, 2);
        database.writeGate = written.future;
        bloc.add(CalculationSessionRenamed(newest, 'Deck'));
        final unchanged = savesEnded(bloc, 1);
        bloc.add(CalculationSessionRenamed(older, '25'));
        await unchanged;
        written.complete();
        await ended;
      },
      verify: (_) {
        expect(
          database.tables['calculator_sessions'],
          unorderedEquals([
            containsPair('title', isNull),
            containsPair('title', 'Deck'),
          ]),
        );
      },
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'once a rename is written, or refused, Save with the name the row reads '
      'writes nothing again',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: (bloc) async {
        final id = onlyId(await watchedAndListed(bloc));
        final refused = savesEnded(bloc, 1);
        database.writeError = StateError('disk full');
        bloc.add(CalculationSessionRenamed(id, 'Deck'));
        await refused;
        bloc.add(CalculationSessionRenamed(id, '12'));
      },
      skip: 4,
      expect: () => [
        renameEnded(CalculationSessionRenameOutcome.done),
        isA<CalculationSessionsLoaded>().having(namesByDay, 'names by day', [
          ['12'],
        ]),
      ],
    );
  });

  group('CalculationSessionsBloc – delete', () {
    Future<CalculationSessionsLoaded> watchedAndListed(
      CalculationSessionsBloc bloc,
    ) {
      bloc.add(const CalculationSessionsWatchStarted());
      return listed(bloc);
    }

    String onlyId(CalculationSessionsLoaded loaded) =>
        loaded.days.single.rows.single.sessionId;

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a delete takes the session and its tape off the phone, so the list '
      'and a matching search lose it (acceptance criterion 1)',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () async {
        await banked('3 × 4 =', at: today);
        await banked('5 × 5 =', at: today);
      },
      act: (bloc) async {
        await watchedAndListed(bloc);
        bloc.add(const CalculationSessionsSearchChanged('12'));
        final filtered =
            await bloc.stream.firstWhere((state) => state.query == '12')
                as CalculationSessionsLoaded;
        bloc.add(CalculationSessionDeleted(onlyId(filtered), name: '12'));
        await bloc.stream.firstWhere(
          (state) => state == const CalculationSessionsLoaded([], query: '12'),
        );
        bloc.add(const CalculationSessionsSearchChanged(''));
      },
      skip: 3,
      expect: () => [
        const CalculationSessionsLoaded([], query: '12'),
        isA<CalculationSessionsLoaded>().having(namesByDay, 'names by day', [
          ['25'],
        ]),
      ],
      verify: (_) {
        expect(database.tables['calculator_sessions'], hasLength(1));
        expect(database.tables['calculator_tapes'], [
          containsPair('session_id', onlyStoredSessionId()),
        ]);
      },
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a delete the store refuses names the session, keeps the query and '
      'keeps the row, and one of a session that is gone says nothing',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: (bloc) async {
        final loaded = await watchedAndListed(bloc);
        bloc.add(const CalculationSessionsSearchChanged('1'));
        bloc.add(const CalculationSessionDeleted('session-gone', name: 'Deck'));
        database.writeError = StateError('disk full');
        bloc.add(CalculationSessionDeleted(onlyId(loaded), name: '12'));
      },
      skip: 3,
      expect: () => [
        isA<CalculationSessionsDeleteFailed>()
            .having((state) => state.name, 'name', '12')
            .having((state) => state.query, 'query', '1'),
        isA<CalculationSessionsLoaded>()
            .having((state) => state.query, 'query', '1')
            .having(namesByDay, 'names by day', [
              ['12'],
            ]),
      ],
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'Delete twice on one row while the store is slow deletes it and says '
      'nothing the second time',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: (bloc) async {
        final id = onlyId(await watchedAndListed(bloc));
        final written = Completer<void>();
        database.writeGate = written.future;
        bloc
          ..add(CalculationSessionDeleted(id, name: '12'))
          ..add(CalculationSessionDeleted(id, name: '12'));
        written.complete();
      },
      skip: 2,
      expect: () => [const CalculationSessionsLoaded([])],
      verify: (_) => expect(database.tables['calculator_sessions'], isEmpty),
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a delete before the first list arrives reaches the store and says '
      'nothing',
      build: () => Modular.get<CalculationSessionsBloc>(),
      act: (bloc) async {
        final session = await banked('3 × 4 =', at: today);
        bloc.add(CalculationSessionDeleted(session.id, name: '12'));
      },
      expect: () => const <CalculationSessionsState>[],
      verify: (_) => expect(database.tables['calculator_sessions'], isEmpty),
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a delete the store refuses before the first list arrives is told over '
      'an empty list, then goes back to loading',
      build: () => Modular.get<CalculationSessionsBloc>(),
      act: (bloc) async {
        final session = await banked('3 × 4 =', at: today);
        database.writeError = StateError('disk full');
        bloc.add(CalculationSessionDeleted(session.id, name: '12'));
      },
      expect: () => [
        isA<CalculationSessionsDeleteFailed>()
            .having((state) => state.name, 'name', '12')
            .having((state) => state.days, 'days', isEmpty),
        const CalculationSessionsLoading(),
      ],
      verify: (_) =>
          expect(database.tables['calculator_sessions'], hasLength(1)),
    );

    blocTest<CalculationSessionsBloc, CalculationSessionsState>(
      'a delete that fails after the watch failed keeps the error over the '
      'last list',
      build: () => Modular.get<CalculationSessionsBloc>(),
      setUp: () => banked('3 × 4 =', at: today),
      act: (bloc) async {
        final loaded = await watchedAndListed(bloc);
        final failed = bloc.stream.firstWhere(
          (state) => state is CalculationSessionsError,
        );
        database.readError = StateError('disk gone');
        database.notifyChanged('calculator_sessions');
        await failed;
        bloc.add(CalculationSessionDeleted(onlyId(loaded), name: '12'));
      },
      skip: 3,
      expect: () => [
        isA<CalculationSessionsDeleteFailed>(),
        isA<CalculationSessionsError>().having(namesByDay, 'names by day', [
          ['12'],
        ]),
      ],
    );
  });
}
