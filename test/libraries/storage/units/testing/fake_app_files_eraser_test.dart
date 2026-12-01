import 'package:construculator/libraries/storage/testing/fake_app_files_eraser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FakeAppFilesEraser', () {
    test('counts every erase', () async {
      final fake = FakeAppFilesEraser();

      await fake.eraseAppFiles();
      await fake.eraseAppFiles();

      expect(fake.eraseCallCount, 2);
    });

    test('an erase fails when told to', () async {
      final fake = FakeAppFilesEraser()..shouldThrowOnErase = true;

      await expectLater(fake.eraseAppFiles(), throwsStateError);
      expect(fake.eraseCallCount, 1);
    });

    test('an erase throws the error it was told to throw', () async {
      final fake = FakeAppFilesEraser()
        ..shouldThrowOnErase = true
        ..errorToThrow = ArgumentError('custom');

      await expectLater(fake.eraseAppFiles(), throwsArgumentError);
    });
  });
}
