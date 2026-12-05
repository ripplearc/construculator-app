import 'package:construculator/features/estimation/presentation/widgets/sheet_surface.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The rounded frame around one cost line on the estimate screen. The line
/// added last takes a blue border and a blue fill; every other line has a grey
/// border and a white fill. Every card has the library's small card shadow. The
/// highlight changes only the colours: it adds no shadow of its own, has no
/// animation, and does not change the corners or padding.
///
/// A line that is not a cost yet, such as an unfinished line, takes a dashed
/// border instead of the solid one.
class CostLineCardFrame extends StatelessWidget {
  static const double _cornerRadius = 14;
  static const double _horizontalPadding = 17;
  static const double _topPadding = 15;
  static const double _bottomPadding = 14;
  static const double _dashLength = 3;
  static const double _dashGap = 2;

  /// Whether this is the line that was just added.
  final bool isHighlighted;

  /// Whether the border is dashed, for a line that is not a cost yet.
  final bool isDashed;

  /// Called when the user taps the line.
  final VoidCallback? onTap;

  /// The line's text and tags.
  final Widget child;

  const CostLineCardFrame({
    super.key,
    required this.isHighlighted,
    required this.child,
    this.isDashed = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorTheme = context.colorTheme;
    final card = DecoratedBox(
      decoration: BoxDecoration(
        color: isHighlighted
            ? colorTheme.backgroundBlueLight
            : sheetSurface(context),
        borderRadius: BorderRadius.circular(_cornerRadius),
        boxShadow: CoreShadows.small,
        border: isDashed
            ? null
            : Border.all(
                color: isHighlighted
                    ? colorTheme.tabsHighlight
                    : colorTheme.lineLight,
              ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          _horizontalPadding,
          _topPadding,
          _horizontalPadding,
          _bottomPadding,
        ),
        child: child,
      ),
    );
    return MergeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: isDashed
            ? DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: CoreDashedBorderDecoration(
                  color: colorTheme.lineMid,
                  strokeWidth: 1,
                  radius: _cornerRadius,
                  dashLength: _dashLength,
                  gapLength: _dashGap,
                ),
                child: card,
              )
            : card,
      ),
    );
  }
}
