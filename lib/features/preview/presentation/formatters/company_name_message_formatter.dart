import 'package:construculator/features/preview/domain/entities/company_name_change_entity.dart';
import 'package:construculator/features/preview/presentation/bloc/company_name_message_bloc/company_name_message_bloc.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';

/// Words the message that follows a save of the company name.
class CompanyNameMessageFormatter {
  const CompanyNameMessageFormatter._();

  /// The words of [state], which is about [change].
  static String text(
    AppLocalizations l10n,
    CompanyNameMessageState state,
    CompanyNameChange change,
  ) {
    final wasNamed = change.previousName != null;
    if (state.hasFailed) {
      if (state.isUndone) return l10n.previewNameRedoFailed;
      return wasNamed
          ? l10n.previewNameRestoreFailed
          : l10n.previewNameRemoveFailed;
    }
    final count = state.otherCount;
    final sent = state.estimateWasSent ? 'yes' : 'no';
    if (state.isUndone) {
      return wasNamed
          ? l10n.previewNameRestored(count, sent)
          : l10n.previewNameRemoved(count, sent);
    }
    return wasNamed
        ? l10n.previewNameChanged(count, sent)
        : l10n.previewNameAdded(count, sent);
  }
}
