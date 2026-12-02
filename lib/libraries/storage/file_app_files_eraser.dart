import 'dart:io';

import 'package:construculator/libraries/storage/database_file_path.dart';
import 'package:construculator/libraries/storage/interfaces/app_files_eraser.dart';
import 'package:path/path.dart' as p;

/// [AppFilesEraser] for the application support folder.
///
/// The app's own files are the ones whose name starts with
/// [ownFileNamePrefix]: the database and its helper files. The owner record and
/// the files of SDKs have other names, so they stay.
class FileAppFilesEraser implements AppFilesEraser {
  final Future<Directory> Function() _directory;

  /// [directory] returns the folder in the app's own storage to erase from.
  FileAppFilesEraser({required this._directory});

  @override
  Future<void> eraseAppFiles() async {
    final directory = await _directory();
    if (!await directory.exists()) return;
    final ownFiles = await directory
        .list()
        .where(
          (entry) =>
              entry is File &&
              p.basename(entry.path).startsWith(ownFileNamePrefix),
        )
        .toList();
    for (final file in ownFiles) {
      await file.delete();
    }
  }
}
