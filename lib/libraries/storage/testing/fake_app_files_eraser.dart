// coverage:ignore-file
import 'package:construculator/libraries/storage/interfaces/app_files_eraser.dart';

/// [AppFilesEraser] for tests that counts its calls and can be made to fail.
class FakeAppFilesEraser implements AppFilesEraser {
  /// How many times [eraseAppFiles] was called.
  int eraseCallCount = 0;

  /// When true, [eraseAppFiles] throws [errorToThrow].
  bool shouldThrowOnErase = false;

  /// What [eraseAppFiles] throws when [shouldThrowOnErase] is true.
  Object errorToThrow = StateError('erase failed');

  @override
  Future<void> eraseAppFiles() async {
    eraseCallCount++;
    if (shouldThrowOnErase) throw errorToThrow;
  }
}
