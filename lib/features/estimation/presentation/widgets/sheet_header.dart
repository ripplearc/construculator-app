import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The header row of a bottom sheet: a back arrow on the left, then a title
/// with an optional line under it.
///
/// The back arrow closes the sheet, unless the sheet holds a [PopScope] that
/// asks first. Every sheet in the equipment flow uses
/// this one header, so the arrow and the text spacing match in all of them.
class SheetHeader extends StatelessWidget {
  /// Key of the back arrow, so tests and screen readers can find it.
  static const backButtonKey = Key('sheet_back_button');

  /// Key of the subtitle, so tests can find it.
  static const subtitleKey = Key('sheet_subtitle');

  /// The main line, in semibold. A long title is cut off with an ellipsis.
  final String title;

  /// An optional line under [title], in regular weight. It wraps rather than
  /// being cut, so the whole price still reads at large text sizes. When null,
  /// no line is drawn.
  final String? subtitle;

  static const double _titleTop = CoreSpacing.space1;

  const SheetHeader({super.key, required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    final colorTheme = context.colorTheme;
    final textTheme = context.textTheme;
    final subtitleText = subtitle;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CoreIconWidget(
          key: backButtonKey,
          icon: CoreIcons.arrowLeft,
          color: colorTheme.textLink,
          // The 48 dp tap area hangs below the arrow, so the arrow sits
          // 4 dp from the top, level with the title (storyboard `.sh-back`).
          padding: const EdgeInsets.fromLTRB(
            CoreSpacing.space3,
            _titleTop,
            CoreSpacing.space3,
            CoreSpacing.space5,
          ),
          size: CoreIconSize.size24,
          semanticLabel: context.l10n.backLabel,
          onTap: () => Navigator.of(context).maybePop(),
        ),
        Expanded(
          child: Padding(
            // TODO: [CA-1636] replace this header with CoreUI CoreSheetHeader. https://ripplearc.youtrack.cloud/issue/CA-1636
            padding: const EdgeInsets.only(
              top: _titleTop,
              right: CoreSpacing.space5,
              bottom: CoreSpacing.space2,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: textTheme.titleMediumSemiBold.copyWith(
                    color: colorTheme.textHeadline,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitleText != null)
                  Text(
                    subtitleText,
                    key: subtitleKey,
                    style: textTheme.bodyMediumRegular.copyWith(
                      color: colorTheme.textBody,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
