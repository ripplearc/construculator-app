import 'package:construculator/features/preview/domain/entities/named_estimate_entity.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/domain/usecases/get_other_draft_estimates_usecase.dart';
import 'package:construculator/features/preview/testing/fake_markup_lines_repository.dart';
import 'package:construculator/features/preview/testing/fake_sent_estimate_repository.dart';
import 'package:construculator/libraries/company/domain/repositories/company_letterhead_repository.dart';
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

  List<String> idsOf(Either<Failure, List<NamedEstimate>> result) =>
      result.fold(
        (failure) => fail('expected the drafts, got $failure'),
        (drafts) => [for (final draft in drafts) draft.id],
      );

  group('GetOtherDraftEstimatesUseCase', () {
    test('lists the other drafts, most recently changed first', () async {
      phone.stubGetAll(estimatesSql, [
        row('current', day: 9),
        row('old', day: 2),
        row('new', day: 5),
        row('sent', day: 6),
      ]);
      sent.setSnapshot('sent', sentSnapshot());

      final result = await Modular.get<GetOtherDraftEstimatesUseCase>()(
        'current',
      );

      expect(idsOf(result), ['new', 'old']);
    });

    test('lists a draft with no change date last', () async {
      phone.stubGetAll(estimatesSql, [
        {...row('undated'), 'updated_at': null},
        row('dated', day: 2),
      ]);

      final result = await Modular.get<GetOtherDraftEstimatesUseCase>()(
        'current',
      );

      expect(idsOf(result), ['dated', 'undated']);
    });

    test('fails when nobody is signed in', () async {
      supabase.setInternalUserId(null);

      final result = await Modular.get<GetOtherDraftEstimatesUseCase>()(
        'current',
      );

      expect(result.getLeftOrNull(), storageFailure);
    });

    test('fails when the estimates cannot be read', () async {
      phone.getAllError = Exception('disk');

      final result = await Modular.get<GetOtherDraftEstimatesUseCase>()(
        'current',
      );

      expect(result.getLeftOrNull(), storageFailure);
    });

    test('fails when a send cannot be checked', () async {
      phone.stubGetAll(estimatesSql, [row('other')]);
      sent.failure = storageFailure;

      final result = await Modular.get<GetOtherDraftEstimatesUseCase>()(
        'current',
      );

      expect(result.getLeftOrNull(), storageFailure);
    });
  });
}
