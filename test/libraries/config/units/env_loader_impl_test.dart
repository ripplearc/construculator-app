// ignore_for_file: no_direct_instantiation

import 'package:construculator/libraries/config/env_loader_impl.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EnvLoaderImpl', () {
    late EnvLoaderImpl envLoader;

    setUp(() {
      envLoader = EnvLoaderImpl();
    });

    tearDown(() {
      dotenv.clean();
    });

    group('get', () {
      test('reads an empty double-quoted value as empty', () {
        dotenv.loadFromString(envString: 'SENTRY_DSN=""');

        expect(envLoader.get('SENTRY_DSN'), '');
      });

      test('reads an empty single-quoted value as empty', () {
        dotenv.loadFromString(envString: "SENTRY_DSN=''");

        expect(envLoader.get('SENTRY_DSN'), '');
      });

      test('reads a quoted value without its quotes', () {
        dotenv.loadFromString(envString: 'APP_NAME="Construculator"');

        expect(envLoader.get('APP_NAME'), 'Construculator');
      });

      test('returns null for a key the file does not have', () {
        dotenv.loadFromString(envString: 'APP_NAME="Construculator"');

        expect(envLoader.get('SENTRY_DSN'), isNull);
      });
    });
  });
}
