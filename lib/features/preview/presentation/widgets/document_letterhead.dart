import 'package:construculator/features/preview/domain/entities/preview_document_entity.dart';
import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/features/preview/presentation/formatters/preview_date_formatter.dart';
import 'package:construculator/features/preview/presentation/widgets/document_placeholder.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The top of the document: the company name, the estimate name and the
/// reference line, then the band with the client's name and the valid-until
/// date.
///
/// With the edit callbacks set, each name can be changed: a placeholder is
/// tapped to add one, and a pencil beside a name edits it. Focus returns to
/// what opened the sheet.
class DocumentLetterhead extends StatefulWidget {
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

  /// Key of the pencil beside the company name.
  static const editCompanyNameKey = Key('preview_edit_company_name');

  /// Key of the pencil beside the name under Prepared for.
  static const editPreparedForKey = Key('preview_edit_prepared_for');

  /// Opens the company name sheet and completes when it closes. When null, the
  /// company name cannot be changed.
  final AsyncCallback? onEditCompanyName;

  /// Opens the Prepared for sheet and completes when it closes. When null, the
  /// name cannot be changed.
  final AsyncCallback? onEditPreparedFor;

  /// Creates the letterhead.
  const DocumentLetterhead({
    super.key,
    required this.document,
    this.onEditCompanyName,
    this.onEditPreparedFor,
  });

  @override
  State<DocumentLetterhead> createState() => _DocumentLetterheadState();
}

class _DocumentLetterheadState extends State<DocumentLetterhead> {
  static const double _pencilSize = CoreSpacing.space5;
  static const double _companyLineHeight = CoreSpacing.space7;
  static const double _nameLineHeight = CoreSpacing.space5;

  final _companyFocus = FocusNode();
  final _preparedForFocus = FocusNode();

  PreviewDocument get document => widget.document;

