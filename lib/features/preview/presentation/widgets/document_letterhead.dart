import 'package:construculator/features/preview/domain/entities/preview_document_entity.dart';
import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/features/preview/presentation/formatters/preview_date_formatter.dart';
import 'package:construculator/features/preview/presentation/widgets/document_placeholder.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The top of the document: the company name, the estimate name and the
/// reference line, then the band with the client's name and the valid-until
/// date.
// TODO: [CA-1613] Add the Edit company name and Edit name under Prepared for pencils. https://ripplearc.youtrack.cloud/issue/CA-1613
class DocumentLetterhead extends StatelessWidget {
  static const double _ruleWidth = 2;

  /// Key of the dark blue rule under the estimate name.
  static const ruleKey = Key('preview_letterhead_rule');

  /// Key of the grey band with the client's name and the valid-until date.
  static const clientBandKey = Key('preview_client_band');

  /// Key of the company name.
  static const companyNameKey = Key('preview_company_name');

  /// Key of the dashed line shown while no company name is set.
  static const companyNamePlaceholderKey = Key(
    'preview_company_name_placeholder',
  );

  /// Key of the estimate name.
  static const estimateNameKey = Key('preview_estimate_name');

  /// Key of the line with the estimate number and the send date.
  static const referenceKey = Key('preview_reference_line');

  /// Key of the name under Prepared for.
  static const preparedForNameKey = Key('preview_prepared_for_name');

  /// Key of the dashed line shown while no client name is set.
  static const preparedForPlaceholderKey = Key(
    'preview_prepared_for_placeholder',
  );

  /// Key of the valid-until text.
  static const validUntilKey = Key('preview_valid_until');

  /// The document to print.
  final PreviewDocument document;

  /// Creates the letterhead.
  const DocumentLetterhead({super.key, required this.document});

  @override
  Widget build(BuildContext context) {
    final colors = context.colorTheme;
    final text = context.textTheme;
    final l10n = context.l10n;
    final companyName = document.companyName;
    final reference = document.reference;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            CoreSpacing.space5,
            CoreSpacing.space4,
            CoreSpacing.space5,
            CoreSpacing.space3,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              companyName == null
                  ? DocumentPlaceholder(
                      key: companyNamePlaceholderKey,
                      text: l10n.previewCompanyNamePlaceholder,
                      style: text.titleLargeSemiBold,
                    )
                  : Text(
                      companyName,
                      key: companyNameKey,
                      style: text.titleLargeSemiBold.copyWith(
                        color: colors.textHeadline,
                      ),
                    ),
              const SizedBox(height: CoreSpacing.space1),
              Text(
                document.estimateName,
                key: estimateNameKey,
                style: text.bodyMediumRegular.copyWith(color: colors.textBody),
              ),
              if (reference != null) ...[
                const SizedBox(height: CoreSpacing.space1),
                Text(
                  _referenceLine(l10n, reference),
                  key: referenceKey,
                  style: text.bodySmallRegular.copyWith(color: colors.textBody),
                ),
              ],
            ],
          ),
        ),
        ColoredBox(
          key: ruleKey,
          color: colors.iconDark,
          child: const SizedBox(height: _ruleWidth),
        ),
        DecoratedBox(
          key: clientBandKey,
          decoration: BoxDecoration(
            color: colors.backgroundGrayLight,
            border: Border(bottom: BorderSide(color: colors.lineLight)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: CoreSpacing.space5,
              vertical: CoreSpacing.space3,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _preparedFor(context)),
                if (document.showsValidUntil) ...[
                  const SizedBox(width: CoreSpacing.space4),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _validUntil(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _referenceLine(AppLocalizations l10n, PreviewReference reference) {
    final number = '${reference.number}';
    final date = PreviewDateFormatter.documentDate(
      reference.sentAt,
      l10n.localeName,
    );
    return switch (reference.kind) {
      PreviewReferenceKind.estimate => l10n.previewReferenceLine(number, date),
      PreviewReferenceKind.scope => l10n.previewScopeReferenceLine(
        number,
        date,
      ),
    };
  }

  Widget _preparedFor(BuildContext context) {
    final colors = context.colorTheme;
    final text = context.textTheme;
    final l10n = context.l10n;
    final name = document.preparedForName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.previewPreparedForLabel,
          style: text.bodySmallSemiBold.copyWith(color: colors.textHeadline),
        ),
        const SizedBox(height: CoreSpacing.space1),
        name == null
            ? DocumentPlaceholder(
                key: preparedForPlaceholderKey,
                text: l10n.previewPreparedForPlaceholder,
                style: text.bodyMediumMedium,
              )
            : Text(
                name,
                key: preparedForNameKey,
                style: text.bodyMediumMedium.copyWith(
                  color: colors.textHeadline,
                ),
              ),
      ],
    );
  }

  Widget _validUntil(BuildContext context) {
    final colors = context.colorTheme;
    final text = context.textTheme;
    final l10n = context.l10n;
    final validUntil = document.validUntil;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          l10n.previewValidUntilLabel,
          style: text.bodySmallSemiBold.copyWith(color: colors.textHeadline),
        ),
        const SizedBox(height: CoreSpacing.space1),
        Text(
          validUntil == null
              ? l10n.previewValidUntilBeforeSend(
                  SentEstimateSnapshot.validForDays,
                )
              : PreviewDateFormatter.documentDate(validUntil, l10n.localeName),
          key: validUntilKey,
          style: text.bodyMediumMedium.copyWith(color: colors.textHeadline),
        ),
      ],
    );
  }
}
