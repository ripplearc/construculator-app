import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// What the full history list shows while the phone holds no session:
/// "No calculations yet" over "Your finished calculations show here." (UX
/// Design Doc Section 1.6; decision tree row 608).
class CalculatorHistoryEmptyState extends StatelessWidget {
  /// Creates the empty state.
  const CalculatorHistoryEmptyState({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(CoreSpacing.space6),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: CoreSpacing.space2,
      children: [
        Text(
          context.l10n.calculationsEmptyTitle,
          textAlign: TextAlign.center,
          style: context.textTheme.titleMediumSemiBold.copyWith(
            color: context.colorTheme.textDark,
          ),
        ),
        Text(
          context.l10n.calculationsEmptyBody,
          textAlign: TextAlign.center,
          style: context.textTheme.bodyMediumRegular.copyWith(
            color: context.colorTheme.textDark,
          ),
        ),
      ],
    ),
  );
}
