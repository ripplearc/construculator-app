import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/project_settings/presentation/bloc/project_settings_bloc/project_settings_bloc.dart';
import 'package:construculator/features/project_settings/project_settings_routes_module.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/project/domain/entities/enums.dart';
import 'package:construculator/libraries/project/domain/entities/project_entity.dart';
import 'package:construculator/libraries/project/domain/project_error_type.dart';
import 'package:construculator/libraries/project/domain/repositories/project_setting_repository.dart';
import 'package:construculator/libraries/project/testing/fake_project_setting_repository.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/sign_in_with_profile.dart';

void main() {
  group('ProjectSettingsBloc', () {
    late FakeProjectSettingRepository fakeRepository;

    late FakeSupabaseWrapper fakeSupabase;

    const testSignInId = 'sign-in-id-1';
    const testProfileId = 'profile-id-1';
    const testProjectId = 'project-id-1';
    const testProjectName = 'Test Project';

    final tDate = DateTime(2025, 1, 1, 8, 0);
    late Project tProject;

    // Modular is initialised once; each test receives a fresh
    // FakeProjectSettingRepository via replaceInstance so no state bleeds
    // between tests. Modular.get<ProjectSettingsBloc>() returns a new instance
    // per call because the binding uses i.add (not addLazySingleton).
    setUpAll(() {
      fakeSupabase = FakeSupabaseWrapper(clock: FakeClockImpl(tDate));
      final bootstrap = FakeAppBootstrapFactory.create(
        supabaseWrapper: fakeSupabase,
      );
      Modular.init(_ProjectSettingsBlocTestModule(bootstrap));
    });

    tearDownAll(() {
      Modular.dispose();
    });

    setUp(() {
      fakeSupabase.reset();
      signInWithProfile(
        fakeSupabase,
        signInId: testSignInId,
        profileId: testProfileId,
      );
      Modular.replaceInstance<ProjectSettingRepository>(
        FakeProjectSettingRepository(),
      );
      fakeRepository =
          Modular.get<ProjectSettingRepository>() as FakeProjectSettingRepository;

      tProject = Project(
        id: testProjectId,
        projectName: testProjectName,
        creatorUserId: 'user-1',
        createdAt: tDate,
        updatedAt: tDate,
        status: ProjectStatus.active,
      );
      fakeRepository.projectToReturn = tProject;
    });

    test('initial state is ProjectSettingsInitial', () {
      final bloc = Modular.get<ProjectSettingsBloc>();
      expect(bloc.state, const ProjectSettingsInitial());
      bloc.close();
    });

    group('ProjectSettingsLoadRequested', () {
      blocTest<ProjectSettingsBloc, ProjectSettingsState>(
        'emits [Loading, Loaded] on load success',
        build: () => Modular.get<ProjectSettingsBloc>(),
        act: (bloc) => bloc.add(const ProjectSettingsLoadRequested(testProjectId)),
        expect: () => [
          const ProjectSettingsLoading(),
          isA<ProjectSettingsLoaded>()
              .having((s) => s.project.id, 'project.id', testProjectId)
              .having(
                (s) => s.project.projectName,
                'project.projectName',
                testProjectName,
              ),
        ],
      );

      blocTest<ProjectSettingsBloc, ProjectSettingsState>(
        'emits [Loading, Error] on load failure',
        build: () {
          fakeRepository.shouldFailOnGet = true;
          fakeRepository.failureToReturn = const ProjectFailure(
            errorType: ProjectErrorType.connectionError,
          );
          return Modular.get<ProjectSettingsBloc>();
        },
        act: (bloc) => bloc.add(const ProjectSettingsLoadRequested(testProjectId)),
        expect: () => [
          const ProjectSettingsLoading(),
          isA<ProjectSettingsError>().having(
            (s) => s.failure,
            'failure',
            isA<ProjectFailure>(),
          ),
        ],
      );
    });

    group('ProjectSettingsEditingStarted', () {
      blocTest<ProjectSettingsBloc, ProjectSettingsState>(
        'emits [Editing] when state is Loaded',
        build: () => Modular.get<ProjectSettingsBloc>(),
        seed: () => ProjectSettingsLoaded(tProject),
        act: (bloc) => bloc.add(ProjectSettingsEditingStarted(tProject)),
        expect: () => [
          isA<ProjectSettingsEditing>()
              .having((s) => s.project.id, 'project.id', testProjectId)
              .having(
                (s) => s.originalProject.id,
                'originalProject.id',
                testProjectId,
              ),
        ],
      );

      blocTest<ProjectSettingsBloc, ProjectSettingsState>(
        'is ignored when state is not Loaded',
        build: () => Modular.get<ProjectSettingsBloc>(),
        seed: () => const ProjectSettingsLoading(),
        act: (bloc) => bloc.add(ProjectSettingsEditingStarted(tProject)),
        expect: () => [],
      );
    });

    group('ProjectSettingsUpdateSubmitted', () {
      blocTest<ProjectSettingsBloc, ProjectSettingsState>(
        'emits [Saving, Edited] on update success',
        build: () => Modular.get<ProjectSettingsBloc>(),
        seed: () => ProjectSettingsEditing(
          project: tProject,
          originalProject: tProject,
        ),
        act: (bloc) => bloc.add(ProjectSettingsUpdateSubmitted(tProject)),
        expect: () => [
          isA<ProjectSettingsSaving>()
              .having((s) => s.project.id, 'project.id', testProjectId),
          isA<ProjectSettingsEdited>()
              .having((s) => s.project.id, 'project.id', testProjectId),
        ],
      );

      blocTest<ProjectSettingsBloc, ProjectSettingsState>(
        'emits [Saving, Error] with originalProject on update failure',
        build: () {
          fakeRepository.shouldFailOnUpdate = true;
          fakeRepository.failureToReturn = const ProjectFailure(
            errorType: ProjectErrorType.permissionDenied,
          );
          return Modular.get<ProjectSettingsBloc>();
        },
        seed: () => ProjectSettingsEditing(
          project: tProject,
          originalProject: tProject,
        ),
        act: (bloc) => bloc.add(ProjectSettingsUpdateSubmitted(tProject)),
        expect: () => [
          isA<ProjectSettingsSaving>(),
          isA<ProjectSettingsError>()
              .having((s) => s.failure, 'failure', isA<ProjectFailure>())
              .having((s) => s.lastProject, 'lastProject', tProject),
        ],
      );
    });

    group('ProjectSettingsCreationRequested', () {
      
      blocTest<ProjectSettingsBloc, ProjectSettingsState>(
        'emits [ProjectSettingsCreating, ProjectSettingsCreated] on creation success',
        build: () => Modular.get<ProjectSettingsBloc>(),
        act: (bloc) => bloc.add(
          const ProjectSettingsCreationRequested(name: 'New Project'),
        ),
        expect: () => [
          const ProjectSettingsCreating(),
          isA<ProjectSettingsCreated>()
              .having((s) => s.project.projectName, 'project.projectName', 'New Project')
              .having((s) => s.project.creatorUserId, 'project.creatorUserId', testProfileId),
        ],
      );

      blocTest<ProjectSettingsBloc, ProjectSettingsState>(
        'emits [ProjectSettingsNameValidationError] when name is empty',
        build: () => Modular.get<ProjectSettingsBloc>(),
        act: (bloc) => bloc.add(
          const ProjectSettingsCreationRequested(
            name: '',
          ),
        ),
        expect: () => [const ProjectSettingsNameValidationError()],
      );

      blocTest<ProjectSettingsBloc, ProjectSettingsState>(
        'emits [ProjectSettingsNameValidationError] when name is whitespace only',
        build: () => Modular.get<ProjectSettingsBloc>(),
        act: (bloc) => bloc.add(
          const ProjectSettingsCreationRequested(
            name: '   ',
          ),
        ),
        expect: () => [const ProjectSettingsNameValidationError()],
      );

      blocTest<ProjectSettingsBloc, ProjectSettingsState>(
        'emits [Creating, Error] and saves nothing when the account has no '
        'profile',
        build: () {
          fakeSupabase.clearTableData('users');
          return Modular.get<ProjectSettingsBloc>();
        },
        act: (bloc) => bloc.add(
          const ProjectSettingsCreationRequested(name: 'New Project'),
        ),
        expect: () => [
          const ProjectSettingsCreating(),
          isA<ProjectSettingsError>()
              .having((s) => s.failure, 'failure', isA<UnexpectedFailure>()),
        ],
        verify: (_) => expect(
          fakeRepository.getMethodCallsFor('createProject'),
          isEmpty,
        ),
      );

      blocTest<ProjectSettingsBloc, ProjectSettingsState>(
        'emits [Creating, Error] with an auth failure when the profile lookup '
        'fails',
        build: () {
          fakeSupabase.shouldThrowOnSelect = true;
          return Modular.get<ProjectSettingsBloc>();
        },
        act: (bloc) => bloc.add(
          const ProjectSettingsCreationRequested(name: 'New Project'),
        ),
        expect: () => [
          const ProjectSettingsCreating(),
          isA<ProjectSettingsError>()
              .having((s) => s.failure, 'failure', isA<AuthFailure>()),
        ],
        verify: (_) => expect(
          fakeRepository.getMethodCallsFor('createProject'),
          isEmpty,
        ),
      );

      blocTest<ProjectSettingsBloc, ProjectSettingsState>(
        'emits [ProjectSettingsCreating, ProjectSettingsError] on creation failure',
        build: () {
          fakeRepository.shouldFailOnCreate = true;
          fakeRepository.failureToReturn = const ProjectFailure(
            errorType: ProjectErrorType.connectionError,
          );
          return Modular.get<ProjectSettingsBloc>();
        },
        act: (bloc) => bloc.add(
          const ProjectSettingsCreationRequested(name: 'New Project'),
        ),
        expect: () => [
          const ProjectSettingsCreating(),
          isA<ProjectSettingsError>()
              .having((s) => s.failure, 'failure', isA<ProjectFailure>()),
        ],
      );
    });

    group('ProjectSettingsEditingCancelled', () {
      blocTest<ProjectSettingsBloc, ProjectSettingsState>(
        'emits [Loaded(originalProject)] when state is Editing',
        build: () => Modular.get<ProjectSettingsBloc>(),
        seed: () => ProjectSettingsEditing(
          project: tProject,
          originalProject: tProject,
        ),
        act: (bloc) => bloc.add(const ProjectSettingsEditingCancelled()),
        expect: () => [
          isA<ProjectSettingsLoaded>()
              .having((s) => s.project.id, 'project.id', testProjectId),
        ],
      );

      blocTest<ProjectSettingsBloc, ProjectSettingsState>(
        'is ignored when state is not Editing',
        build: () => Modular.get<ProjectSettingsBloc>(),
        seed: () => const ProjectSettingsLoading(),
        act: (bloc) => bloc.add(const ProjectSettingsEditingCancelled()),
        expect: () => [],
      );
    });

    group('ProjectSettingsDeleteRequested', () {
      blocTest<ProjectSettingsBloc, ProjectSettingsState>(
        'emits [DeleteInProgress, Initial] on delete success',
        build: () => Modular.get<ProjectSettingsBloc>(),
        seed: () => ProjectSettingsLoaded(tProject),
        act: (bloc) =>
            bloc.add(const ProjectSettingsDeleteRequested(testProjectId)),
        expect: () => [
          const ProjectSettingsDeleteInProgress(),
          const ProjectSettingsInitial(),
        ],
      );

      blocTest<ProjectSettingsBloc, ProjectSettingsState>(
        'emits [DeleteInProgress, Error] with lastProject on delete failure',
        build: () {
          fakeRepository.shouldFailOnDelete = true;
          fakeRepository.failureToReturn = const ProjectFailure(
            errorType: ProjectErrorType.permissionDenied,
          );
          return Modular.get<ProjectSettingsBloc>();
        },
        seed: () => ProjectSettingsLoaded(tProject),
        act: (bloc) =>
            bloc.add(const ProjectSettingsDeleteRequested(testProjectId)),
        expect: () => [
          const ProjectSettingsDeleteInProgress(),
          isA<ProjectSettingsError>()
              .having((s) => s.failure, 'failure', isA<ProjectFailure>())
              .having((s) => s.lastProject, 'lastProject', tProject),
        ],
      );

      blocTest<ProjectSettingsBloc, ProjectSettingsState>(
        'emits [DeleteInProgress, Error] with lastProject when deleting from Editing state',
        build: () {
          fakeRepository.shouldFailOnDelete = true;
          fakeRepository.failureToReturn = const ProjectFailure(
            errorType: ProjectErrorType.permissionDenied,
          );
          return Modular.get<ProjectSettingsBloc>();
        },
        seed: () => ProjectSettingsEditing(
          project: tProject,
          originalProject: tProject,
        ),
        act: (bloc) =>
            bloc.add(const ProjectSettingsDeleteRequested(testProjectId)),
        expect: () => [
          const ProjectSettingsDeleteInProgress(),
          isA<ProjectSettingsError>()
              .having((s) => s.failure, 'failure', isA<ProjectFailure>())
              .having((s) => s.lastProject, 'lastProject', tProject),
        ],
      );
    });
  });
}

class _ProjectSettingsBlocTestModule extends Module {
  final AppBootstrap bootstrap;

  _ProjectSettingsBlocTestModule(this.bootstrap);

  @override
  List<Module> get imports => [ProjectSettingsRoutesModule(bootstrap)];
}
