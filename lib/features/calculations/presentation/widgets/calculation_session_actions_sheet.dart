import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// What a long press on a Calculations tab row offers.
enum CalculationSessionRowAction {
  /// Give the session another name.
  rename,

  /// Delete the session, after a question.
  delete,
}

/// The actions of one Calculations tab row, opened by a long press: Rename
/// and Delete (decision tree row 612; Full Design Doc, "Detailed Design",
/// Apps: rename and delete a session).
class CalculationSessionActionsSheet extends StatelessWidget {
  /// Key of the Rename row.
  static const renameKey = Key('calculation_session_rename_action');

  /// Key of the Delete row.
  static const deleteKey = Key('calculation_session_delete_action');

  /// What the row reads, as the sheet's title.
  final String name;

  /// The actions of the session whose row reads [name].
  const CalculationSessionActionsSheet({super.key, required this.name});

  /// Opens the sheet over [context] and answers the action tapped, or
  /// `null` when the sheet was closed without one.
  static Future<CalculationSessionRowAction?> show(
    BuildContext context, {
    required String name,
  }) => CoreQuickSheet.show<CalculationSessionRowAction>(
    context: context,
    useSafeArea: true,
    child: CalculationSessionActionsSheet(name: name),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: CoreSpacing.space4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CoreSheetHeader(title: name, style: CoreSheetHeaderStyle.metaLine),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: CoreSpacing.space2),
            child: Column(
              children: [
                CoreListRow.action(
                  key: renameKey,
                  icon: CoreIcons.editDocument,
                  title: l10n.calculationsRenameAction,
                  onTap: () => Navigator.of(
                    context,
                  ).pop(CalculationSessionRowAction.rename),
                ),
                CoreListRow.action(
                  key: deleteKey,
                  icon: CoreIcons.delete,
                  title: l10n.calculationsDeleteAction,
                  onTap: () => Navigator.of(
                    context,
                  ).pop(CalculationSessionRowAction.delete),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
