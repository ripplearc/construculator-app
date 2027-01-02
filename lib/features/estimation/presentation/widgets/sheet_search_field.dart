import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

// TODO: [CA-1341](https://ripplearc.youtrack.cloud/issue/CA-1341) Use the CoreSearchBox Sheet variant directly and drop this wrapper.
/// Figma node 66342:169083 ("Search Bar", `Property 1=Sheet filled`): the
/// [CoreSearchBox] Sheet variant, which draws the one 1px
/// `colorTheme.lineMid` border and the 12px corners, filled with
/// `colorTheme.pageBackground` as the sheet is: white in the light theme, dark
/// grey in the dark one.
class SheetSearchField extends StatelessWidget {
  final TextEditingController controller;

  /// The grey text in the box while it is empty, such as "Search or type a
  /// material".
  final String hintText;

  final ValueChanged<String> onChanged;

  const SheetSearchField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: const Key('your_rates_search_field'),
      child: CoreSearchBox(
        hintText: hintText,
        controller: controller,
        onChanged: onChanged,
        type: CoreSearchBoxType.sheet,
        clearSemanticLabel: context.l10n.yourRatesClearSearchSemanticLabel,
      ),
    );
  }
}

/// The uppercase group heading on the rate sheets, such as YOUR RATES.
class SheetGroupHeading extends StatelessWidget {
  /// The heading text. It is shown in upper case.
  final String text;
  const SheetGroupHeading(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: context.textTheme.bodySmallSemiBold.copyWith(
      color: context.colorTheme.textBody,
    ),
  );
}
