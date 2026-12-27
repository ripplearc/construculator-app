import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/material.dart';

/// Link-coloured text with a grey dashed underline, shown where the document has no
/// value yet, such as "Add your company name". Only the app shows it, the sent
/// copy leaves the spot out.
class DocumentPlaceholder extends StatelessWidget {
  /// What the empty spot asks for.
  final String text;

  /// The text style of the placeholder.
  final TextStyle? style;

  /// Creates a placeholder.
  const DocumentPlaceholder({super.key, required this.text, this.style});

  @override
  Widget build(BuildContext context) {
    final color = context.colorTheme.textLink;
    return Text(
      text,
      style: (style ?? context.textTheme.bodyLargeRegular).copyWith(
        color: color,
        decoration: TextDecoration.underline,
        decorationStyle: TextDecorationStyle.dashed,
        decorationColor: context.colorTheme.lineLight,
      ),
    );
  }
}
