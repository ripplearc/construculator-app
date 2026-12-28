import 'package:construculator/features/preview/domain/entities/company_name_change_entity.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/domain/usecases/save_company_name_usecase.dart';
import 'package:construculator/features/preview/testing/fake_markup_lines_repository.dart';
import 'package:construculator/features/preview/testing/fake_sent_estimate_repository.dart';
import 'package:construculator/libraries/company/domain/repositories/company_letterhead_repository.dart';
import 'package:construculator/libraries/company/domain/types/company_error_type.dart';
import 'package:construculator/libraries/company/testing/fake_company_letterhead_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../company_name_rows.dart';
import '../../../preview_test_module.dart';

void main() {
  late FakePowerSyncDatabaseWrapper phone;
  late FakeSupabaseWrapper supabase;
  late FakeCompanyLetterheadRepository company;
  late FakeSentEstimateRepository sent;

  setUp(() {
    phone = FakePowerSyncDatabaseWrapper();
    supabase = FakeSupabaseWrapper(clock: FakeClockImpl());
    supabase.setInternalUserId('user-1');
    company = FakeCompanyLetterheadRepository();
    sent = FakeSentEstimateRepository();
    Modular.init(
      PreviewTestModule(
        FakeAppBootstrapFactory.create(supabaseWrapper: supabase),
        FakeMarkupLinesRepository(),
      ),
    );
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(phone);
    Modular.replaceInstance<SupabaseWrapper>(supabase);
    Modular.replaceInstance<CompanyLetterheadRepository>(company);
    Modular.replaceInstance<SentEstimateRepository>(sent);
    phone.stubGetAll(companySql, [
      {'id': 'company-1'},
    ]);
  });

  tearDown(() {
    Modular.destroy();
    phone.dispose();
  });

  List<List<Object?>> writes() => [
    for (final call in phone.executeCalls) [call.sql, ...call.parameters],
  ];

  group('SaveCompanyNameUseCase', () {
    test('writes the account, this estimate and each draft at once', () async {
      company.result = const Right('Old account');
      phone.stubGetAll(estimatesSql, [
        row('current', companyName: 'Old here'),
        row('draft', companyName: 'Old draft'),
        row('sent', companyName: 'Printed'),
      ]);
      sent.setSnapshot('sent', sentSnapshot());

      final result = await Modular.get<SaveCompanyNameUseCase>()(
        estimateId: 'current',
        name: '  Rivera  ',
      );

      expect(phone.writeTransactionCallCount, 1);
      expect(writes(), [
        [updateCompanySql, 'Rivera', 'company-1'],
        [updateEstimateSql, 'Rivera', 'current'],
        [updateEstimateSql, 'Rivera', 'draft'],
      ]);
      expect(
        result.getRightOrNull(),
        const CompanyNameChange(
          estimateId: 'current',
          name: 'Rivera',
          previousAccountName: 'Old account',
          previousName: 'Old here',
          otherPreviousNames: {'draft': 'Old draft'},
        ),
      );
    });

    test('gives this estimate the name even when it was sent', () async {
      phone.stubGetAll(estimatesSql, [row('current')]);
      sent.setSnapshot('current', sentSnapshot());

      await Modular.get<SaveCompanyNameUseCase>()(
        estimateId: 'current',
        name: 'Rivera',
      );

      expect(
        writes(),
        contains(equals([updateEstimateSql, 'Rivera', 'current'])),
      );
    });

    for (final (words, name) in [
      ('of three spaces', '   '),
      ('of 501 letters', 'a' * 501),
      ('of 501 emoji', '\u{1F528}' * 501),
    ]) {
      test('refuses a name $words before any write', () async {
        phone.stubGetAll(estimatesSql, [row('current')]);

        final result = await Modular.get<SaveCompanyNameUseCase>()(
          estimateId: 'current',
          name: name,
        );

        expect(
          result.getLeftOrNull(),
          const CompanyFailure(
            errorType: CompanyErrorType.unexpectedDatabaseError,
          ),
        );
        expect(phone.executeCalls, isEmpty);
      });
    }

    test('saves a name of 500 emoji with spaces around it', () async {
      phone.stubGetAll(estimatesSql, [row('current')]);
      final longest = '\u{1F528}' * 500;

      await Modular.get<SaveCompanyNameUseCase>()(
        estimateId: 'current',
        name: ' $longest ',
      );

      expect(
        writes(),
        contains(equals([updateEstimateSql, longest, 'current'])),
      );
    });

    test('writes nothing when the phone has no company', () async {
      phone.stubGetAll(companySql, []);
      phone.stubGetAll(estimatesSql, [row('current')]);

      final result = await Modular.get<SaveCompanyNameUseCase>()(
        estimateId: 'current',
        name: 'Rivera',
      );

      expect(result.getLeftOrNull(), storageFailure);
      expect(phone.executeCalls, isEmpty);
    });

    test('writes nothing when the account name cannot be read', () async {
      company.result = const Left(storageFailure);

      final result = await Modular.get<SaveCompanyNameUseCase>()(
        estimateId: 'current',
        name: 'Rivera',
      );

      expect(result.getLeftOrNull(), storageFailure);
      expect(phone.executeCalls, isEmpty);
    });

    test('writes nothing when a send cannot be checked', () async {
      phone.stubGetAll(estimatesSql, [row('other')]);
      sent.failure = storageFailure;

      final result = await Modular.get<SaveCompanyNameUseCase>()(
        estimateId: 'current',
        name: 'Rivera',
      );

      expect(result.getLeftOrNull(), storageFailure);
      expect(phone.executeCalls, isEmpty);
    });

    test('fails when the write fails', () async {
      phone.stubGetAll(estimatesSql, [row('current')]);
      phone.writeTransactionError = Exception('disk');

      final result = await Modular.get<SaveCompanyNameUseCase>()(
        estimateId: 'current',
        name: 'Rivera',
      );

      expect(result.getLeftOrNull(), storageFailure);
    });
  });
}
