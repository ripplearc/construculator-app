import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/dashboard/dashboard_module.dart';
import 'package:construculator/features/dashboard/presentation/bloc/project_search_bloc/project_search_bloc.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/clock_test_module.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/sign_in_with_profile.dart';

void main() {
  group('ProjectSearchBloc', () {
    late FakeSupabaseWrapper fakeSupabase;

    setUp(() {
      Modular.init(
        _HistoryUserIdTestModule(
          FakeAppBootstrapFactory.create(
            supabaseWrapper: FakeSupabaseWrapper(clock: FakeClockImpl()),
          ),
        ),
      );
      fakeSupabase = Modular.get<SupabaseWrapper>() as FakeSupabaseWrapper;
    });

    tearDown(() {
      fakeSupabase.reset();
      Modular.destroy();
    });

    group('user id for search history', () {
      blocTest<ProjectSearchBloc, ProjectSearchState>(
        'reads recent searches with the sign-in id, which the server rule '
        'checks, not with the profile id',
        setUp: () => signInWithProfile(
          fakeSupabase,
          signInId: 'sign-in-id',
          profileId: 'profile-id',
        ),
        build: () => Modular.get<ProjectSearchBloc>(),
        act: (bloc) async {
          bloc.add(const ProjectSearchHistoryRequestedEvent());
          await bloc.stream.firstWhere(
            (s) => s is ProjectSearchInitial && !s.isLoadingHistory,
          );
        },
        verify: (_) => expect(
          fakeSupabase.getMethodCallsFor('selectMatch').single['filters'],
          {DatabaseConstants.userIdColumn: 'sign-in-id'},
        ),
      );
    });
  });
}

class _HistoryUserIdTestModule extends Module {
  final AppBootstrap bootstrap;

  _HistoryUserIdTestModule(this.bootstrap);

  @override
  List<Module> get imports => [ClockTestModule(), DashboardModule(bootstrap)];
}
