import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/preview/domain/entities/company_name_change_entity.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/presentation/bloc/company_name_message_bloc/company_name_message_bloc.dart';
import 'package:construculator/features/preview/testing/fake_markup_lines_repository.dart';
import 'package:construculator/features/preview/testing/fake_sent_estimate_repository.dart';
import 'package:construculator/libraries/company/domain/repositories/company_letterhead_repository.dart';
import 'package:construculator/libraries/company/testing/fake_company_letterhead_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../company_name_phone.dart';
import '../../preview_test_module.dart';

void main() {
  const change = CompanyNameChange(
    estimateId: 'e1',
    name: 'Rivera',
    previousAccountName: null,
    previousName: null,
    otherPreviousNames: {'e2': null},
  );
  const newerChange = CompanyNameChange(
    estimateId: 'e1',
    name: 'Rivera Drywall',
    previousAccountName: null,
    previousName: null,
    otherPreviousNames: {},
  );
  const saved = CompanyNameSaved(change, estimateWasSent: true);

  late FakePowerSyncDatabaseWrapper phone;
  late FakeCompanyLetterheadRepository fakeCompany;

  setUp(() {
    phone = phoneWithCompany();
    Modular.init(
      PreviewTestModule(
        FakeAppBootstrapFactory.create(
          supabaseWrapper: FakeSupabaseWrapper(clock: FakeClockImpl())
            ..setInternalUserId('user-1'),
        ),
        FakeMarkupLinesRepository(),
      ),
    );
    fakeCompany = FakeCompanyLetterheadRepository()
      ..result = const Right('Rivera');
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(phone);
    Modular.replaceInstance<CompanyLetterheadRepository>(fakeCompany);
    Modular.replaceInstance<SentEstimateRepository>(
      FakeSentEstimateRepository(),
    );
  });

  tearDown(() {
    Modular.destroy();
    phone.dispose();
  });

  CompanyNameMessageBloc build() => Modular.get<CompanyNameMessageBloc>();

  group('CompanyNameMessageEvent', () {
    test('a save is told apart by the change and by whether it was sent', () {
      expect(saved, const CompanyNameSaved(change, estimateWasSent: true));
      expect(
        saved,
        isNot(const CompanyNameSaved(newerChange, estimateWasSent: true)),
      );
      expect(
        saved,
        isNot(const CompanyNameSaved(change, estimateWasSent: false)),
      );
    });

    test('a close is told apart by the showing it closes', () {
      expect(
        const CompanyNameMessageClosed(revision: 1),
        const CompanyNameMessageClosed(revision: 1),
      );
      expect(
        const CompanyNameMessageClosed(revision: 1),
        isNot(const CompanyNameMessageClosed()),
      );
    });

    test('Undo and Redo carry nothing to compare', () {
      expect(const CompanyNameUndoRequested().props, isEmpty);
      expect(const CompanyNameRedoRequested().props, isEmpty);
    });
  });

  Future<CompanyNameMessageState> next(
    CompanyNameMessageBloc bloc,
    CompanyNameMessageEvent event,
    bool Function(CompanyNameMessageState) until,
  ) {
    final state = bloc.stream.firstWhere(until);
    bloc.add(event);
    return state;
  }

  Future<void> save(CompanyNameMessageBloc bloc) =>
      next(bloc, saved, (s) => s.change != null);

  blocTest<CompanyNameMessageBloc, CompanyNameMessageState>(
    'shows the saved change with its count',
    build: build,
    act: (bloc) => bloc.add(saved),
    expect: () => const [
      CompanyNameMessageState(
        change: change,
        otherCount: 1,
        estimateWasSent: true,
        revision: 1,
      ),
    ],
  );

  blocTest<CompanyNameMessageBloc, CompanyNameMessageState>(
    'ignores Undo and Redo while no message is shown',
    build: build,
    act: (bloc) => bloc
      ..add(const CompanyNameUndoRequested())
      ..add(const CompanyNameRedoRequested()),
    expect: () => const <CompanyNameMessageState>[],
    verify: (_) => expect(phone.executeCalls, isEmpty),
  );

  blocTest<CompanyNameMessageBloc, CompanyNameMessageState>(
    'ignores Redo before an Undo',
    build: build,
    act: (bloc) async {
      await save(bloc);
      bloc.add(const CompanyNameRedoRequested());
    },
    skip: 1,
    expect: () => const <CompanyNameMessageState>[],
    verify: (_) => expect(phone.executeCalls, isEmpty),
  );

  blocTest<CompanyNameMessageBloc, CompanyNameMessageState>(
    'undoes once, then saves again on Redo',
    build: build,
    act: (bloc) async {
      await save(bloc);
      await next(
        bloc,
        const CompanyNameUndoRequested(),
        (s) => s.isUndone && !s.isBusy,
      );
      bloc.add(const CompanyNameUndoRequested());
      await next(
        bloc,
        const CompanyNameRedoRequested(),
        (s) => !s.isUndone && !s.isBusy,
      );
    },
    verify: (bloc) {
      expect(savedAccountNames(phone), [null, 'Rivera']);
      expect(bloc.state.change?.name, 'Rivera');
      expect(bloc.state.estimateWasSent, isTrue);
      expect(bloc.state.revision, 3);
    },
  );

  blocTest<CompanyNameMessageBloc, CompanyNameMessageState>(
    'keeps offering Undo after it fails',
    build: build,
    act: (bloc) async {
      await save(bloc);
      phone.writeTransactionError = Exception('disk');
      await next(bloc, const CompanyNameUndoRequested(), (s) => s.hasFailed);
    },
    verify: (bloc) {
      expect(bloc.state.isUndone, isFalse);
      expect(bloc.state.isBusy, isFalse);
      expect(bloc.state.otherCount, 1);
      expect(bloc.state.revision, 2);
    },
  );

  blocTest<CompanyNameMessageBloc, CompanyNameMessageState>(
    'keeps offering Redo after it fails, and clears the failure when it works',
    build: build,
    act: (bloc) async {
      await save(bloc);
      await next(
        bloc,
        const CompanyNameUndoRequested(),
        (s) => s.isUndone && !s.isBusy,
      );
      phone.writeTransactionError = Exception('disk');
      final failed = await next(
        bloc,
        const CompanyNameRedoRequested(),
        (s) => s.hasFailed,
      );
      expect(failed.isUndone, isTrue);
      phone.writeTransactionError = null;
      await next(
        bloc,
        const CompanyNameRedoRequested(),
        (s) => !s.isUndone && !s.isBusy,
      );
    },
    verify: (bloc) => expect(bloc.state.hasFailed, isFalse),
  );

  blocTest<CompanyNameMessageBloc, CompanyNameMessageState>(
    'ignores the close that follows a tap on its link',
    build: build,
    act: (bloc) async {
      await save(bloc);
      final done = bloc.stream.firstWhere((s) => s.isUndone && !s.isBusy);
      bloc
        ..add(const CompanyNameUndoRequested())
        ..add(const CompanyNameMessageClosed(revision: 1));
      await done;
      bloc.add(const CompanyNameMessageClosed(revision: 1));
    },
    verify: (bloc) => expect(bloc.state.change, change),
  );

  blocTest<CompanyNameMessageBloc, CompanyNameMessageState>(
    'closes on its close button',
    build: build,
    act: (bloc) async {
      await save(bloc);
      bloc.add(const CompanyNameMessageClosed(revision: 1));
    },
    skip: 1,
    expect: () => const [CompanyNameMessageState(revision: 1)],
  );

  blocTest<CompanyNameMessageBloc, CompanyNameMessageState>(
    'stays closed when another change ends it during an Undo',
    build: build,
    act: (bloc) async {
      await save(bloc);
      final hold = Completer<void>();
      fakeCompany.hold = hold;
      await next(bloc, const CompanyNameUndoRequested(), (s) => s.isBusy);
      await next(
        bloc,
        const CompanyNameMessageClosed(),
        (s) => s.change == null,
      );
      hold.complete();
    },
    verify: (bloc) => expect(bloc.state.change, isNull),
  );

  blocTest<CompanyNameMessageBloc, CompanyNameMessageState>(
    'keeps the message of a new save made during a Redo',
    build: build,
    act: (bloc) async {
      await save(bloc);
      await next(
        bloc,
        const CompanyNameUndoRequested(),
        (s) => s.isUndone && !s.isBusy,
      );
      final hold = Completer<void>();
      fakeCompany.hold = hold;
      await next(bloc, const CompanyNameRedoRequested(), (s) => s.isBusy);
      await next(
        bloc,
        const CompanyNameSaved(newerChange, estimateWasSent: false),
        (s) => s.change == newerChange,
      );
      hold.complete();
    },
    verify: (bloc) {
      expect(bloc.state.change, newerChange);
      expect(bloc.state.revision, 3);
    },
  );

  blocTest<CompanyNameMessageBloc, CompanyNameMessageState>(
    'counts on Redo only the drafts that had another name',
    build: () {
      phone.stubGetAll(
        'SELECT id, estimate_name, prepared_for_name, company_name, '
        'updated_at FROM cost_estimates WHERE creator_user_id = ? OR id = ?',
        [
          for (final (id, name) in [('e2', 'Rivera'), ('e3', 'Old')])
            {
              'id': id,
              'estimate_name': 'Estimate $id',
              'company_name': name,
              'updated_at': '2026-12-01 10:00:00.000Z',
            },
        ],
      );
      return build();
    },
    act: (bloc) async {
      await save(bloc);
      await next(
        bloc,
        const CompanyNameUndoRequested(),
        (s) => s.isUndone && !s.isBusy,
      );
      await next(
        bloc,
        const CompanyNameRedoRequested(),
        (s) => !s.isUndone && !s.isBusy,
      );
    },
    verify: (bloc) => expect(bloc.state.otherCount, 1),
  );
}
