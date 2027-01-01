import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/features/calculator/presentation/widgets/alert_above_editor.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// A [CoreValueEditorSheet] that says a refusal of the store in the red Alert
/// 4 px above the sheet, with no timer (UX Design Doc term 2.16; decision
/// tree rows 505 and 525).
///
/// The sheet stays open with its fields as typed. The Alert's close key, the
/// next commit, a change in a field or closing the sheet removes the Alert. A
/// screen reader hears its words when it shows.
class CalculatorStoreEditor extends StatefulWidget {
  /// Writes the words of the Alert.
  final CalculatorLabelFormatter labels;

  /// Asks the store to take what the fields say: `null` closes the editor,
  /// and a message keeps it open under the Alert. Without it the editor
  /// closes on the commit.
  final Future<CalculatorToast?> Function(List<String> fields)? onSubmit;

  /// Builds the sheet with the `onSubmit` it has to pass on.
  final CoreValueEditorSheet Function(CoreSizeEntrySubmit? onSubmit)
  editorBuilder;

  /// The editor [editorBuilder] makes, whose commits go to [onSubmit].
  const CalculatorStoreEditor({
    super.key,
    required this.labels,
    required this.onSubmit,
    required this.editorBuilder,
  });

  /// The key of the red Alert above the editor sheet.
  static const Key alertKey = Key('calculator_store_editor_alert');

  /// Opens the editor over the page at [context] and completes when it
  /// closes: with the fields as typed once they were committed, or `null`.
  static Future<SizeEntryResult?> show({
    required BuildContext context,
    required CalculatorLabelFormatter labels,
    required Future<CalculatorToast?> Function(List<String> fields)? onSubmit,
    required CoreValueEditorSheet Function(CoreSizeEntrySubmit? onSubmit)
    editorBuilder,
  }) => showModalBottomSheet<SizeEntryResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.colorTheme.transparent,
    elevation: 0,
    builder: (_) => CalculatorStoreEditor(
      labels: labels,
      onSubmit: onSubmit,
      editorBuilder: editorBuilder,
    ),
  );

  @override
  State<CalculatorStoreEditor> createState() => _CalculatorStoreEditorState();
}

class _CalculatorStoreEditorState extends State<CalculatorStoreEditor> {
  CalculatorToast? _refusal;
  RenderBox? _fieldsBox;
  final Map<TextEditingController, String> _refusedTexts = {};

  @override
  void dispose() {
    _stopWatchingFields();
    super.dispose();
  }

  Future<CoreValueEditorError?> _submit(SizeEntryResult result) async {
    _removeAlert();
    final refusal = await widget.onSubmit?.call(result.values);
    if (refusal == null || !mounted) return null;
    _watchFields();
    setState(() => _refusal = refusal);
    final body = widget.labels.toastBody(refusal);
    SemanticsService.sendAnnouncement(
      View.of(context),
      body,
      Directionality.of(context),
    );
    return CoreValueEditorError(
      title: widget.labels.toastTitle(refusal),
      message: body,
      showInline: false,
    );
  }

  void _removeAlert() {
    _stopWatchingFields();
    if (_refusal != null) setState(() => _refusal = null);
  }

  void _watchFields() {
    // CoreValueEditorSheet does not say when a field changes, so the fields
    // are found in it.
    void visit(Element element) {
      if (element.widget case EditableText(:final controller)) {
        _refusedTexts[controller] = controller.text;
        controller.addListener(_removeAlertOnceAFieldChanges);
      }
      if (element.widget is CoreTextField) {
        final fields = element
            .findAncestorStateOfType<ScrollableState>()
            ?.context
            .findRenderObject();
        if (fields is RenderBox) _fieldsBox = fields;
      }
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
  }

  void _stopWatchingFields() {
    for (final controller in _refusedTexts.keys) {
      controller.removeListener(_removeAlertOnceAFieldChanges);
    }
    _refusedTexts.clear();
  }

  void _removeAlertOnceAFieldChanges() {
    final isAnyChanged = _refusedTexts.entries.any(
      (refused) => refused.key.text != refused.value,
    );
    if (isAnyChanged) _removeAlert();
  }

  @override
  Widget build(BuildContext context) {
    final labels = widget.labels;
    return AlertAboveEditor(
      // showModalBottomSheet takes the status bar out of the sheet's
      // MediaQuery, so its height is read from the view.
      statusBarHeight: MediaQueryData.fromView(
        View.of(context),
      ).viewPadding.top,
      editorFields: _fieldsBox,
      alert: switch (_refusal) {
        final refusal? => SingleChildScrollView(
          key: CalculatorStoreEditor.alertKey,
          primary: false,
          padding: const EdgeInsets.fromLTRB(
            CoreSpacing.space4,
            0,
            CoreSpacing.space4,
            CoreSpacing.space1,
          ),
          child: Toast.error(
            title: labels.toastTitle(refusal),
            description: labels.toastBody(refusal),
            closeLabel: context.l10n.closeButton,
            onClose: _removeAlert,
          ),
        ),
        null => null,
      },
      editor: widget.editorBuilder(widget.onSubmit == null ? null : _submit),
    );
  }
}
