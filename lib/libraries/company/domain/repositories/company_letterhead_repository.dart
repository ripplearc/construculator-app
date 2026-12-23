// coverage:ignore-file
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// The company name printed at the top of the user's documents.
///
/// It is the name the user chose. The name the server fills in at sign-up is
/// never returned. Reads and writes use the phone's own copy, so they need no
/// signal. A failure is a [CompanyFailure].
abstract class CompanyLetterheadRepository {
  /// The longest name in visible characters.
  static const int maxNameLength = 60;

  /// Emits the chosen name, or null while none is chosen, and again each time
  /// it changes.
  Stream<Either<Failure, String?>> watchName();

  /// Reads the chosen name once, or null while none is chosen.
  Future<Either<Failure, String?>> getName();

  /// Saves [name], without the spaces at its ends, as the chosen name.
  ///
  /// Fails when [name] is blank or the phone does not have the company yet.
  Future<Either<Failure, void>> saveName(String name);
}
