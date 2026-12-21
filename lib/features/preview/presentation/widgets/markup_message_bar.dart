import 'package:construculator/features/preview/domain/entities/markup_message_entity.dart';
import 'package:construculator/features/preview/presentation/bloc/markup_sheet_bloc/markup_sheet_bloc.dart';
import 'package:construculator/features/preview/presentation/helpers/markup_sheet_formatter.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The blue message that follows a markup change, with its link and its X.
///
/// A failed save shows as the error alert. The message has no timer: the bloc
/// closes it.
///
/// The page puts this bar 4 px above the Markup sheet at both heights, and
/// gives the document extra space at its end while the bar shows.
// TODO: [CA-1505] place the bar above the sheet and add the end space and the one-time scroll to the Total https://ripplearc.youtrack.cloud/issue/CA-1505
class MarkupMessageBar extends StatelessWidget {
  /// Key of the bar, so tests can find it.
  static const barKey = Key('markup_message_bar');

  /// The message to show.
  final MarkupMessage message;

  /// Creates the bar for [message].
  const MarkupMessageBar({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final bloc = context.read<MarkupSheetBloc>();
    final description = MarkupSheetFormatter.messageText(l10n, message);
    final link = MarkupSheetFormatter.linkText(l10n, message);
    void onAction() => bloc.add(const MarkupMessageLinkTapped());
    void onClose() => bloc.add(MarkupMessageClosed(message));
    return KeyedSubtree(
      key: barKey,
      // TODO: [CA-1693] Toast link must wrap https://ripplearc.youtrack.cloud/issue/CA-1693
      child: message.kind == MarkupMessageKind.saveFailed
          ? Toast.error(
              description: description,
              closeLabel: l10n.closeLabel,
              actionLabel: link,
              onAction: link == null ? null : onAction,
              onClose: onClose,
            )
          : Toast.info(
              description: description,
              closeLabel: l10n.closeLabel,
              actionLabel: link,
              onAction: link == null ? null : onAction,
              onClose: onClose,
            ),
    );
  }
}
