import 'package:construculator/features/estimation/presentation/widgets/sheet_surface.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The rounded frame around one cost line on the estimate screen. The line
/// added last takes a blue border and a blue fill; every other line has a grey
/// border and a white fill. Every card has the library's small card shadow. The
/// highlight changes only the colours: it adds no shadow of its own, has no
/// animation, and does not change the corners or padding.
class CostLineCardFrame extends StatelessWidget {
  static const double _cornerRadius = 14;
  static const double _horizontalPadding = 17;
  static const double _topPadding = 15;
  static const double _bottomPadding = 14;

  /// Whether this is the line that was just added.
  final bool isHighlighted;

  /// Called when the user taps the line.
  final VoidCallback? onTap;

  /// The line's text and tags.
  final Widget child;

  /// Shown under [child], inside the frame, such as a tag with its own button.
  ///
  /// The card reads [child] to a screen reader as one tappable node. The
  /// footer stays out of that node, so a button in it can be reached on its
  /// own. A tap on the footer outside such a button still calls [onTap].
  final Widget? footer;

  const CostLineCardFrame({
    super.key,
    required this.isHighlighted,
    required this.child,
    this.onTap,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    final colorTheme = context.colorTheme;
    final footer = this.footer;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isHighlighted
            ? colorTheme.backgroundBlueLight
            : sheetSurface(context),
        borderRadius: BorderRadius.circular(_cornerRadius),
        boxShadow: CoreShadows.small,
        border: Border.all(
          color: isHighlighted
              ? colorTheme.tabsHighlight
              : colorTheme.lineLight,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  _horizontalPadding,
                  _topPadding,
                  _horizontalPadding,
                  footer == null ? _bottomPadding : 0,
                ),
                child: child,
              ),
            ),
          ),
          if (footer != null)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  _horizontalPadding,
                  0,
                  _horizontalPadding,
                  _bottomPadding,
                ),
                child: footer,
              ),
            ),
        ],
      ),
    );
  }
}
