import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The part of the Preview page that stays in place under the document: the
/// Markup sheet and the "Continue to send" button.
class PreviewBottomBar extends StatelessWidget {
  /// Key of the "Continue to send" button.
  static const continueKey = Key('preview_continue_to_send_button');

  /// The Markup sheet above the button, or null while it is not built. At the
  /// Quantities level the page puts the blue note here instead.
  final Widget? markupSheet;

  /// Called when "Continue to send" is tapped.
  final VoidCallback onContinue;

  /// Creates the bottom bar.
  const PreviewBottomBar({
    super.key,
    required this.markupSheet,
    required this.onContinue,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colorTheme.pageBackground,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(CoreSpacing.space6),
        ),
        boxShadow: CoreShadows.medium,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(CoreSpacing.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ?markupSheet,
              CoreButton(
                key: continueKey,
                label: context.l10n.previewContinueToSend,
                onPressed: onContinue,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
