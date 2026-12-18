import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// One choice of the Markup sheet, drawn as a chip that fills its grid cell.
///
/// A chip with a [detail] shows the name over the detail, as the category
/// chips do.
// TODO: [CA-1610] replace with the CoreUI choice chip once it exists https://ripplearc.youtrack.cloud/issue/CA-1610
class MarkupChoiceChip extends StatelessWidget {
  static const _height = 44.0;
  static const _twoLineHeight = 52.0;

  /// The main text of the chip.
  final String label;

  /// A second line under [label], or null for a one-line chip.
  final String? detail;

  /// Whether the chip shows the applied choice.
  final bool isSelected;

  /// Called when the chip is tapped.
  final VoidCallback onTap;

  /// Creates a choice chip.
  const MarkupChoiceChip({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.detail,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colorTheme;
    final textColor = isSelected ? colors.textInverse : colors.textDark;
    final secondLine = detail;
    return Semantics(
      button: true,
      selected: isSelected,
      label: secondLine == null ? label : '$label $secondLine',
      // The label and tap here replace the two text lines inside the chip.
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(
            minHeight: secondLine == null ? _height : _twoLineHeight,
          ),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: CoreSpacing.space2),
          decoration: BoxDecoration(
            color: isSelected ? colors.buttonSurface : colors.chipGrey,
            borderRadius: BorderRadius.circular(CoreRadius.radius8),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                textAlign: TextAlign.center,
                style: context.textTheme.bodyMediumSemiBold.copyWith(
                  color: textColor,
                ),
              ),
              if (secondLine != null)
                Text(
                  secondLine,
                  textAlign: TextAlign.center,
                  style: context.textTheme.bodyMediumRegular.copyWith(
                    color: textColor,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
