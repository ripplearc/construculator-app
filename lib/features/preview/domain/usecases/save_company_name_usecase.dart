import 'package:construculator/features/preview/domain/entities/company_name_change_entity.dart';
import 'package:construculator/features/preview/domain/entities/named_estimate_entity.dart';
import 'package:construculator/features/preview/domain/repositories/company_name_repository.dart';
import 'package:construculator/features/preview/domain/usecases/get_other_draft_estimates_usecase.dart';
import 'package:construculator/libraries/company/domain/repositories/company_letterhead_repository.dart';
import 'package:construculator/libraries/company/domain/types/company_error_type.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// Saves the company name on the account, on one estimate and on every other
/// draft estimate of the user.
class SaveCompanyNameUseCase {
  /// The longest name the server accepts, in characters.
  static const int maxStoredNameLength = 500;

  final CompanyNameRepository _names;
  final CompanyLetterheadRepository _companyLetterhead;
  final GetOtherDraftEstimatesUseCase _getOtherDrafts;

  /// Creates the use case.
  SaveCompanyNameUseCase({
    required this._names,
    required this._companyLetterhead,
    required this._getOtherDrafts,
  });

  /// Saves [name] from the estimate [estimateId].
  ///
  /// A blank name, or one longer than [maxStoredNameLength], fails before
  /// anything is written, because the server would refuse it.
  ///
  /// The estimate gets the name even when it was sent before. Returns what was
  /// replaced, so the save can be undone.
  Future<Either<Failure, CompanyNameChange>> call({
    required String estimateId,
    required String name,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.runes.length > maxStoredNameLength) {
      return const Left(
        CompanyFailure(errorType: CompanyErrorType.unexpectedDatabaseError),
      );
    }
    final account = await _companyLetterhead.getName();
    final accountFailure = account.getLeftOrNull();
    if (accountFailure != null) return Left(accountFailure);

    final read = await _names.getEstimates(estimateId);
    final readFailure = read.getLeftOrNull();
    if (readFailure != null) return Left(readFailure);

    final drafts = await _getOtherDrafts(estimateId);
    final draftsFailure = drafts.getLeftOrNull();
    if (draftsFailure != null) return Left(draftsFailure);
    final others = drafts.getRightOrNull() ?? const <NamedEstimate>[];

    final current = (read.getRightOrNull() ?? const <NamedEstimate>[])
        .where((estimate) => estimate.id == estimateId)
        .firstOrNull;
    final change = CompanyNameChange(
      estimateId: estimateId,
      name: trimmed,
      previousAccountName: account.getRightOrNull(),
      previousName: current?.companyName,
      otherPreviousNames: {
        for (final other in others) other.id: other.companyName,
      },
    );
    final saved = await _names.saveNames(
      estimateNames: {
        estimateId: trimmed,
        for (final other in others) other.id: trimmed,
      },
      writeAccountName: true,
      accountName: trimmed,
    );
    return saved.fold(Left.new, (_) => Right(change));
  }
}
