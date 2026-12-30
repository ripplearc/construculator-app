import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// A bottom sheet that looks like [CoreQuickSheet] and can hold a red Alert
/// 4 px above its top edge, over the scrim (decision tree row 612).
/// [CoreQuickSheet] draws its card itself, so nothing can stand above it.
///
/// The Alert never covers the sheet. With too little room for both, the Alert
/// sits under the status bar and the sheet gets shorter: its content scrolls,
/// with its end in view, where the keys are. An Alert that needs more than
/// half of the room above the keyboard scrolls too. A tap beside the Alert
/// closes the sheet, as a tap on the scrim does; a tap on the Alert does not.
class AlertAboveSheet extends StatelessWidget {
  /// The Alert, or `null` while there is none.
  final Widget? alert;

  /// The content of the sheet, drawn under the handle and above the
  /// keyboard.
  final Widget child;

  /// A sheet of [child] with [alert] above it.
  const AlertAboveSheet({super.key, required this.alert, required this.child});

  /// The key of the sheet's card, for tests.
  static const Key cardKey = Key('alert_above_sheet_card');

  /// The key of the Alert's place above the card, its 4 px gap included, for
  /// tests.
  static const Key alertAreaKey = Key('alert_above_sheet_alert_area');

  static const double _maxHeightRatio = 0.9;
  static const Radius _cornerRadius = Radius.circular(28);
  static const Radius _handleRadius = Radius.circular(100);

  /// Opens the widget [builder] makes, which draws an [AlertAboveSheet], and
  /// completes when it closes.
  static Future<void> show(
    BuildContext context, {
    required WidgetBuilder builder,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.colorTheme.transparent,
    builder: builder,
  );

  @override
  Widget build(BuildContext context) {
    // showModalBottomSheet takes the status bar out of the sheet's
    // MediaQuery, so its height is read from the view.
    final statusBarHeight = MediaQueryData.fromView(
      View.of(context),
    ).viewPadding.top;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final room =
        screenHeight -
        statusBarHeight -
        MediaQuery.viewInsetsOf(context).bottom;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: screenHeight - statusBarHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (alert case final alert?)
            ConstrainedBox(
              key: alertAreaKey,
              constraints: BoxConstraints(maxHeight: room / 2),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: () => Navigator.maybePop(context),
                child: SingleChildScrollView(
                  primary: false,
                  padding: const EdgeInsets.fromLTRB(
                    CoreSpacing.space4,
                    0,
                    CoreSpacing.space4,
                    CoreSpacing.space1,
                  ),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: () {},
                    child: alert,
                  ),
                ),
              ),
            ),
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: screenHeight * _maxHeightRatio,
              ),
              child: _card(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context) {
    const corners = BorderRadius.vertical(top: _cornerRadius);
    final fill = context.colorTheme.pageBackground;
    // The card is filled twice, as CoreQuickSheet does it, so that the edge of
    // the corners looks the same.
    return ClipRRect(
      key: cardKey,
      borderRadius: corners,
      child: ColoredBox(
        color: fill,
        child: SafeArea(
          top: false,
          child: DecoratedBox(
            decoration: BoxDecoration(color: fill, borderRadius: corners),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _handle(context),
                Flexible(
                  child: SingleChildScrollView(reverse: true, child: child),
                ),
                SizedBox(height: MediaQuery.viewInsetsOf(context).bottom),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _handle(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: CoreSpacing.space4),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: context.colorTheme.lineDarkOutline,
        borderRadius: const BorderRadius.all(_handleRadius),
      ),
      child: const SizedBox(
        width: CoreSpacing.space8,
        height: CoreSpacing.space1,
      ),
    ),
  );
}
