import 'package:construculator/features/preview/domain/entities/company_name_change_entity.dart';
import 'package:construculator/features/preview/domain/entities/named_estimate_entity.dart';
import 'package:construculator/features/preview/domain/repositories/company_name_repository.dart';
import 'package:construculator/features/preview/domain/usecases/get_other_draft_estimates_usecase.dart';
import 'package:construculator/libraries/company/domain/repositories/company_letterhead_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// Puts back what one save of the company name replaced.
class UndoCompanyNameUseCase {
  final CompanyNameRepository _names;
  final CompanyLetterheadRepository _companyLetterhead;
  final GetOtherDraftEstimatesUseCase _getOtherDrafts;

  /// Creates the use case.
  UndoCompanyNameUseCase({
    required this._names,
    required this._companyLetterhead,
    required this._getOtherDrafts,
  });

  /// Undoes [change] and returns how many other estimates really changed.
  ///
  /// The estimate the save came from always gets its old name back. Another
  /// estimate is skipped when it was sent or has a different name now. The
  /// account's name is left alone when it has changed since.
  Future<Either<Failure, int>> call(CompanyNameChange change) async {
    final account = await _companyLetterhead.getName();
    final accountFailure = account.getLeftOrNull();
    if (accountFailure != null) return Left(accountFailure);

    final drafts = await _getOtherDrafts(change.estimateId);
    final draftsFailure = drafts.getLeftOrNull();
    if (draftsFailure != null) return Left(draftsFailure);

    final restored = <String, String?>{};
    for (final draft in drafts.getRightOrNull() ?? const <NamedEstimate>[]) {
      if (!change.otherPreviousNames.containsKey(draft.id)) continue;
      if (draft.companyName != change.name) continue;
      final previous = change.otherPreviousNames[draft.id];
      if (previous != change.name) restored[draft.id] = previous;
    }

    final saved = await _names.saveNames(
      estimateNames: {change.estimateId: change.previousName, ...restored},
      writeAccountName: account.getRightOrNull() == change.name,
      accountName: change.previousAccountName,
    );
    return saved.fold(Left.new, (_) => Right(restored.length));
  }
}
