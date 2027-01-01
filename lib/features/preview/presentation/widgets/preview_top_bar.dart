import 'package:construculator/features/preview/domain/entities/preview_send_status_entity.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_status_pill.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The top bar of the Preview page: the back arrow, the title and the status
/// pill.
///
/// A long title wraps to more lines and makes the bar taller. It never ends in
/// an ellipsis.
// TODO: [CA-1618] Replace with CoreAppBar once it can wrap its title and grow. https://ripplearc.youtrack.cloud/issue/CA-1618
class PreviewTopBar extends StatelessWidget {
  /// Key of the back arrow.
  static const backKey = Key('preview_back_button');

  /// Key of the title.
  static const titleKey = Key('preview_title');

  /// The title to show.
  final String title;

  /// The status the pill shows, or null for a bar with no pill.
  final PreviewSendStatus? status;

  /// Called when the back arrow is tapped.
  final VoidCallback onBack;

  /// Creates the top bar.
  const PreviewTopBar({
    super.key,
    required this.title,
    required this.status,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: CoreSpacing.space2,
        end: CoreSpacing.space4,
        top: CoreSpacing.space2,
        bottom: CoreSpacing.space2,
      ),
      child: Row(
        children: [
          CoreIconWidget(
            key: backKey,
            icon: CoreIcons.backspaceLeft,
            color: context.colorTheme.iconDark,
            padding: const EdgeInsets.all(CoreSpacing.space3),
            size: CoreIconSize.size24,
            semanticLabel: context.l10n.backLabel,
            onTap: onBack,
          ),
          const SizedBox(width: CoreSpacing.space2),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                key: titleKey,
                style: context.textTheme.titleMediumSemiBold.copyWith(
                  color: context.colorTheme.textHeadline,
                ),
              ),
            ),
          ),
          if (status case final status?) ...[
            const SizedBox(width: CoreSpacing.space2),
            PreviewStatusPill(status: status),
          ],
        ],
      ),
    );
  }
}
