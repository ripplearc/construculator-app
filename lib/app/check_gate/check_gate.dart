import 'package:construculator/app/check_gate/check_gate_bloc.dart';
import 'package:construculator/app/check_gate/restart_required_screen.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// Covers [child] with a loading screen until the sign-in check has finished,
/// and with a restart screen when the app must restart.
///
/// [child] stays built underneath, so the router can still move to the sign-in
/// screen while the check runs. While the screen is covered the loading screen
/// takes every tap, and [child] is left out of the screen reader's tree and
/// cannot hold keyboard focus.
class CheckGate extends StatelessWidget {
  /// The app's screens.
  final Widget? child;

  /// A gate over [child].
  const CheckGate({super.key, this.child});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CheckGateBloc, CheckGateState>(
      builder: (context, state) {
        final isCovered = state is! CheckGateReleased;
        return Stack(
          children: [
            ExcludeSemantics(
              excluding: isCovered,
              child: ExcludeFocus(
                excluding: isCovered,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
            if (state is CheckGateHolding || state is CheckGateBlocked)
              Positioned.fill(
                key: const Key('check_gate_loading_screen'),
                child: ColoredBox(
                  color: context.colorTheme.pageBackground,
                  child: const CoreLoadingIndicator(),
                ),
              ),
            if (state is CheckGateRestartRequired)
              const Positioned.fill(
                key: Key('check_gate_restart_screen'),
                child: RestartRequiredScreen(),
              ),
          ],
        );
      },
    );
  }
}
