import 'package:construculator/features/preview/domain/entities/preview_document_entity.dart';
import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/features/preview/presentation/formatters/preview_date_formatter.dart';
import 'package:construculator/features/preview/presentation/widgets/document_placeholder.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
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
    this.companyLineFocus,
  });

  /// Holds the focus of the company line. The letterhead makes its own when
  /// this is null. Focus it with [focusControlOf].
  final FocusNode? companyLineFocus;

  /// Moves focus to the control under [line], or to [line] when it is the
  /// control itself.
  static void focusControlOf(FocusNode line) =>
      (line.traversalDescendants.firstOrNull ?? line).requestFocus();

  @override
  State<DocumentLetterhead> createState() => _DocumentLetterheadState();
}

class _DocumentLetterheadState extends State<DocumentLetterhead> {
  static const double _tapSize = CoreSpacing.space12;
  static const double _pencilSize = CoreSpacing.space5;
  static const double _bandPadding = CoreSpacing.space3;

  final _ownCompanyFocus = FocusNode();
  final _preparedForFocus = FocusNode();

  PreviewDocument get document => widget.document;

  FocusNode get _companyFocus => widget.companyLineFocus ?? _ownCompanyFocus;

  @override
  void didUpdateWidget(DocumentLetterhead oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.document;
    _keepFocus(_companyFocus, old.companyName, document.companyName);
    _keepFocus(
      _preparedForFocus,
      old.preparedForName,
      document.preparedForName,
    );
  }

  @override
  void dispose() {
    _ownCompanyFocus.dispose();
    _preparedForFocus.dispose();
    super.dispose();
  }

  void _keepFocus(FocusNode opener, String? before, String? after) {
    if ((before == null) == (after == null) || !opener.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) DocumentLetterhead.focusControlOf(opener);
    });
  }

  Future<void> _edit(AsyncCallback open, FocusNode opener) async {
    await open();
    if (mounted) DocumentLetterhead.focusControlOf(opener);
  }

  VoidCallback? _opening(AsyncCallback? open, FocusNode opener) =>
      open == null ? null : () => _edit(open, opener);

  Widget _placeholderButton({
    required FocusNode focusNode,
    required VoidCallback onTap,
    required Widget child,
  }) => InkWell(
    focusNode: focusNode,
    onTap: onTap,
    child: Semantics(
      button: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: _tapSize,
          minWidth: _tapSize,
        ),
        child: Align(
          alignment: Alignment.topLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: child,
        ),
      ),
    ),
  );

  Widget _pencil({
    required Key key,
    required String label,
    required FocusNode focusNode,
    required VoidCallback onTap,
    required double top,
    required double right,
  }) => Focus(
    focusNode: focusNode,
    canRequestFocus: false,
    child: CoreIconWidget(
      key: key,
      icon: CoreIcons.edit,
      color: context.colorTheme.textLink,
      size: _pencilSize,
      padding: EdgeInsets.fromLTRB(
        _tapSize - _pencilSize - right,
        top,
        right,
        _tapSize - _pencilSize - top,
      ),
      semanticLabel: label,
      onTap: onTap,
    ),
  );

  Widget _companyName(BuildContext context, VoidCallback? onTap) {
    final text = context.textTheme;
    final l10n = context.l10n;
    final companyName = document.companyName;
    final name = Padding(
      padding: const EdgeInsets.only(
        top: CoreSpacing.space4,
        bottom: CoreSpacing.space1,
      ),
      child: companyName == null
          ? DocumentPlaceholder(
              key: DocumentLetterhead.companyNamePlaceholderKey,
              text: l10n.previewCompanyNamePlaceholder,
              style: text.titleLargeSemiBold,
            )
          : Text(
              companyName,
              key: DocumentLetterhead.companyNameKey,
              style: text.titleLargeSemiBold.copyWith(
                color: context.colorTheme.textHeadline,
              ),
            ),
    );
    if (onTap == null) return name;
    if (companyName == null) {
      return _placeholderButton(
        focusNode: _companyFocus,
        onTap: onTap,
        child: name,
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: name),
        _pencil(
          key: DocumentLetterhead.editCompanyNameKey,
          label: l10n.previewEditCompanyName,
          focusNode: _companyFocus,
          onTap: onTap,
          top: CoreSpacing.space5,
          right: 0,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorTheme;
    final text = context.textTheme;
    final l10n = context.l10n;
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
            padding: const EdgeInsets.fromLTRB(
              CoreSpacing.space5,
              0,
              CoreSpacing.space5,
              CoreSpacing.space3,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _companyName(context, editCompanyName),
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
            padding: const EdgeInsets.symmetric(horizontal: CoreSpacing.space5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _preparedFor(context)),
                if (document.showsValidUntil) ...[
                  const SizedBox(width: CoreSpacing.space4),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: _bandPadding,
                        ),
                        child: _validUntil(context),
                      ),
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

  Widget _preparedFor(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final colors = context.colorTheme;
      final text = context.textTheme;
      final l10n = context.l10n;
      final onTap = _opening(widget.onEditPreparedFor, _preparedForFocus);
      final name = document.preparedForName;
      final labelAndName = Padding(
        padding: const EdgeInsets.symmetric(vertical: _bandPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Takes no width, so the pencil stays beside a short name.
            SizedBox(
              width: 0,
              child: OverflowBox(
                alignment: Alignment.topLeft,
                maxWidth: constraints.maxWidth,
                fit: OverflowBoxFit.deferToChild,
                child: Text(
                  l10n.previewPreparedForLabel,
                  style: text.bodySmallSemiBold.copyWith(
                    color: colors.textHeadline,
                  ),
                ),
              ),
            ),
            const SizedBox(height: CoreSpacing.space1),
            name == null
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
          ],
        ),
      );
      if (onTap == null) return labelAndName;
      if (name == null) {
        return _placeholderButton(
          focusNode: _preparedForFocus,
          onTap: onTap,
          child: labelAndName,
        );
      }
      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Flexible(
            child: GestureDetector(
              excludeFromSemantics: true,
              onTap: onTap,
              child: labelAndName,
            ),
          ),
          _pencil(
            key: DocumentLetterhead.editPreparedForKey,
            label: l10n.previewEditPreparedFor,
            focusNode: _preparedForFocus,
            onTap: onTap,
            top: _tapSize - _pencilSize - _bandPadding,
            right: (_tapSize - _pencilSize) / 2,
          ),
        ],
      );
    },
  );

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
