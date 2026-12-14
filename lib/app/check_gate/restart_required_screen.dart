import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// Tells the user to close and reopen the app.
///
/// Shown for as long as the check-finished state is `RestartRequired`. It has
/// no button, because only a restart clears that state.
class RestartRequiredScreen extends StatelessWidget {
  /// A screen that asks for a restart.
  const RestartRequiredScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.colorTheme.pageBackground,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(CoreSpacing.space6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(
                  context.l10n.restartRequiredTitle,
                  textAlign: TextAlign.center,
                  style: context.textTheme.headlineMediumSemiBold.copyWith(
                    color: context.colorTheme.textHeadline,
                  ),
                ),
              ),
              const SizedBox(height: CoreSpacing.space3),
              Text(
                context.l10n.restartRequiredBody,
                textAlign: TextAlign.center,
                style: context.textTheme.bodyMediumRegular.copyWith(
                  color: context.colorTheme.textBody,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
