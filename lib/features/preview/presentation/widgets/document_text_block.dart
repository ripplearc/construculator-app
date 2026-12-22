import 'package:construculator/features/preview/presentation/widgets/document_placeholder.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// A block of free text in the document, such as the scope of work or the
/// terms.
///
/// With text, it shows the heading and the text. Without, it shows only a
/// dashed placeholder and no heading.
// TODO: [CA-1614] Add the Edit scope of work and Edit terms pencils and open the editor from the placeholder. https://ripplearc.youtrack.cloud/issue/CA-1614
class DocumentTextBlock extends StatelessWidget {
  /// The heading, for example "Scope of work".
  final String heading;

  /// What the placeholder asks for, for example "Add the scope of work".
  final String placeholder;

  /// The text, or null while it is empty.
  final String? text;

  /// Whether the block sits on the light grey band, as the terms do.
  final bool shaded;

  /// Whether the text is set small, as the terms are, instead of body size.
  final bool smallBody;

  /// Creates a block.
  const DocumentTextBlock({
    super.key,
    required this.heading,
    required this.placeholder,
    required this.text,
    this.shaded = false,
    this.smallBody = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colorTheme;
    final styles = context.textTheme;
    final body = text;
    return ColoredBox(
      color: shaded ? colors.backgroundGrayLight : colors.pageBackground,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: CoreSpacing.space5,
          vertical: CoreSpacing.space4,
        ),
        child: body == null
            ? Align(
                alignment: Alignment.centerLeft,
                child: DocumentPlaceholder(
                  text: placeholder,
                  style: styles.bodySmallRegular,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    heading,
                    style: styles.bodySmallSemiBold.copyWith(
                      color: colors.textHeadline,
                    ),
                  ),
                  const SizedBox(height: CoreSpacing.space2),
                  Text(
                    body,
                    style:
                        (smallBody
                                ? styles.bodySmallRegular
                                : styles.bodyMediumRegular)
                            .copyWith(color: colors.textBody),
                  ),
                ],
              ),
      ),
    );
  }
}
