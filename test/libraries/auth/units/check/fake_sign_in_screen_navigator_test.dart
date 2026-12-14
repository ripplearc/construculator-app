import 'dart:async';

import 'package:construculator/libraries/auth/check/testing/fake_sign_in_screen_navigator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FakeSignInScreenNavigator', () {
    test('counts each call and runs onShow each time', () async {
      // ignore: no_direct_instantiation, reason: the fake under test
      final fake = FakeSignInScreenNavigator();
      var seen = 0;
      fake.onShow = () => seen++;

      await fake.show();
      await fake.show();

      expect(fake.showCount, 2);
      expect(seen, 2);
    });

    test('does not complete before the gate does', () async {
      // ignore: no_direct_instantiation, reason: the fake under test
      final fake = FakeSignInScreenNavigator()..gate = Completer<void>();
      final shown = fake.show();
      expect(fake.showCount, 1);

      fake.gate!.complete();

      await shown;
    });

    test('throws the error it was given and still counts the call', () async {
      // ignore: no_direct_instantiation, reason: the fake under test
      final fake = FakeSignInScreenNavigator()
        ..error = StateError('router gone');

      await expectLater(fake.show(), throwsStateError);

      expect(fake.showCount, 1);
    });
  });
}
