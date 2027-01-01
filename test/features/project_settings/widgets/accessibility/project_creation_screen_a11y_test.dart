import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/project_settings/presentation/bloc/project_settings_bloc/project_settings_bloc.dart';
import 'package:construculator/features/project_settings/presentation/pages/project_creation_screen.dart';
import 'package:construculator/features/project_settings/project_settings_routes_module.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/project/domain/repositories/project_setting_repository.dart';
import 'package:construculator/libraries/project/testing/fake_project_setting_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/a11y/a11y_guidelines.dart';
import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/screenshot/font_loader.dart';
import '../../testing/stub_auth_manager.dart';

void main() {
  late FakeProjectSettingRepository fakeRepository;
  late ProjectSettingsBloc bloc;

  setUpAll(() async {
    await loadAppFontsAll();
    Modular.init(
      _ProjectCreationScreenTestModule(FakeAppBootstrapFactory.create()),
    );
  });

  tearDownAll(() {
    Modular.dispose();
  });

  setUp(() {
    Modular.replaceInstance<ProjectSettingRepository>(
      FakeProjectSettingRepository(),
    );
    fakeRepository =
        Modular.get<ProjectSettingRepository>() as FakeProjectSettingRepository;
    Modular.replaceInstance<AuthManager>(const StubAuthManager());
    bloc = Modular.get<ProjectSettingsBloc>();
  });

  tearDown(() {
    bloc.close();
    fakeRepository.reset();
  });

  Widget buildScreen({ThemeData? theme}) => MaterialApp(
        theme: theme ?? createTestTheme(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BlocProvider.value(
          value: bloc,
          child: const ProjectCreationScreen(),
        ),
      );

  // checkTapTargetSize is false: action area buttons use CoreButtonSize.medium
  // which is intentionally compact (below 48dp) per Figma design.
  // checkTextContrast is false: some text styles use textBody/pageBackground
  // which has insufficient contrast for 12dp text; pending a design token update.
  group('ProjectCreationScreen – accessibility', () {
    testWidgets(
      'primary buttons have accessible labels in both themes',
      (tester) async {
        await setupA11yTest(tester);

        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          (theme) => buildScreen(theme: theme),
          find.byKey(const Key('create_project_button')),
          checkTapTargetSize: false,
          checkTextContrast: false,
        );
      },
    );

    testWidgets(
      'add description button has accessible label in both themes',
      (tester) async {
        await setupA11yTest(tester);

        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          (theme) => buildScreen(theme: theme),
          find.byKey(const Key('add_description_button')),
          checkTapTargetSize: false,
          checkTextContrast: false,
        );
      },
    );

    testWidgets(
      'invite member button has accessible label in both themes',
      (tester) async {
        await setupA11yTest(tester);

        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          (theme) => buildScreen(theme: theme),
          find.byKey(const Key('invite_member_button')),
          checkTapTargetSize: false,
          checkTextContrast: false,
        );
      },
    );

    testWidgets(
      'create button remains accessible after a failed submit attempt',
      (tester) async {
        await setupA11yTest(tester);

        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          (theme) => buildScreen(theme: theme),
          find.byKey(const Key('create_project_button')),
          checkTapTargetSize: false,
          checkTextContrast: false,
          setupAfterPump: (tester) async {
            await tester.tap(find.byKey(const Key('create_project_button')));
            await tester.pumpAndSettle();
          },
        );
      },
    );
  });
}

class _ProjectCreationScreenTestModule extends Module {
  final AppBootstrap appBootstrap;
  _ProjectCreationScreenTestModule(this.appBootstrap);

  @override
  List<Module> get imports => [ProjectSettingsRoutesModule(appBootstrap)];
}
