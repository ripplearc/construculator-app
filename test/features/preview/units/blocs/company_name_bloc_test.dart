import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/presentation/bloc/company_name_bloc/company_name_bloc.dart';
import 'package:construculator/features/preview/testing/fake_markup_lines_repository.dart';
import 'package:construculator/features/preview/testing/fake_sent_estimate_repository.dart';
import 'package:construculator/libraries/company/domain/repositories/company_letterhead_repository.dart';
import 'package:construculator/libraries/company/testing/fake_company_letterhead_repository.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/start_test_session.dart';
import '../../company_name_phone.dart';
import '../../preview_test_module.dart';

void main() {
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
    startTestSession();
    fakeCompany = FakeCompanyLetterheadRepository();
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

  CompanyNameBloc build() => Modular.get<CompanyNameBloc>();

  blocTest<CompanyNameBloc, CompanyNameState>(
    'does not save an unchanged name',
    build: build,
    act: (bloc) => bloc
      ..add(
        const CompanyNameStarted(estimateId: 'e1', savedName: 'Rivera Drywall'),
      )
      ..add(const CompanyNameSaveRequested()),
    verify: (_) => expect(savedAccountNames(phone), isEmpty),
  );

  blocTest<CompanyNameBloc, CompanyNameState>(
    'saves once when Save is asked for twice',
    build: build,
    act: (bloc) => bloc
      ..add(const CompanyNameChanged('Rivera Drywall'))
      ..add(const CompanyNameSaveRequested())
      ..add(const CompanyNameSaveRequested()),
    verify: (_) => expect(savedAccountNames(phone), ['Rivera Drywall']),
  );

  blocTest<CompanyNameBloc, CompanyNameState>(
    'lists the other drafts that get the name',
    build: () {
      phone.stubGetAll(
        'SELECT id, estimate_name, prepared_for_name, company_name, '
        'updated_at FROM cost_estimates WHERE creator_user_id = ? OR id = ?',
        [
          for (final id in ['e1', 'e2'])
            {
              'id': id,
              'estimate_name': 'Estimate $id',
              'updated_at': '2026-12-01 10:00:00.000Z',
            },
        ],
      );
      return build();
    },
    act: (bloc) => bloc.add(const CompanyNameStarted(estimateId: 'e1')),
    verify: (bloc) => expect(bloc.state.drafts.map((d) => d.id), ['e2']),
  );

  blocTest<CompanyNameBloc, CompanyNameState>(
    'shows no list when the drafts cannot be read',
    build: () {
      phone.getAllError = Exception('disk');
      return build();
    },
    act: (bloc) => bloc.add(const CompanyNameStarted(estimateId: 'e1')),
    verify: (bloc) => expect(bloc.state.drafts, isEmpty),
  );

  blocTest<CompanyNameBloc, CompanyNameState>(
    'reports a failed save and keeps the text',
    build: () {
      phone.writeTransactionError = Exception('disk');
      return build();
    },
    act: (bloc) => bloc
      ..add(const CompanyNameChanged('Rivera'))
      ..add(const CompanyNameSaveRequested()),
    skip: 2,
    expect: () => const [
      CompanyNameState(text: 'Rivera', status: CompanyNameStatus.failed),
    ],
  );

  blocTest<CompanyNameBloc, CompanyNameState>(
    'does not report as saved text typed while the save was running',
    build: build,
    act: (bloc) async {
      final hold = Completer<void>();
      fakeCompany.hold = hold;
      bloc
        ..add(const CompanyNameChanged('Rivera'))
        ..add(const CompanyNameSaveRequested());
      await bloc.stream.firstWhere(
        (state) => state.status == CompanyNameStatus.saving,
      );
      bloc.add(const CompanyNameChanged('Rivera Drywall'));
      await bloc.stream.firstWhere((state) => state.text == 'Rivera Drywall');
      hold.complete();
    },
    verify: (bloc) {
      expect(bloc.state.savedName, 'Rivera');
      expect(bloc.state.text, 'Rivera Drywall');
      expect(bloc.state.status, CompanyNameStatus.editing);
      expect(bloc.state.change?.name, 'Rivera');
    },
  );

  blocTest<CompanyNameBloc, CompanyNameState>(
    'saves on the estimate the sheet was opened from',
    build: build,
    act: (bloc) => bloc
      ..add(const CompanyNameStarted(estimateId: 'e1'))
      ..add(const CompanyNameChanged('Rivera'))
      ..add(const CompanyNameSaveRequested()),
    verify: (bloc) => expect(bloc.state.change?.estimateId, 'e1'),
  );

  group('closing during a save', () {
    test('reports the save once, after a second tap on Save too', () async {
      final hold = Completer<void>();
      fakeCompany.hold = hold;
      final bloc = build();
      final reported = bloc.savedChanges.map((change) => change.name).toList();
      final saving = bloc.stream.firstWhere(
        (state) => state.status == CompanyNameStatus.saving,
      );
      bloc
        ..add(const CompanyNameChanged('Rivera'))
        ..add(const CompanyNameSaveRequested())
        ..add(const CompanyNameSaveRequested());
      await saving;

      final closed = bloc.close();
      hold.complete();
      await closed;

      expect(await reported, ['Rivera']);
      expect(savedAccountNames(phone), ['Rivera']);
    });

    test('reports nothing when the save fails', () async {
      final hold = Completer<void>();
      fakeCompany.hold = hold;
      phone.writeTransactionError = Exception('disk');
      final bloc = build();
      final reported = bloc.savedChanges.toList();
      final saving = bloc.stream.firstWhere(
        (state) => state.status == CompanyNameStatus.saving,
      );
      bloc
        ..add(const CompanyNameChanged('Rivera'))
        ..add(const CompanyNameSaveRequested());
      await saving;

      final closed = bloc.close();
      hold.complete();
      await closed;

      expect(await reported, isEmpty);
    });
  });

  test('reports each save once, not again while more text is typed', () async {
    final bloc = build();
    final reported = bloc.savedChanges.map((change) => change.name).toList();
    for (final name in ['Rivera', 'Rivera Drywall']) {
      final saved = bloc.stream.firstWhere(
        (state) => switch (state.change) {
          final change? => change.name == name,
          null => false,
        },
      );
      bloc
        ..add(CompanyNameChanged(name))
        ..add(const CompanyNameSaveRequested());
      await saved;
      bloc.add(CompanyNameChanged('$name and more'));
    }
    await bloc.stream.firstWhere(
      (state) => state.text == 'Rivera Drywall and more',
    );

    await bloc.close();

    expect(await reported, ['Rivera', 'Rivera Drywall']);
  });
}
