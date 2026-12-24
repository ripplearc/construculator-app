import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/dashboard/presentation/bloc/project_dropdown_bloc/project_dropdown_bloc.dart';
import 'package:construculator/libraries/auth/auth_library_module.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/project/domain/permission_constants.dart';
import 'package:construculator/libraries/project/domain/repositories/project_repository.dart';
import 'package:construculator/libraries/project/project_library_module.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/sign_in_with_profile.dart';
import '../../../../utils/start_test_session.dart';

// Minimal harness that provides ProjectDropdownBloc as a factory (i.add) so
// blocTest can resolve a fresh instance per test via Modular.get without the
// singleton lifecycle issue that addLazySingleton would cause.
class _ProjectDropdownBlocTestModule extends Module {
  final AppBootstrap appBootstrap;
  _ProjectDropdownBlocTestModule(this.appBootstrap);

  @override
  List<Module> get imports => [
    AuthLibraryModule(appBootstrap),
    ProjectLibraryModule(appBootstrap),
  ];

  @override
  void binds(Injector i) {
    i.add<ProjectDropdownBloc>(
      () => ProjectDropdownBloc(
        projectRepository: Modular.get<ProjectRepository>(),
        authManager: i(),
      ),
    );
  }
}

void main() {
  group('ProjectDropdownBloc', () {
    late FakeSupabaseWrapper fakeSupabaseWrapper;
    late FakeClockImpl clock;
    const String testSignInId = 'sign-in-1';
    const String testUserId = 'profile-1';

    setUpAll(() {
      clock = FakeClockImpl(DateTime(2025, 1, 1, 8, 0));
      final bootstrap = FakeAppBootstrapFactory.create(
        supabaseWrapper: FakeSupabaseWrapper(clock: clock),
      );
      Modular.init(_ProjectDropdownBlocTestModule(bootstrap));
      startTestSession();
      fakeSupabaseWrapper =
          Modular.get<SupabaseWrapper>() as FakeSupabaseWrapper;
    });

    tearDownAll(() {
      Modular.dispose();
    });

    setUp(() {
      fakeSupabaseWrapper.reset();
      signInWithProfile(
        fakeSupabaseWrapper,
        signInId: testSignInId,
        profileId: testUserId,
      );
    });

    Map<String, dynamic> buildProjectMap({
      required String id,
      required String projectName,
      required String creatorUserId,
      required DateTime updatedAt,
      String? description,
      String status = 'active',
    }) {
      return {
        DatabaseConstants.idColumn: id,
        DatabaseConstants.projectNameColumn: projectName,
        DatabaseConstants.creatorUserIdColumn: creatorUserId,
        DatabaseConstants.updatedAtColumn: updatedAt.toIso8601String(),
        DatabaseConstants.createdAtColumn: DateTime(
          2025,
          1,
          1,
        ).toIso8601String(),
        DatabaseConstants.descriptionColumn: description,
        DatabaseConstants.projectStatusColumn: status,
      };
    }

    Map<String, dynamic> buildProjectMemberMap({
      required String id,
      required String userId,
      required String projectId,
    }) => {
      DatabaseConstants.idColumn: id,
      DatabaseConstants.userIdColumn: userId,
      DatabaseConstants.projectIdColumn: projectId,
    };

    void seedProjectsTable(List<Map<String, dynamic>> rows) {
      fakeSupabaseWrapper.addTableData(DatabaseConstants.projectsTable, rows);
    }

    void seedProjectMembersTable(List<Map<String, dynamic>> rows) {
      fakeSupabaseWrapper.addTableData(
        DatabaseConstants.projectMembersTable,
        rows,
      );
    }

    test('initial state is ProjectDropdownInitial', () {
      final bloc = Modular.get<ProjectDropdownBloc>();
      expect(bloc.state, const ProjectDropdownInitial());
      bloc.close();
    });

    group('ProjectDropdownStarted', () {
      group('success paths', () {
        blocTest<ProjectDropdownBloc, ProjectDropdownState>(
          'emits loading then success with first project selected',
          build: () {
            seedProjectsTable([
              buildProjectMap(
                id: 'project-2',
                projectName: 'Project 2',
                creatorUserId: testUserId,
                updatedAt: DateTime(2025, 1, 2),
              ),
              buildProjectMap(
                id: 'project-1',
                projectName: 'Project 1',
                creatorUserId: testUserId,
                updatedAt: DateTime(2025, 1, 1),
              ),
            ]);
            return Modular.get<ProjectDropdownBloc>();
          },
          act: (bloc) async {
            bloc.add(const ProjectDropdownStarted());
            await bloc.stream.firstWhere(
              (s) =>
                  s is ProjectDropdownLoadSuccess ||
                  s is ProjectDropdownLoadFailure,
            );
          },
          expect: () => [
            const ProjectDropdownLoadInProgress(),
            isA<ProjectDropdownLoadSuccess>()
                .having((state) => state.projects.length, 'projects.length', 2)
                .having(
                  (state) => state.selectedProject!.id,
                  'selectedProject.id',
                  'project-2',
                ),
          ],
        );

        blocTest<ProjectDropdownBloc, ProjectDropdownState>(
          'emits loading then success with owned and shared projects',
          build: () {
            seedProjectsTable([
              buildProjectMap(
                id: 'owned-project',
                projectName: 'Owned',
                creatorUserId: testUserId,
                updatedAt: DateTime(2025, 1, 1),
              ),
              buildProjectMap(
                id: 'shared-project',
                projectName: 'Shared',
                creatorUserId: 'other-user',
                updatedAt: DateTime(2025, 1, 2),
              ),
            ]);
            seedProjectMembersTable([
              buildProjectMemberMap(
                id: 'mem-1',
                userId: testUserId,
                projectId: 'shared-project',
              ),
            ]);
            return Modular.get<ProjectDropdownBloc>();
          },
          act: (bloc) async {
            bloc.add(const ProjectDropdownStarted());
            await bloc.stream.firstWhere(
              (s) =>
                  s is ProjectDropdownLoadSuccess ||
                  s is ProjectDropdownLoadFailure,
            );
          },
          expect: () => [
            const ProjectDropdownLoadInProgress(),
            isA<ProjectDropdownLoadSuccess>()
                .having((state) => state.projects.length, 'projects.length', 2)
                .having(
                  (state) => state.selectedProject!.id,
                  'selectedProject.id',
                  'shared-project',
                ),
          ],
        );

        blocTest<ProjectDropdownBloc, ProjectDropdownState>(
          'emits loading then success with empty projects list',
          build: () => Modular.get<ProjectDropdownBloc>(),
          act: (bloc) async {
            bloc.add(const ProjectDropdownStarted());
            await bloc.stream.firstWhere(
              (s) =>
                  s is ProjectDropdownLoadSuccess ||
                  s is ProjectDropdownLoadFailure,
            );
          },
          expect: () => [
            const ProjectDropdownLoadInProgress(),
            isA<ProjectDropdownLoadSuccess>()
                .having((state) => state.projects, 'projects', isEmpty)
                .having(
                  (state) => state.selectedProject,
                  'selectedProject',
                  isNull,
                ),
          ],
        );

        blocTest<ProjectDropdownBloc, ProjectDropdownState>(
          'emits empty projects when user is unauthenticated',
          build: () {
            fakeSupabaseWrapper.setCurrentUser(null);
            startTestSession();
            return Modular.get<ProjectDropdownBloc>();
          },
          act: (bloc) async {
            bloc.add(const ProjectDropdownStarted());
            await bloc.stream.firstWhere(
              (s) =>
                  s is ProjectDropdownLoadSuccess ||
                  s is ProjectDropdownLoadFailure,
            );
          },
          expect: () => [
            const ProjectDropdownLoadInProgress(),
            isA<ProjectDropdownLoadSuccess>()
                .having((state) => state.projects, 'projects', isEmpty)
                .having(
                  (state) => state.selectedProject,
                  'selectedProject',
                  isNull,
                ),
          ],
        );
      });

      group('error paths', () {
        blocTest<ProjectDropdownBloc, ProjectDropdownState>(
          'emits failure when repository watch flow fails during refresh',
          build: () {
            fakeSupabaseWrapper.shouldThrowOnSelectMultiple = true;
            fakeSupabaseWrapper.selectMultipleExceptionType =
                SupabaseExceptionType.socket;
            return Modular.get<ProjectDropdownBloc>();
          },
          act: (bloc) async {
            bloc.add(const ProjectDropdownStarted());
            await bloc.stream.firstWhere(
              (s) => s is ProjectDropdownLoadFailure,
            );
          },
          expect: () => [
            const ProjectDropdownLoadInProgress(),
            isA<ProjectDropdownLoadFailure>().having(
              (state) => state.failure,
              'failure',
              isA<ProjectFailure>(),
            ),
          ],
        );
      });

      group('profile lookup', () {
        blocTest<ProjectDropdownBloc, ProjectDropdownState>(
          'emits an auth failure and reads no project when the lookup fails',
          build: () {
            fakeSupabaseWrapper.shouldThrowOnSelect = true;
            return Modular.get<ProjectDropdownBloc>();
          },
          act: (bloc) async {
            bloc.add(const ProjectDropdownStarted());
            await bloc.stream.firstWhere(
              (s) => s is ProjectDropdownLoadFailure,
            );
          },
          expect: () => [
            const ProjectDropdownLoadInProgress(),
            isA<ProjectDropdownLoadFailure>().having(
              (state) => state.failure,
              'failure',
              isA<AuthFailure>(),
            ),
          ],
          verify: (_) =>
              expect(fakeSupabaseWrapper.getMethodCallsFor('select'), isEmpty),
        );

        blocTest<ProjectDropdownBloc, ProjectDropdownState>(
          'emits an empty list when the account has no profile',
          build: () {
            fakeSupabaseWrapper.clearTableData('users');
            return Modular.get<ProjectDropdownBloc>();
          },
          act: (bloc) async {
            bloc.add(const ProjectDropdownStarted());
            await bloc.stream.firstWhere(
              (s) => s is ProjectDropdownLoadSuccess,
            );
          },
          expect: () => [
            const ProjectDropdownLoadInProgress(),
            isA<ProjectDropdownLoadSuccess>().having(
              (state) => state.projects,
              'projects',
              isEmpty,
            ),
          ],
          verify: (_) =>
              expect(fakeSupabaseWrapper.getMethodCallsFor('select'), isEmpty),
        );

        blocTest<ProjectDropdownBloc, ProjectDropdownState>(
          'emits an empty list and watches nothing when the profile id is empty',
          build: () {
            fakeSupabaseWrapper.clearTableData('users');
            signInWithProfile(
              fakeSupabaseWrapper,
              signInId: testSignInId,
              profileId: '',
            );
            return Modular.get<ProjectDropdownBloc>();
          },
          act: (bloc) async {
            bloc.add(const ProjectDropdownStarted());
            await bloc.stream.firstWhere(
              (s) => s is ProjectDropdownLoadSuccess,
            );
          },
          verify: (_) => expect(
            fakeSupabaseWrapper.getMethodCallsFor('watchTableFiltered'),
            isEmpty,
          ),
        );

        blocTest<ProjectDropdownBloc, ProjectDropdownState>(
          'watches nothing when closed during the lookup',
          build: () {
            fakeSupabaseWrapper.shouldDelayOperations = true;
            fakeSupabaseWrapper.completer = Completer<void>();
            return Modular.get<ProjectDropdownBloc>();
          },
          act: (bloc) async {
            final started = bloc.stream.firstWhere(
              (s) => s is ProjectDropdownLoadInProgress,
            );
            bloc.add(const ProjectDropdownStarted());
            await started;
            final closed = bloc.close();
            fakeSupabaseWrapper.shouldDelayOperations = false;
            fakeSupabaseWrapper.completer!.complete();
            await closed;
          },
          expect: () => [const ProjectDropdownLoadInProgress()],
          verify: (_) => expect(
            fakeSupabaseWrapper.getMethodCallsFor('watchTableFiltered'),
            isEmpty,
          ),
        );

        blocTest<ProjectDropdownBloc, ProjectDropdownState>(
          'watches once when started again during the lookup',
          build: () {
            fakeSupabaseWrapper.shouldDelayOperations = true;
            fakeSupabaseWrapper.completer = Completer<void>();
            seedProjectsTable([
              buildProjectMap(
                id: 'project-1',
                projectName: 'Project 1',
                creatorUserId: testUserId,
                updatedAt: DateTime(2025, 1, 1),
              ),
            ]);
            return Modular.get<ProjectDropdownBloc>();
          },
          act: (bloc) async {
            final loaded = bloc.stream.firstWhere(
              (s) => s is ProjectDropdownLoadSuccess,
            );
            bloc.add(const ProjectDropdownStarted());
            bloc.add(const ProjectDropdownStarted());
            fakeSupabaseWrapper.shouldDelayOperations = false;
            fakeSupabaseWrapper.completer!.complete();
            await loaded;
          },
          verify: (_) => expect(
            fakeSupabaseWrapper
                .getMethodCallsFor('watchTableFiltered')
                .where(
                  (call) => call['table'] == DatabaseConstants.projectsTable,
                ),
            hasLength(1),
          ),
        );
      });

      group('realtime updates', () {
        blocTest<ProjectDropdownBloc, ProjectDropdownState>(
          'emits updated state when repository stream pushes new list',
          build: () {
            seedProjectsTable([
              buildProjectMap(
                id: 'project-1',
                projectName: 'Project 1',
                creatorUserId: testUserId,
                updatedAt: DateTime(2025, 1, 1),
              ),
            ]);
            return Modular.get<ProjectDropdownBloc>();
          },
          act: (bloc) async {
            bloc.add(const ProjectDropdownStarted());
            await bloc.stream.firstWhere(
              (s) =>
                  s is ProjectDropdownLoadSuccess &&
                  s.selectedProject!.projectName == 'Project 1',
            );
            seedProjectsTable([
              buildProjectMap(
                id: 'project-1',
                projectName: 'Project 1 Updated',
                creatorUserId: testUserId,
                updatedAt: DateTime(2025, 1, 2),
              ),
            ]);
            await bloc.stream.firstWhere(
              (s) =>
                  s is ProjectDropdownLoadSuccess &&
                  s.selectedProject!.projectName == 'Project 1 Updated',
            );
          },
          expect: () => [
            const ProjectDropdownLoadInProgress(),
            isA<ProjectDropdownLoadSuccess>().having(
              (state) => state.selectedProject!.projectName,
              'selectedProject.projectName',
              'Project 1',
            ),
            isA<ProjectDropdownLoadSuccess>().having(
              (state) => state.selectedProject!.projectName,
              'selectedProject.projectName',
              'Project 1 Updated',
            ),
          ],
        );

        blocTest<ProjectDropdownBloc, ProjectDropdownState>(
          'resets to LoadInProgress when ProjectDropdownStarted is dispatched again',
          build: () {
            seedProjectsTable([
              buildProjectMap(
                id: 'project-1',
                projectName: 'P1',
                creatorUserId: testUserId,
                updatedAt: DateTime(2025, 1, 2),
              ),
              buildProjectMap(
                id: 'project-2',
                projectName: 'P2',
                creatorUserId: testUserId,
                updatedAt: DateTime(2025, 1, 1),
              ),
            ]);
            return Modular.get<ProjectDropdownBloc>();
          },
          act: (bloc) async {
            bloc.add(const ProjectDropdownStarted());
            await bloc.stream.firstWhere(
              (s) => s is ProjectDropdownLoadSuccess,
            );
            bloc.add(const ProjectDropdownSelected('project-2'));
            await bloc.stream.firstWhere(
              (s) =>
                  s is ProjectDropdownLoadSuccess &&
                  s.selectedProject!.id == 'project-2',
            );
            bloc.add(const ProjectDropdownStarted());
          },
          expect: () => [
            const ProjectDropdownLoadInProgress(),
            isA<ProjectDropdownLoadSuccess>().having(
              (state) => state.selectedProject!.id,
              'selectedProject.id',
              'project-1',
            ),
            isA<ProjectDropdownLoadSuccess>().having(
              (state) => state.selectedProject!.id,
              'selectedProject.id',
              'project-2',
            ),
            const ProjectDropdownLoadInProgress(),
            isA<ProjectDropdownLoadSuccess>().having(
              (state) => state.selectedProject!.id,
              'selectedProject.id',
              'project-1',
            ),
          ],
        );

        blocTest<ProjectDropdownBloc, ProjectDropdownState>(
          'falls back to first project when selected project is removed by realtime update',
          build: () {
            seedProjectsTable([
              buildProjectMap(
                id: 'project-1',
                projectName: 'P1',
                creatorUserId: testUserId,
                updatedAt: DateTime(2025, 1, 2),
              ),
              buildProjectMap(
                id: 'project-2',
                projectName: 'P2',
                creatorUserId: testUserId,
                updatedAt: DateTime(2025, 1, 1),
              ),
            ]);
            return Modular.get<ProjectDropdownBloc>();
          },
          act: (bloc) async {
            bloc.add(const ProjectDropdownStarted());
            await bloc.stream.firstWhere(
              (s) => s is ProjectDropdownLoadSuccess,
            );
            bloc.add(const ProjectDropdownSelected('project-2'));
            seedProjectsTable([
              buildProjectMap(
                id: 'project-1',
                projectName: 'P1',
                creatorUserId: testUserId,
                updatedAt: DateTime(2025, 1, 3),
              ),
            ]);
            await bloc.stream.firstWhere(
              (s) =>
                  s is ProjectDropdownLoadSuccess &&
                  s.selectedProject!.id == 'project-1' &&
                  s.projects.length == 1,
            );
          },
          expect: () => [
            const ProjectDropdownLoadInProgress(),
            isA<ProjectDropdownLoadSuccess>().having(
              (state) => state.selectedProject!.id,
              'selectedProject.id',
              'project-1',
            ),
            isA<ProjectDropdownLoadSuccess>().having(
              (state) => state.selectedProject!.id,
              'selectedProject.id',
              'project-2',
            ),
            isA<ProjectDropdownLoadSuccess>()
                .having(
                  (state) => state.selectedProject!.id,
                  'selectedProject.id',
                  'project-1',
                )
                .having((state) => state.projects.length, 'projects.length', 1),
          ],
        );
      });
    });

    group('ProjectDropdownSelected', () {
      blocTest<ProjectDropdownBloc, ProjectDropdownState>(
        'ignores ProjectDropdownSelected with unknown project id',
        build: () {
          seedProjectsTable([
            buildProjectMap(
              id: 'project-1',
              projectName: 'P1',
              creatorUserId: testUserId,
              updatedAt: DateTime(2025, 1, 1),
            ),
          ]);
          return Modular.get<ProjectDropdownBloc>();
        },
        act: (bloc) async {
          bloc.add(const ProjectDropdownStarted());
          await bloc.stream.firstWhere((s) => s is ProjectDropdownLoadSuccess);
          bloc.add(const ProjectDropdownSelected('non-existent-id'));
        },
        expect: () => [
          const ProjectDropdownLoadInProgress(),
          isA<ProjectDropdownLoadSuccess>().having(
            (state) => state.selectedProject!.id,
            'selectedProject.id',
            'project-1',
          ),
        ],
      );

      blocTest<ProjectDropdownBloc, ProjectDropdownState>(
        'updates selected project when ProjectDropdownSelected is dispatched',
        build: () {
          seedProjectsTable([
            buildProjectMap(
              id: 'project-1',
              projectName: 'Project 1',
              creatorUserId: testUserId,
              updatedAt: DateTime(2025, 1, 2),
            ),
            buildProjectMap(
              id: 'project-2',
              projectName: 'Project 2',
              creatorUserId: testUserId,
              updatedAt: DateTime(2025, 1, 1),
            ),
          ]);
          return Modular.get<ProjectDropdownBloc>();
        },
        act: (bloc) async {
          bloc.add(const ProjectDropdownStarted());
          await bloc.stream.firstWhere((s) => s is ProjectDropdownLoadSuccess);
          bloc.add(const ProjectDropdownSelected('project-2'));
        },
        expect: () => [
          const ProjectDropdownLoadInProgress(),
          isA<ProjectDropdownLoadSuccess>().having(
            (state) => state.selectedProject!.id,
            'selectedProject.id',
            'project-1',
          ),
          isA<ProjectDropdownLoadSuccess>().having(
            (state) => state.selectedProject!.id,
            'selectedProject.id',
            'project-2',
          ),
        ],
      );
    });

    group('ProjectDropdownSearchChanged', () {
      blocTest<ProjectDropdownBloc, ProjectDropdownState>(
        'filters visibleProjects by query while retaining the full projects list',
        build: () {
          seedProjectsTable([
            buildProjectMap(
              id: 'project-1',
              projectName: 'My project',
              creatorUserId: testUserId,
              updatedAt: DateTime(2025, 1, 2),
            ),
            buildProjectMap(
              id: 'project-2',
              projectName: 'Material of building',
              creatorUserId: testUserId,
              updatedAt: DateTime(2025, 1, 1),
            ),
          ]);
          return Modular.get<ProjectDropdownBloc>();
        },
        act: (bloc) async {
          bloc.add(const ProjectDropdownStarted());
          await bloc.stream.firstWhere((s) => s is ProjectDropdownLoadSuccess);
          bloc.add(const ProjectDropdownSearchChanged('material'));
        },
        skip: 2,
        expect: () => [
          isA<ProjectDropdownLoadSuccess>()
              .having((state) => state.searchQuery, 'searchQuery', 'material')
              .having((state) => state.projects.length, 'projects.length', 2)
              .having(
                (state) => state.visibleProjects.length,
                'visibleProjects.length',
                1,
              )
              .having(
                (state) => state.visibleProjects.first.id,
                'visibleProjects.first.id',
                'project-2',
              ),
        ],
      );

      blocTest<ProjectDropdownBloc, ProjectDropdownState>(
        'ignores search changes before projects have loaded',
        build: () => Modular.get<ProjectDropdownBloc>(),
        act: (bloc) => bloc.add(const ProjectDropdownSearchChanged('query')),
        expect: () => <ProjectDropdownState>[],
      );

      blocTest<ProjectDropdownBloc, ProjectDropdownState>(
        'deduplication guard — identical consecutive queries emit only one state',
        build: () {
          seedProjectsTable([
            buildProjectMap(
              id: 'project-1',
              projectName: 'My project',
              creatorUserId: testUserId,
              updatedAt: DateTime(2025, 1, 1),
            ),
          ]);
          return Modular.get<ProjectDropdownBloc>();
        },
        act: (bloc) async {
          bloc.add(const ProjectDropdownStarted());
          await bloc.stream.firstWhere((s) => s is ProjectDropdownLoadSuccess);
          bloc.add(const ProjectDropdownSearchChanged('my'));
          bloc.add(const ProjectDropdownSearchChanged('my'));
        },
        skip: 2,
        expect: () => [
          isA<ProjectDropdownLoadSuccess>().having(
            (s) => s.searchQuery,
            'searchQuery',
            'my',
          ),
        ],
      );

      blocTest<ProjectDropdownBloc, ProjectDropdownState>(
        'searchQuery is preserved when a project refresh arrives during LoadSuccess',
        build: () {
          seedProjectsTable([
            buildProjectMap(
              id: 'project-1',
              projectName: 'My project',
              creatorUserId: testUserId,
              updatedAt: DateTime(2025, 1, 1),
            ),
          ]);
          return Modular.get<ProjectDropdownBloc>();
        },
        act: (bloc) async {
          bloc.add(const ProjectDropdownStarted());
          await bloc.stream.firstWhere((s) => s is ProjectDropdownLoadSuccess);
          bloc.add(const ProjectDropdownSearchChanged('my'));
          await bloc.stream.firstWhere(
            (s) => s is ProjectDropdownLoadSuccess && s.searchQuery == 'my',
          );
          seedProjectsTable([
            buildProjectMap(
              id: 'project-1',
              projectName: 'My project updated',
              creatorUserId: testUserId,
              updatedAt: DateTime(2025, 1, 2),
            ),
          ]);
          await bloc.stream.firstWhere(
            (s) =>
                s is ProjectDropdownLoadSuccess &&
                s.selectedProject!.projectName == 'My project updated',
          );
        },
        skip: 2,
        expect: () => [
          isA<ProjectDropdownLoadSuccess>().having(
            (s) => s.searchQuery,
            'searchQuery',
            'my',
          ),
          isA<ProjectDropdownLoadSuccess>()
              .having((s) => s.searchQuery, 'searchQuery', 'my')
              .having(
                (s) => s.selectedProject!.projectName,
                'selectedProject.projectName',
                'My project updated',
              ),
        ],
      );

      blocTest<ProjectDropdownBloc, ProjectDropdownState>(
        'case-insensitive match — MATERIAL matches Material of building',
        build: () {
          seedProjectsTable([
            buildProjectMap(
              id: 'project-1',
              projectName: 'My project',
              creatorUserId: testUserId,
              updatedAt: DateTime(2025, 1, 2),
            ),
            buildProjectMap(
              id: 'project-2',
              projectName: 'Material of building',
              creatorUserId: testUserId,
              updatedAt: DateTime(2025, 1, 1),
            ),
          ]);
          return Modular.get<ProjectDropdownBloc>();
        },
        act: (bloc) async {
          bloc.add(const ProjectDropdownStarted());
          await bloc.stream.firstWhere((s) => s is ProjectDropdownLoadSuccess);
          bloc.add(const ProjectDropdownSearchChanged('MATERIAL'));
        },
        skip: 2,
        expect: () => [
          isA<ProjectDropdownLoadSuccess>()
              .having(
                (s) => s.visibleProjects.length,
                'visibleProjects.length',
                1,
              )
              .having(
                (s) => s.visibleProjects.first.id,
                'visibleProjects.first.id',
                'project-2',
              ),
        ],
      );
    });

    group('settingsAccessibleProjectIds', () {
      blocTest<ProjectDropdownBloc, ProjectDropdownState>(
        'success state contains only projects granted view_project',
        build: () {
          seedProjectsTable([
            buildProjectMap(
              id: 'project-1',
              projectName: 'Granted',
              creatorUserId: testUserId,
              updatedAt: DateTime(2025, 1, 2),
            ),
            buildProjectMap(
              id: 'project-2',
              projectName: 'Denied',
              creatorUserId: testUserId,
              updatedAt: DateTime(2025, 1, 1),
            ),
          ]);
          fakeSupabaseWrapper.setProjectPermissions('project-1', [
            PermissionConstants.viewProject,
          ]);
          fakeSupabaseWrapper.setProjectPermissions('project-2', [
            PermissionConstants.editProject,
          ]);
          return Modular.get<ProjectDropdownBloc>();
        },
        act: (bloc) async {
          bloc.add(const ProjectDropdownStarted());
          await bloc.stream.firstWhere(
            (s) =>
                s is ProjectDropdownLoadSuccess ||
                s is ProjectDropdownLoadFailure,
          );
        },
        expect: () => [
          const ProjectDropdownLoadInProgress(),
          isA<ProjectDropdownLoadSuccess>().having(
            (s) => s.settingsAccessibleProjectIds,
            'settingsAccessibleProjectIds',
            {'project-1'},
          ),
        ],
      );

      blocTest<ProjectDropdownBloc, ProjectDropdownState>(
        'cached failure state preserves settingsAccessibleProjectIds',
        build: () {
          seedProjectsTable([
            buildProjectMap(
              id: 'project-1',
              projectName: 'Granted',
              creatorUserId: testUserId,
              updatedAt: DateTime(2025, 1, 2),
            ),
          ]);
          fakeSupabaseWrapper.setProjectPermissions('project-1', [
            PermissionConstants.viewProject,
          ]);
          return Modular.get<ProjectDropdownBloc>();
        },
        act: (bloc) async {
          bloc.add(const ProjectDropdownStarted());
          await bloc.stream.firstWhere((s) => s is ProjectDropdownLoadSuccess);
          // Make the next watch re-query throw so the stream errors and the
          // bloc emits a cached failure.
          fakeSupabaseWrapper.shouldThrowOnSelectMultiple = true;
          fakeSupabaseWrapper.selectMultipleExceptionType =
              SupabaseExceptionType.socket;
          seedProjectsTable([
            buildProjectMap(
              id: 'project-1',
              projectName: 'Granted',
              creatorUserId: testUserId,
              updatedAt: DateTime(2025, 1, 3),
            ),
          ]);
          await bloc.stream.firstWhere((s) => s is ProjectDropdownLoadFailure);
        },
        expect: () => [
          const ProjectDropdownLoadInProgress(),
          isA<ProjectDropdownLoadSuccess>().having(
            (s) => s.settingsAccessibleProjectIds,
            'settingsAccessibleProjectIds',
            {'project-1'},
          ),
          isA<ProjectDropdownLoadFailure>()
              .having(
                (s) => s.cachedProjects.length,
                'cachedProjects.length',
                1,
              )
              .having(
                (s) => s.settingsAccessibleProjectIds,
                'settingsAccessibleProjectIds',
                {'project-1'},
              ),
        ],
      );
    });
  });
}
