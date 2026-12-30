import 'package:construculator/features/calculations/presentation/bloc/calculation_sessions_bloc/calculation_sessions_bloc.dart';
import 'package:construculator/features/calculations/presentation/widgets/alert_above_sheet.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The sheet that renames a session: one name field, filled with the name
/// the session has on its row, and Save (decision tree row 612). The bloc
/// answers Save: the sheet closes when the store took the name, stays open
/// with "Type a name." under the field when the name was empty, and stays
/// open with what was typed when the store refused it. The red Alert "Name
/// not saved" then sits above the sheet with no timer: its ✕, the next Save
/// or the next key typed in the field removes it. A screen reader hears it
/// when it shows.
class CalculationSessionRenameSheet extends StatefulWidget {
  /// Key of the name field.
  static const fieldKey = Key('calculation_session_rename_field');

  /// Key of the Save button.
  static const saveKey = Key('calculation_session_rename_save');

  /// Key of the red Alert above the sheet.
  static const alertKey = Key('calculation_session_rename_alert');

  /// The id of the session to rename.
  final String sessionId;

  /// The name the field starts with; empty for a session with none.
  final String currentName;

  /// Told of every Save this sheet sends, so that the caller knows which
  /// refusals the sheet says itself while it is open.
  final ValueChanged<CalculationSessionRenamed>? onSaveSent;

  /// The rename sheet of [sessionId], starting from [currentName].
  const CalculationSessionRenameSheet({
    super.key,
    required this.sessionId,
    required this.currentName,
    this.onSaveSent,
  });

  /// Opens the sheet over [context] under [bloc], and completes when it
  /// closes.
  static Future<void> show(
    BuildContext context, {
    required CalculationSessionsBloc bloc,
    required String sessionId,
    required String currentName,
    required ValueChanged<CalculationSessionRenamed> onSaveSent,
  }) => AlertAboveSheet.show(
    context,
    builder: (_) => BlocProvider.value(
      value: bloc,
      child: CalculationSessionRenameSheet(
        sessionId: sessionId,
        currentName: currentName,
        onSaveSent: onSaveSent,
      ),
    ),
  );

  @override
  State<CalculationSessionRenameSheet> createState() =>
      _CalculationSessionRenameSheetState();
}

class _CalculationSessionRenameSheetState
    extends State<CalculationSessionRenameSheet> {
  late final TextEditingController _controller;
  bool _isEmptyNameRefused = false;
  bool _isNotSavedAlertShown = false;
  CalculationSessionRenamed? _lastSave;
  final Set<CalculationSessionRenamed> _unansweredSaves = Set.identity();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final save = CalculationSessionRenamed(widget.sessionId, _controller.text);
    _lastSave = save;
    _unansweredSaves.add(save);
    _removeAlert();
    widget.onSaveSent?.call(save);
    context.read<CalculationSessionsBloc>().add(save);
  }

  void _removeAlert() {
    if (_isNotSavedAlertShown) setState(() => _isNotSavedAlertShown = false);
  }

  void _showNotSavedAlert() {
    // A sheet on its way out leaves the refusal to the page.
    if (!(ModalRoute.isCurrentOf(context) ?? false)) return;
    setState(() => _isNotSavedAlertShown = true);
    SemanticsService.sendAnnouncement(
      View.of(context),
      context.l10n.calculationsRenameFailedBody,
      Directionality.of(context),
    );
  }

  void _onStateChanged(BuildContext context, CalculationSessionsState state) {
    if (state is! CalculationSessionsRenameEnded) return;
    final isOwnSave = _unansweredSaves.remove(state.request);
    if (isOwnSave && state.outcome == CalculationSessionRenameOutcome.failed) {
      // A later Save still on its way answers for this one too.
      if (_unansweredSaves.isEmpty) _showNotSavedAlert();
      return;
    }
    // The answer may be to an earlier Save, of this sheet or of one closed
    // while the store wrote; that Save can equal the last one.
    if (!identical(state.request, _lastSave)) return;
    switch (state.outcome) {
      case CalculationSessionRenameOutcome.done:
        // A swipe down while the store wrote may be closing the sheet
        // already; another pop would close the page under it.
        if (ModalRoute.isCurrentOf(context) ?? false) {
          Navigator.of(context).pop();
        }
      case CalculationSessionRenameOutcome.emptyName:
        setState(() => _isEmptyNameRefused = true);
      case CalculationSessionRenameOutcome.failed:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocListener<CalculationSessionsBloc, CalculationSessionsState>(
      listener: _onStateChanged,
      child: AlertAboveSheet(
        alert: _isNotSavedAlertShown
            ? KeyedSubtree(
                key: CalculationSessionRenameSheet.alertKey,
                child: Toast.error(
                  title: l10n.calculationsRenameFailedTitle,
                  description: l10n.calculationsRenameFailedBody,
                  closeLabel: l10n.closeLabel,
                  onClose: _removeAlert,
                ),
              )
            : null,
        child: Padding(
          padding: const EdgeInsets.only(bottom: CoreSpacing.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CoreSheetHeader(title: l10n.calculationsRenameTitle),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: CoreSpacing.space5,
                ),
                child: Column(
                  children: [
                    const SizedBox(height: CoreSpacing.space2),
                    CoreTextField(
                      key: CalculationSessionRenameSheet.fieldKey,
                      controller: _controller,
                      label: l10n.calculationsRenameLabel,
                      errorTextList: _isEmptyNameRefused
                          ? [l10n.calculationsRenameEmptyName]
                          : null,
                      onChanged: (_) {
                        _removeAlert();
                        if (_isEmptyNameRefused) {
                          setState(() => _isEmptyNameRefused = false);
                        }
                      },
                    ),
                    const SizedBox(height: CoreSpacing.space6),
                    CoreButton(
                      key: CalculationSessionRenameSheet.saveKey,
                      label: l10n.calculationsRenameSave,
                      onPressed: _save,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
