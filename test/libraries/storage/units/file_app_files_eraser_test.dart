import 'dart:io';

import 'package:construculator/libraries/storage/file_app_files_eraser.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory directory;
  late FileAppFilesEraser eraser;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('app_files_eraser');
    // ignore: no_direct_instantiation, reason: the class under test runs on a temporary folder
    eraser = FileAppFilesEraser(directory: () async => directory);
  });

  tearDown(() => directory.deleteSync(recursive: true));

  File file(String name) =>
      File(p.join(directory.path, name))..writeAsStringSync('content');

  group('FileAppFilesEraser', () {
    test('deletes the database and its helper files', () async {
      final files = [
        file('construculator.db'),
        file('construculator.db-wal'),
        file('construculator.db-shm'),
      ];

      await eraser.eraseAppFiles();

      expect(files.map((f) => f.existsSync()), everyElement(isFalse));
    });

    test('deletes a database kept for one user', () async {
      final perUser = file('construculator_user-a.db');

      await eraser.eraseAppFiles();

      expect(perUser.existsSync(), isFalse);
    });

    test('keeps the owner record and the files of SDKs', () async {
      final kept = [file('owner_record.json'), file('sentry.cache')];

      await eraser.eraseAppFiles();

      expect(kept.map((f) => f.existsSync()), everyElement(isTrue));
    });

    test('keeps a file that only contains the app file prefix', () async {
      final kept = file('old_construculator.db');

      await eraser.eraseAppFiles();

      expect(kept.existsSync(), isTrue);
    });

    test('keeps files inside subfolders', () async {
      final subfolder = Directory(p.join(directory.path, 'sdk_data'))
        ..createSync();
      final nested = File(p.join(subfolder.path, 'construculator.db'))
        ..writeAsStringSync('content');

      await eraser.eraseAppFiles();

      expect(nested.existsSync(), isTrue);
    });

    test('does nothing when the folder does not exist', () async {
      directory.deleteSync(recursive: true);

      await expectLater(eraser.eraseAppFiles(), completes);

      directory.createSync();
    });

    test('keeps a folder whose name starts like the app files', () async {
      final folder = Directory(p.join(directory.path, 'construculator_cache'))
        ..createSync();
      file('construculator.db');

      await eraser.eraseAppFiles();

      expect(folder.existsSync(), isTrue);
    });

    test('does nothing in an empty folder', () async {
      await eraser.eraseAppFiles();

      expect(directory.listSync(), isEmpty);
    });
  });
}
