import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// One choice of the Markup sheet, drawn as a chip that fills its grid cell.
///
/// A chip with a [detail] shows the name over the detail, as the category
/// chips do.
// TODO: [CA-1610] replace with the CoreUI choice chip once it exists https://ripplearc.youtrack.cloud/issue/CA-1610
class MarkupChoiceChip extends StatefulWidget {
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
  State<MarkupChoiceChip> createState() => _MarkupChoiceChipState();
}

class _MarkupChoiceChipState extends State<MarkupChoiceChip> {
  bool _isPressed = false;
  bool _hasFocus = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorTheme;
    final isSelected = widget.isSelected;
    final textColor = isSelected ? colors.textLink : colors.textDark;
    final secondLine = widget.detail;
    final shape = BorderRadius.circular(CoreSpacing.space7);
    final fill = _isPressed
        ? colors.backgroundGrayMid
        : (isSelected ? colors.chipBlue : colors.pageBackground);
    return Semantics(
      button: true,
      selected: isSelected,
      label: secondLine == null ? widget.label : '${widget.label} $secondLine',
      // The label and tap here replace the two text lines inside the chip.
      excludeSemantics: true,
      onTap: widget.onTap,
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: shape,
        onHighlightChanged: (value) => setState(() => _isPressed = value),
        onFocusChange: (value) => setState(() => _hasFocus = value),
        child: Container(
          constraints: BoxConstraints(
            minHeight: secondLine == null
                ? MarkupChoiceChip._height
                : MarkupChoiceChip._twoLineHeight,
          ),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: CoreSpacing.space2),
          decoration: BoxDecoration(
            color: fill,
            border: Border.all(
              color: _hasFocus
                  ? colors.outlineFocus
                  : (isSelected ? colors.textLink : colors.lineMid),
              width: _hasFocus || isSelected ? 2 : 1,
            ),
            borderRadius: shape,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.label,
                textAlign: TextAlign.center,
                style:
                    (secondLine != null
                            ? context.textTheme.bodyMediumRegular
                            : isSelected
                            ? context.textTheme.bodyMediumSemiBold
                            : context.textTheme.bodyMediumRegular)
                        .copyWith(color: textColor),
              ),
              if (secondLine != null)
                Text(
                  secondLine,
                  textAlign: TextAlign.center,
                  style: context.textTheme.bodyLargeSemiBold.copyWith(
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
