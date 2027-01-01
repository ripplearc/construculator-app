import 'package:construculator/libraries/analytics/domain/types/analytics_error_type.dart';
import 'package:construculator/libraries/analytics/domain/types/feature_flag_error_type.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';
import 'package:construculator/libraries/company/domain/current_company_resolver.dart';
import 'package:construculator/libraries/company/domain/types/company_error_type.dart';
import 'package:construculator/libraries/consent/domain/types/consent_error_type.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';
import 'package:construculator/libraries/global_search/domain/search_error_type.dart';
import 'package:construculator/libraries/project/domain/project_contact_error_type.dart';
import 'package:construculator/libraries/project/domain/project_error_type.dart';
import 'package:equatable/equatable.dart';

/// Failure represents specific, anticipated error conditions or alternative outcomes of an operation (e.g., a use case or repository method).
/// Unlike exceptions (which signify unexpected, disruptive events and are `thrown`),
/// `Failure` objects are `returned`, typically as the `Left` side of an `Either<Failure, SuccessType>`.
/// This pattern makes error handling explicit and part of the function's contract.
///
/// Key Difference between `Failure` (with `Either`) and `AppException`:
///    - `Failure`: Represents *expected/anticipated* alternative outcomes. Handled by checking the
///      result of a function (e.g., `result.isLeft()` or `result.fold(...)`).
///    - `AppException`: Represents *unexpected/exceptional* events that disrupt normal flow.
///      Handled using `try-catch` blocks.
abstract class Failure extends Equatable {
  /// Creates a new [Failure]
  const Failure();

  /// The properties of the failure
  @override
  List<Object?> get props => [];
}

/// Failure thrown when a server error occurs.
///
/// Return this failure when a method call throws a [ServerException]
class ServerFailure extends Failure {}

/// Failure thrown when a network error occurs.
///
/// Return this failure if an active network is required but none is available.
class NetworkFailure extends Failure {}

/// Failure thrown when a client error occurs.
///
/// Return this failure if a method call throws a [ClientException]
/// The UI can extract the message from this failure and display it to the user.
class ClientFailure extends Failure {}

/// Failure thrown when a rate limit error occurs.
class RateLimitFailure extends Failure {}

/// Failure thrown when a user is not found.
class UserNotFoundFailure extends Failure {}

/// Failure thrown when an unexpected error occurs.
class UnexpectedFailure extends Failure {}

/// Failure thrown when an authentication error occurs.
class AuthFailure extends Failure {
  /// The type of authentication error that occurred.
  final AuthErrorType errorType;
  const AuthFailure({required this.errorType});
}

/// Failure thrown when an estimation error occurs.
class EstimationFailure extends Failure {
  /// The type of estimation error that occurred.
  final EstimationErrorType errorType;
  const EstimationFailure({required this.errorType});

  @override
  List<Object?> get props => [errorType];
}

/// Failure thrown when a global search error occurs.
class SearchFailure extends Failure {
  /// The type of search error that occurred.
  final SearchErrorType errorType;

  /// Creates a [SearchFailure] with the given [errorType].
  const SearchFailure({required this.errorType});

  @override
  List<Object?> get props => [errorType];
}

/// Failure thrown when a project operation fails.
class ProjectFailure extends Failure {
  /// The type of project error that occurred.
  final ProjectErrorType errorType;

  /// Creates a [ProjectFailure] with the given [errorType].
  const ProjectFailure({required this.errorType});

  @override
  List<Object?> get props => [errorType];
}

/// Failure returned when a project contact cannot be read or added.
class ProjectContactFailure extends Failure {
  /// The type of contact error that occurred.
  final ProjectContactErrorType errorType;

  /// The name of the contact that already has the email, set only for
  /// [ProjectContactErrorType.emailTaken].
  final String? takenByName;

  /// Creates a [ProjectContactFailure] with the given [errorType].
  const ProjectContactFailure({required this.errorType, this.takenByName});

  @override
  List<Object?> get props => [errorType, takenByName];
}

/// Failure thrown when an analytics operation fails.
class AnalyticsFailure extends Failure {
  /// The type of analytics error that occurred.
  final AnalyticsErrorType errorType;

  /// Creates an [AnalyticsFailure] with the given [errorType].
  const AnalyticsFailure({required this.errorType});

  @override
  List<Object?> get props => [errorType];
}

/// Failure thrown when a feature flag operation fails.
class FeatureFlagFailure extends Failure {
  /// The type of feature flag error that occurred.
  final FeatureFlagErrorType errorType;

  /// Creates a [FeatureFlagFailure] with the given [errorType].
  const FeatureFlagFailure({required this.errorType});

  @override
  List<Object?> get props => [errorType];
}

/// Failure thrown when [CurrentCompanyResolver] cannot reach the backend to
/// resolve the caller's company id.
///
/// A successful RPC call that simply returns no id (no `company_users` row
/// yet) is NOT this failure — [CurrentCompanyResolver.resolve] returns
/// `Right(null)` for that case, since callers must treat it identically to
/// "zero saved rates," never as an error.
class CompanyFailure extends Failure {
  /// The type of error that occurred.
  final CompanyErrorType errorType;

  /// Creates a [CompanyFailure] with the given [errorType].
  const CompanyFailure({required this.errorType});

  @override
  List<Object?> get props => [errorType];
}

/// Failure thrown when a consent operation fails.
///
/// Returned only from the consent write path and from genuinely unexpected
/// conditions. A failed consent *read* or *version check* deliberately returns
/// a `ConsentStatus` on the right rather than this failure on the left — see
/// `ConsentRepository` for why that asymmetry is load-bearing.
class ConsentFailure extends Failure {
  /// The type of consent error that occurred.
  final ConsentErrorType errorType;

  /// Creates a [ConsentFailure] with the given [errorType].
  const ConsentFailure({required this.errorType});

  @override
  List<Object?> get props => [errorType];
}

/// Failure returned when a calculator trade store cannot be read or written.
class CalculatorFailure extends Failure {
  /// The type of calculator error that occurred.
  final CalculatorErrorType errorType;

  /// Creates a [CalculatorFailure] with the given [errorType].
  const CalculatorFailure({required this.errorType});

  @override
  List<Object?> get props => [errorType];
}
