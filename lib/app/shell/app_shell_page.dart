import 'package:construculator/app/shell/app_shell_bloc/app_shell_bloc.dart';
import 'package:construculator/app/shell/tab_module_manager.dart';
import 'package:construculator/app/shell/widgets/tab_navigator.dart';
import 'package:construculator/features/app_header/app_header_module.dart';
import 'package:construculator/features/dashboard/presentation/bloc/project_dropdown_bloc/project_dropdown_bloc.dart';
import 'package:construculator/features/dashboard/presentation/bloc/recent_estimations_bloc/recent_estimations_bloc.dart';
import 'package:construculator/features/dashboard/presentation/widgets/projects_bottom_sheet.dart';
import 'package:construculator/libraries/config/build_features.dart';
import 'package:construculator/libraries/config/feature_availability.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:construculator/libraries/project/interfaces/current_project_notifier.dart';
import 'package:construculator/libraries/project/presentation/project_ui_provider.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:construculator/libraries/router/routes/calculator_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The primary shell page for the application's authenticated interface.
///
/// This widget provides the bottom navigation bar and manages the state of
/// tab navigation using [AppShellBloc]. Module lazy-loading is orchestrated
/// inside the BLoC, keeping this Page a pure presentation concern.
class AppShellPage extends StatefulWidget {
  final ProjectUIProvider projectUIProvider;
  final CurrentProjectNotifier currentProjectNotifier;
  final AppRouter router;
  final TabModuleManager tabModuleManager;

  const AppShellPage({
    super.key,
    required this.projectUIProvider,
    required this.currentProjectNotifier,
    required this.router,
    required this.tabModuleManager,
  });

  @override
  State<AppShellPage> createState() => _AppShellPageState();
}

class _AppShellPageState extends State<AppShellPage> {
  late final List<GlobalKey<NavigatorState>> _tabNavigatorKeys;

  @override
  void initState() {
    super.initState();
    _tabNavigatorKeys = List.generate(
      widget.tabModuleManager.activeTabs.length,
      (_) => GlobalKey<NavigatorState>(),
    );
    // Start the projects watch at shell mount (not first sheet opening) so
    // the first project auto-selects on login; without a selection,
    // CurrentProjectNotifier stays null and every project-scoped surface
    // (e.g. recent estimations) never loads (CA-900). Guarded like the
    // projects sheet: a remount must not restart a loaded watch, which
    // would reset the user's selection to the first project.
    final projectDropdownBloc = context.read<ProjectDropdownBloc>();
    if (projectDropdownBloc.state is! ProjectDropdownLoadSuccess) {
      projectDropdownBloc.add(const ProjectDropdownStarted());
    }
  }

  void _onPopInvoked(bool didPop) {
    if (didPop) return;

    final bloc = context.read<AppShellBloc>();
    final state = bloc.state;
    final activeTabs = widget.tabModuleManager.activeTabs;
    final currentNavigator =
        _tabNavigatorKeys[activeTabs.indexOf(state.selectedTab)].currentState;

    if (currentNavigator != null && currentNavigator.canPop()) {
      currentNavigator.pop();
      return;
    }

    if (state.selectedTab != activeTabs.first) {
      bloc.add(AppShellTabSelected(activeTabs.first));
      return;
    }

    SystemNavigator.pop();
  }

  void _handleTabTap(int index) {
    final activeTabs = widget.tabModuleManager.activeTabs;
    assert(index < activeTabs.length, 'Tab index $index out of range');
    context.read<AppShellBloc>().add(AppShellTabSelected(activeTabs[index]));
  }

  BottomNavTab _bottomNavTabFor(BuildContext context, ShellTab tab) {
    return switch (tab) {
      ShellTab.calculations => BottomNavTab(
          icon: CoreIcons.calculation,
          label: context.l10n.calculationsTab,
        ),
      ShellTab.estimates => BottomNavTab(
          icon: CoreIcons.cost,
          label: context.l10n.estimatesTab,
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<ProjectDropdownBloc, ProjectDropdownState>(
      listener: (context, dropdownState) {
        if (dropdownState is ProjectDropdownLoadSuccess) {
          final newId = dropdownState.selectedProject?.id;
          if (widget.currentProjectNotifier.currentProjectId != newId) {
            widget.currentProjectNotifier.setCurrentProjectId(newId);
          }
        } else if (dropdownState is ProjectDropdownLoadFailure) {
          // Nothing is ever going to select a project after a load failure:
          // tell project-scoped surfaces so they exit their loading hold
          // instead of skeletoning forever (CA-900).
          context.read<RecentEstimationsBloc>().add(
                const RecentEstimationsProjectLoadFailed(),
              );
        }
      },
      child: BlocBuilder<AppShellBloc, AppShellState>(
        builder: (context, state) {
        final activeTabs = widget.tabModuleManager.activeTabs;
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) => _onPopInvoked(didPop),
          child: Scaffold(
            // TODO: [CA-1714] rebuild this header when the current project changes.
            // https://ripplearc.youtrack.cloud/issue/CA-1714
            appBar: AppHeaderModule.buildHeader(
              currentProjectNotifier: widget.currentProjectNotifier,
              router: widget.router,
              projectUIProvider: widget.projectUIProvider,
              onProjectTap: () => ProjectsBottomSheet.show(
                context,
                context.read<ProjectDropdownBloc>(),
                widget.router,
              ),
            ),
            body: Stack(
              children: List.generate(activeTabs.length, (index) {
                final tab = activeTabs[index];
                final isLoaded = state.loadedTabs.contains(tab);
                final isActive = state.selectedTab == tab;
                return Offstage(
                  offstage: !isActive,
                  child: TickerMode(
                    enabled: isActive,
                    child: isLoaded
                        ? TabNavigator(
                            key: ValueKey(tab.name),
                            navigatorKey: _tabNavigatorKeys[index],
                            rootBuilder: (context) =>
                                widget.tabModuleManager.providerFor(tab)?.buildRoot(context) ??
                                const SizedBox.shrink(),
                          )
                        : const SizedBox.shrink(),
                  ),
                );
              }),
            ),
            bottomNavigationBar: SafeArea(
              minimum: const EdgeInsets.all(CoreSpacing.space4),
              child: CoreBottomNavBar(
                key: const Key('app_shell_bottom_nav_bar'),
                tabs: activeTabs
                    .map((tab) => _bottomNavTabFor(context, tab))
                    .toList(growable: false),
                selectedIndex: activeTabs.indexOf(state.selectedTab),
                onTabSelected: _handleTabTap,
                onActionButtonPressed:
                    BuildFeatures.calculator &&
                        FeatureAvailability.isEnabled(Feature.calculator) &&
                        state.calculatorEnabled
                    ? () => widget.router.pushNamed(calculatorBaseRoute)
                    : null,
              ),
            ),
          ),
        );
        },
      ),
    );
  }
}
