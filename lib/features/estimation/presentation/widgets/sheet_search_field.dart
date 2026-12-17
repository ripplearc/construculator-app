import 'package:construculator/features/estimation/presentation/widgets/sheet_surface.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

// TODO: [CA-1341](https://ripplearc.youtrack.cloud/issue/CA-1341) Move this white sheet search box into CoreUI and drop the app copy.
/// Figma node 66342:169083 ("Search Bar", `Property 1=Sheet filled`): the
/// [CoreSearchBox] Sheet variant, which draws the one 1px
/// `colorTheme.lineMid` border and the 12px corners, on the sheet's white
/// fill.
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
    final theme = Theme.of(context);
    return KeyedSubtree(
      key: const Key('your_rates_search_field'),
      // TODO: [CA-1251](https://ripplearc.youtrack.cloud/issue/CA-1251) Drop this theme override once CoreUI has a white sheet surface.
      child: Theme(
        data: theme.copyWith(
          extensions: [
            for (final extension in theme.extensions.values)
              if (extension is AppColorsExtension)
                extension.copyWith(pageBackground: sheetSurface(context))
              else
                extension,
          ],
        ),
        child: CoreSearchBox(
          hintText: hintText,
          controller: controller,
          onChanged: onChanged,
          type: CoreSearchBoxType.sheet,
          clearSemanticLabel: context.l10n.yourRatesClearSearchSemanticLabel,
        ),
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
