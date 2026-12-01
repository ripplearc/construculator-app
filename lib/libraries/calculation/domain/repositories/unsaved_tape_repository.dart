// coverage:ignore-file
import 'package:construculator/libraries/calculator_engine/tape.dart';

/// The tape history refused to take after the calculator was left, kept for
/// the red Alert "Not saved to history" that shows the next time the
/// calculator opens (CA-1555; decision tree row 600: "in the same app
/// session … If the app is ended first, it is not shown. Nothing is stored
/// on the device").
///
/// It lives in the signed-in user's session: the calculator's own module
/// goes with its page, and one user's tape is never named to the next.
abstract class UnsavedTapeRepository {
  /// Keeps [tape] for the next open, in place of one kept before it.
  void keep(Tape tape);

  /// The tape kept, forgotten as it is handed out so its Alert shows once,
  /// or `null` when history refused none.
  Tape? take();

  /// Fires each time a tape is kept, for a calculator that opened before
  /// the save of the one before it was refused; [take] hands the tape out.
  Stream<void> get arrivals;

  /// Ends [arrivals].
  void dispose();
}
