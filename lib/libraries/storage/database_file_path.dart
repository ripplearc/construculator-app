import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The start of the name of every file the app itself keeps in its own
/// storage, which is also the start of the database file name.
const ownFileNamePrefix = 'construculator';

const _databaseFileName = '$ownFileNamePrefix.db';

/// The path of the on-device database file, in the app's own storage.
///
/// [directory] returns the folder that holds the file; production uses the
/// application support folder.
Future<String> resolveDatabaseFilePath({
  Future<Directory> Function() directory = getApplicationSupportDirectory,
}) async => p.join((await directory()).path, _databaseFileName);