  // Adding or removing the company name swaps the control that holds focus, so
  // focus is put back on the one that replaces it.
  @override
  void didUpdateWidget(DocumentLetterhead oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wasSet = oldWidget.document.companyName != null;
    if (wasSet == (document.companyName != null)) return;
    if (!_companyFocus.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      (_companyFocus.traversalDescendants.firstOrNull ?? _companyFocus)
          .requestFocus();
    });
  }

  @override
  void dispose() {
    _companyFocus.dispose();
    _preparedForFocus.dispose();
    super.dispose();
  }

  Future<void> _edit(AsyncCallback open, FocusNode opener) async {
    await open();
    if (!mounted) return;
    (opener.traversalDescendants.firstOrNull ?? opener).requestFocus();
  }

  VoidCallback? _opening(AsyncCallback? open, FocusNode opener) =>
      open == null ? null : () => _edit(open, opener);

  // The 48 dp tap area hangs below the text, so the letterhead keeps the
  // storyboard's spacing.
  Widget _editable({
    required Widget name,
    required bool isSet,
    required VoidCallback? onTap,
    required FocusNode focusNode,
    required Key pencilKey,
    required String pencilLabel,
    required double textTop,
    required double lineHeight,
  }) {
    if (onTap == null) return name;
    final placedName = Padding(
      padding: EdgeInsets.only(top: textTop),
      child: name,
    );
    if (!isSet) {
      return InkWell(
        focusNode: focusNode,
        onTap: onTap,
        child: Semantics(
          button: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: CoreSpacing.space12,
              minWidth: CoreSpacing.space12,
            ),
            child: Align(
              alignment: Alignment.topLeft,
              widthFactor: 1,
              heightFactor: 1,
              child: placedName,
            ),
          ),
        ),
      );
    }
    final iconTop = textTop + (lineHeight - _pencilSize) / 2;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: GestureDetector(
            excludeFromSemantics: true,
            onTap: onTap,
            child: placedName,
          ),
        ),
        Focus(
          focusNode: focusNode,
          canRequestFocus: false,
          skipTraversal: true,
          child: CoreIconWidget(
            key: pencilKey,
            icon: CoreIcons.edit,
            color: context.colorTheme.textLink,
            size: _pencilSize,
            padding: EdgeInsets.fromLTRB(
              (CoreSpacing.space12 - _pencilSize) / 2,
              iconTop,
              (CoreSpacing.space12 - _pencilSize) / 2,
              CoreSpacing.space12 - _pencilSize - iconTop,
            ),
            semanticLabel: pencilLabel,
            onTap: onTap,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorTheme;
    final text = context.textTheme;
    final l10n = context.l10n;
    final companyName = document.companyName;
    final reference = document.reference;
    final editCompanyName = _opening(widget.onEditCompanyName, _companyFocus);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: editCompanyName,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              CoreSpacing.space5,
              // The company name's tap area carries half of the top space.
              editCompanyName == null ? CoreSpacing.space4 : CoreSpacing.space2,
              CoreSpacing.space5,
              CoreSpacing.space4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _editable(
                  isSet: companyName != null,
                  onTap: editCompanyName,
                  focusNode: _companyFocus,
                  pencilKey: DocumentLetterhead.editCompanyNameKey,
                  pencilLabel: l10n.previewEditCompanyName,
                  textTop: CoreSpacing.space2,
                  lineHeight: _companyLineHeight,
                  name: companyName == null
                      ? DocumentPlaceholder(
                          key: DocumentLetterhead.companyNamePlaceholderKey,
                          text: l10n.previewCompanyNamePlaceholder,
                          style: text.titleLargeSemiBold,
                        )
                      : Text(
                          companyName,
                          key: DocumentLetterhead.companyNameKey,
                          style: text.titleLargeSemiBold.copyWith(
                            color: colors.textHeadline,
                          ),
                        ),
                ),
                if (editCompanyName == null)
                  const SizedBox(height: CoreSpacing.space1),
                Text(
                  document.estimateName,
                  key: DocumentLetterhead.estimateNameKey,
                  style: text.bodyMediumRegular.copyWith(
                    color: colors.textBody,
                  ),
                ),
                if (reference != null) ...[
                  const SizedBox(height: CoreSpacing.space1),
                  Text(
                    _referenceLine(l10n, reference),
                    key: DocumentLetterhead.referenceKey,
                    style: text.bodySmallRegular.copyWith(
                      color: colors.textBody,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        ColoredBox(
          key: DocumentLetterhead.ruleKey,
          color: colors.iconDark,
          child: const SizedBox(height: DocumentLetterhead._ruleWidth),
        ),
        DecoratedBox(
          key: DocumentLetterhead.clientBandKey,
          decoration: BoxDecoration(
            color: colors.backgroundGrayLight,
            border: Border(bottom: BorderSide(color: colors.lineLight)),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              CoreSpacing.space5,
              CoreSpacing.space4,
              CoreSpacing.space5,
              // The tap area under the client's name is the bottom space.
              widget.onEditPreparedFor == null ? CoreSpacing.space4 : 0,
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
        _editable(
          isSet: name != null,
          onTap: _opening(widget.onEditPreparedFor, _preparedForFocus),
          focusNode: _preparedForFocus,
          pencilKey: DocumentLetterhead.editPreparedForKey,
          pencilLabel: l10n.previewEditPreparedFor,
          textTop: 0,
          lineHeight: _nameLineHeight,
          name: name == null
              ? DocumentPlaceholder(
                  key: DocumentLetterhead.preparedForPlaceholderKey,
                  text: l10n.previewPreparedForPlaceholder,
                  style: text.bodyMediumMedium,
                )
              : Text(
                  name,
                  key: DocumentLetterhead.preparedForNameKey,
                  style: text.bodyMediumMedium.copyWith(
                    color: colors.textHeadline,
                  ),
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
          key: DocumentLetterhead.validUntilKey,
          style: text.bodyMediumMedium.copyWith(color: colors.textHeadline),
        ),
      ],
    );
  }
}
