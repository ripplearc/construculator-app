import 'package:construculator/features/calculations/presentation/bloc/calculation_sessions_bloc/calculation_sessions_bloc.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The sheet that renames a session: one name field, filled with the name
/// the session has on its row, and Save (decision tree row 612). The bloc
/// answers Save: the sheet closes when the store took the name, stays open
/// with "Type a name." under the field when the name was empty, and stays
/// open with what was typed when the store refused it, which the page says
/// in a red Alert.
class CalculationSessionRenameSheet extends StatefulWidget {
  /// Key of the name field.
  static const fieldKey = Key('calculation_session_rename_field');

  /// Key of the Save button.
  static const saveKey = Key('calculation_session_rename_save');

  /// The id of the session to rename.
  final String sessionId;

  /// The name the field starts with; empty for a session with none.
  final String currentName;

  /// The rename sheet of [sessionId], starting from [currentName].
  const CalculationSessionRenameSheet({
    super.key,
    required this.sessionId,
    required this.currentName,
  });

  /// Opens the sheet over [context] under [bloc].
  static Future<void> show(
    BuildContext context, {
    required CalculationSessionsBloc bloc,
    required String sessionId,
    required String currentName,
  }) => CoreQuickSheet.show<void>(
    context: context,
    useSafeArea: true,
    child: BlocProvider.value(
      value: bloc,
      child: CalculationSessionRenameSheet(
        sessionId: sessionId,
        currentName: currentName,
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
  CalculationSessionRenamed? _lastSave;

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
    context.read<CalculationSessionsBloc>().add(save);
  }

  void _onStateChanged(BuildContext context, CalculationSessionsState state) {
    if (state is! CalculationSessionsRenameEnded) return;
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
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom + CoreSpacing.space4,
        ),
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
    );
  }
}
