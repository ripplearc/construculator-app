import 'package:construculator/features/preview/presentation/bloc/company_name_message_bloc/company_name_message_bloc.dart';
import 'package:construculator/features/preview/presentation/formatters/company_name_message_formatter.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The blue message that follows a save of the company name, with Undo or Redo
/// and a close X. A failed Undo or Redo shows it as the error alert. It has no
/// timer.
// TODO: [CA-1504] Share one message slot with the Markup sheet's blue message. https://ripplearc.youtrack.cloud/issue/CA-1504
class CompanyNameMessageBar extends StatelessWidget {
  /// Key of the message.
  static const barKey = Key('company_name_message');

  /// Creates the message. It reads the [CompanyNameMessageBloc] above it.
  const CompanyNameMessageBar({super.key});

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<CompanyNameMessageBloc, CompanyNameMessageState>(
    builder: (context, state) {
      final change = state.change;
      if (change == null) return const SizedBox.shrink();
      final l10n = context.l10n;
      final bloc = context.read<CompanyNameMessageBloc>();
      final description = CompanyNameMessageFormatter.text(l10n, state, change);
      final link = state.isUndone ? l10n.previewNameRedo : l10n.previewNameUndo;
      void onAction() => bloc.add(
        state.isUndone
            ? const CompanyNameRedoRequested()
            : const CompanyNameUndoRequested(),
      );
      void onClose() =>
          bloc.add(CompanyNameMessageClosed(revision: state.revision));
      return Padding(
        key: barKey,
        padding: const EdgeInsets.fromLTRB(
          CoreSpacing.space4,
          0,
          CoreSpacing.space4,
          CoreSpacing.space1,
        ),
        child: Semantics(
          container: true,
          liveRegion: true,
          child: KeyedSubtree(
            key: ValueKey(state.revision),
            child: state.hasFailed
                ? Toast.error(
                    description: description,
                    closeLabel: l10n.closeLabel,
                    actionLabel: link,
                    onAction: onAction,
                    onClose: onClose,
                  )
                : Toast.info(
                    description: description,
                    closeLabel: l10n.closeLabel,
                    actionLabel: link,
                    onAction: onAction,
                    onClose: onClose,
                  ),
          ),
        ),
      );
    },
  );
}
