import 'dart:async';

import 'package:construculator/app/shell/reopen_estimate_cubit/reopen_estimate_cubit.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:construculator/libraries/router/routes/estimation_routes.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Opens the estimate that [cubit] names over [child], the app shell, when
/// the app opens again with an unfinished line.
///
/// It opens nothing when another screen is already over the shell by the time
/// the estimate is found. The line stays kept, so its dashed row is still
/// there when the user opens that estimate.
class ReopenEstimateListener extends StatefulWidget {
  /// Names the estimate to open, once per start of the app shell.
  final ReopenEstimateCubit cubit;

  /// Pushes the estimate's details page.
  final AppRouter router;

  /// The app shell.
  final Widget child;

  const ReopenEstimateListener({
    super.key,
    required this.cubit,
    required this.router,
    required this.child,
  });

  @override
  State<ReopenEstimateListener> createState() => _ReopenEstimateListenerState();
}

class _ReopenEstimateListenerState extends State<ReopenEstimateListener> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.cubit.look());
  }

  @override
  Widget build(BuildContext context) =>
      BlocListener<ReopenEstimateCubit, String?>(
        bloc: widget.cubit,
        listener: (context, estimateId) {
          if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
          unawaited(
            widget.router.pushNamed('$fullEstimationDetailsRoute/$estimateId'),
          );
        },
        child: widget.child,
      );
}
