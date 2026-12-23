// coverage:ignore-file
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// The company name printed at the top of the user's documents.
///
/// It is the name the user chose for their account. The name the server fills in
/// at sign-up is never returned. Reads use the phone's own copy, so they need no
/// signal. A failure is a [CompanyFailure].
abstract class CompanyLetterheadRepository {
  /// The longest name in visible characters.
  static const int maxNameLength = 60;

  /// Reads the chosen name once, or null while none is chosen.
  Future<Either<Failure, String?>> getName();
}
