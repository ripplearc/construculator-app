import 'package:construculator/libraries/config/app_config_impl.dart';
import 'package:construculator/libraries/config/env_constants.dart';
import 'package:construculator/libraries/config/interfaces/config.dart';
import 'package:construculator/libraries/config/interfaces/env_loader.dart';
import 'package:construculator/libraries/config/testing/config_test_module.dart';
import 'package:construculator/libraries/config/testing/fake_env_loader.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeEnvLoader fakeDotEnvLoader;
  late AppConfigImpl appConfig;

  setUp(() {
    Modular.init(_TestAppModule());
    appConfig =
        Modular.get<Config>(key: 'appConfigWithFakeDep') as AppConfigImpl;
    fakeDotEnvLoader = Modular.get<EnvLoader>() as FakeEnvLoader;
  });

  tearDown(() {
    Modular.destroy();
  });

  group('AppConfig', () {
    group('Default Values Handling', () {
      test('should use default values when env vars are null', () async {
        fakeDotEnvLoader.setEnvVar('SUPABASE_URL', 'https://test.supabase.co');
        fakeDotEnvLoader.setEnvVar('SUPABASE_ANON_KEY', 'test-key');

        await appConfig.initialize(Environment.dev);

        expect(appConfig.baseAppName, equals('Construculator'));
        expect(appConfig.appName, equals('Construculator (Fishfood)'));
      });
    });
    group('App Config Initialization Tests', () {
      test('should initialize successfully for dev environment', () async {
        fakeDotEnvLoader.setEnvVar('APP_NAME', 'TestApp');
        fakeDotEnvLoader.setEnvVar('API_URL', 'https://dev-api.com');
        fakeDotEnvLoader.setEnvVar('SUPABASE_URL', 'https://dev.supabase.co');
        fakeDotEnvLoader.setEnvVar('SUPABASE_ANON_KEY', 'dev-key');

        await appConfig.initialize(Environment.dev);

        expect(appConfig.environment, equals(Environment.dev));
        expect(appConfig.baseAppName, equals('TestApp'));
        expect(appConfig.appName, equals('TestApp (Fishfood)'));
        expect(appConfig.debugFeaturesEnabled, isTrue);
        expect(appConfig.isDev, isTrue);
        expect(appConfig.isQa, isFalse);
        expect(appConfig.isProd, isFalse);
      });

      test('should initialize successfully for qa environment', () async {
        fakeDotEnvLoader.setEnvVar('APP_NAME', 'QAApp');
        fakeDotEnvLoader.setEnvVar('API_URL', 'https://qa-api.com');
        fakeDotEnvLoader.setEnvVar('SUPABASE_URL', 'https://qa.supabase.co');
        fakeDotEnvLoader.setEnvVar('SUPABASE_ANON_KEY', 'qa-key');

        await appConfig.initialize(Environment.qa);

        expect(appConfig.environment, equals(Environment.qa));
        expect(appConfig.baseAppName, equals('QAApp'));
        expect(appConfig.appName, equals('QAApp (Dogfood)'));
        expect(appConfig.debugFeaturesEnabled, isTrue);
        expect(appConfig.isQa, isTrue);
        expect(appConfig.isDev, isFalse);
        expect(appConfig.isProd, isFalse);
      });

      test('should initialize successfully for prod environment', () async {
        fakeDotEnvLoader.setEnvVar('APP_NAME', 'ProdApp');
        fakeDotEnvLoader.setEnvVar('API_URL', 'https://prod-api.com');
        fakeDotEnvLoader.setEnvVar('SUPABASE_URL', 'https://prod.supabase.co');
        fakeDotEnvLoader.setEnvVar('SUPABASE_ANON_KEY', 'prod-key');

        await appConfig.initialize(Environment.prod);

        expect(appConfig.environment, equals(Environment.prod));
        expect(appConfig.baseAppName, equals('ProdApp'));
        expect(appConfig.appName, equals('ProdApp'));
        expect(appConfig.debugFeaturesEnabled, isFalse);
        expect(appConfig.isProd, isTrue);
      });
    });

    group('Environment Name Tests', () {
      test('should return correct environment names', () {
        expect(
          appConfig.getEnvironmentName(Environment.dev),
          equals('Development'),
        );
        expect(appConfig.getEnvironmentName(Environment.qa), equals('QA'));
        expect(
          appConfig.getEnvironmentName(Environment.prod),
          equals('Production'),
        );
      });
      test('should return correct environment aliases', () {
        expect(
          appConfig.getEnvironmentName(Environment.dev, isAlias: true),
          equals('Fishfood'),
        );
        expect(
          appConfig.getEnvironmentName(Environment.qa, isAlias: true),
          equals('Dogfood'),
        );
        expect(
          appConfig.getEnvironmentName(Environment.prod, isAlias: true),
          equals(''),
        );
      });
    });

    group('App Config Functionality Tests', () {
      group('Environment File Loading', () {
        test('should successfully load environment files', () async {
          final createConfigWithEnvLoader =
              Modular.get<Config Function(EnvLoader)>(
                key: 'createConfigWithEnvLoader',
              );

          final environments = [
            Environment.dev,
            Environment.qa,
            Environment.prod,
          ];

          for (final environment in environments) {
            final freshFakeDotEnvLoader = FakeEnvLoader();
            final freshConfig = createConfigWithEnvLoader(
              freshFakeDotEnvLoader,
            );
            freshFakeDotEnvLoader.setEnvVar(
              'SUPABASE_URL',
              'https://test.supabase.co',
            );
            freshFakeDotEnvLoader.setEnvVar('SUPABASE_ANON_KEY', 'test-key');

            await freshConfig.initialize(environment);

            expect(freshConfig.environment, equals(environment));
          }
        });
      });

      group('Environment Getters', () {
        setUp(() {
          fakeDotEnvLoader.setEnvVar(
            'SUPABASE_URL',
            'https://test.supabase.co',
          );
          fakeDotEnvLoader.setEnvVar('SUPABASE_ANON_KEY', 'test-key');
        });

        test('should return correct values for dev environment', () async {
          await appConfig.initialize(Environment.dev);

          expect(appConfig.isDev, isTrue);
          expect(appConfig.isQa, isFalse);
          expect(appConfig.isProd, isFalse);
        });
        test('should return correct values for qa environment', () async {
          await appConfig.initialize(Environment.qa);

          expect(appConfig.isDev, isFalse);
          expect(appConfig.isQa, isTrue);
          expect(appConfig.isProd, isFalse);
        });
        test('should return correct values for prod environment', () async {
          await appConfig.initialize(Environment.prod);

          expect(appConfig.isDev, isFalse);
          expect(appConfig.isQa, isFalse);
          expect(appConfig.isProd, isTrue);
        });
      });

      group('App Name Formatting', () {
        test('should format app name correctly for each environment', () async {
          final createConfigWithEnvLoader =
              Modular.get<Config Function(EnvLoader)>(
                key: 'createConfigWithEnvLoader',
              );

          final testCases = [
            (Environment.dev, 'DevApp', 'DevApp (Fishfood)'),
            (Environment.qa, 'QAApp', 'QAApp (Dogfood)'),
            (Environment.prod, 'ProdApp', 'ProdApp'),
          ];

          for (final testCase in testCases) {
            final freshFakeDotEnvLoader = FakeEnvLoader();
            final freshConfig = createConfigWithEnvLoader(
              freshFakeDotEnvLoader,
            );

            freshFakeDotEnvLoader.setEnvVar('APP_NAME', testCase.$2);
            freshFakeDotEnvLoader.setEnvVar('API_URL', 'https://api.com');
            freshFakeDotEnvLoader.setEnvVar(
              'SUPABASE_URL',
              'https://test.supabase.co',
            );
            freshFakeDotEnvLoader.setEnvVar('SUPABASE_ANON_KEY', 'test-key');

            await freshConfig.initialize(testCase.$1);

            expect(freshConfig.baseAppName, equals(testCase.$2));
            expect(freshConfig.appName, equals(testCase.$3));
          }
        });
      });

      group('Debug Features Configuration', () {
        test(
          'should set debug features correctly for each environment',
          () async {
            final createConfigWithEnvLoader =
                Modular.get<Config Function(EnvLoader)>(
                  key: 'createConfigWithEnvLoader',
                );

            final testCases = [
              (Environment.dev, true),
              (Environment.qa, true),
              (Environment.prod, false),
            ];

            for (final testCase in testCases) {
              final freshFakeDotEnvLoader = FakeEnvLoader();
              final freshConfig = createConfigWithEnvLoader(
                freshFakeDotEnvLoader,
              );

              freshFakeDotEnvLoader.setEnvVar('APP_NAME', 'TestApp');
              freshFakeDotEnvLoader.setEnvVar('API_URL', 'https://api.com');
              freshFakeDotEnvLoader.setEnvVar(
                'SUPABASE_URL',
                'https://test.supabase.co',
              );
              freshFakeDotEnvLoader.setEnvVar('SUPABASE_ANON_KEY', 'test-key');

              await freshConfig.initialize(testCase.$1);

              expect(freshConfig.debugFeaturesEnabled, equals(testCase.$2));
            }
          },
        );
      });

      group('Environment Variable Input Handling', () {
        setUp(() {
          // Required for successful initialization in sub-tests
          fakeDotEnvLoader.setEnvVar(
            'SUPABASE_URL',
            'https://test.supabase.co',
          );
          fakeDotEnvLoader.setEnvVar('SUPABASE_ANON_KEY', 'test-key');
        });

        test('should handle empty environment variables', () async {
          fakeDotEnvLoader.setEnvVar('APP_NAME', '');
          fakeDotEnvLoader.setEnvVar('API_URL', '');

          await appConfig.initialize(Environment.dev);

          expect(appConfig.baseAppName, equals(''));
        });

        test('should handle very long environment variable values', () async {
          final longAppName = 'A' * 1000;
          final longApiUrl = 'https://${'a' * 1000}.com';
          fakeDotEnvLoader.setEnvVar('APP_NAME', longAppName);
          fakeDotEnvLoader.setEnvVar('API_URL', longApiUrl);

          await appConfig.initialize(Environment.dev);

          expect(appConfig.baseAppName, equals(longAppName));
        });

        test(
          'should handle special characters in environment variables',
          () async {
            fakeDotEnvLoader.setEnvVar('APP_NAME', 'Test-App_123!@#');
            fakeDotEnvLoader.setEnvVar(
              'API_URL',
              'https://api-test_123.com/path?param=value&other=123',
            );

            await appConfig.initialize(Environment.dev);

            expect(appConfig.baseAppName, equals('Test-App_123!@#'));
          },
        );
      });
    });

    group('Kept Data Days', () {
      Future<int> keptDataDaysFor(String? value) async {
        if (value != null) {
          fakeDotEnvLoader.setEnvVar(keptDataDaysKey, value);
        }
        await appConfig.initialize(Environment.dev);
        return appConfig.keptDataDays;
      }

      test('uses 30 days when the key is not set', () async {
        expect(await keptDataDaysFor(null), 30);
      });

      test('uses the value of the key', () async {
        expect(await keptDataDaysFor('45'), 45);
      });

      test('accepts spaces around the value', () async {
        expect(await keptDataDaysFor(' 7 '), 7);
      });

      test('accepts the smallest and the largest value', () async {
        expect(await keptDataDaysFor('1'), 1);
        expect(await keptDataDaysFor('3650'), 3650);
      });

      test('uses 30 days when the value is empty', () async {
        expect(await keptDataDaysFor(''), 30);
      });

      test('uses 30 days for a hexadecimal value', () async {
        expect(await keptDataDaysFor('0x10'), 30);
      });

      test('uses 30 days for a value that is not a whole number', () async {
        expect(await keptDataDaysFor('abc'), 30);
        expect(await keptDataDaysFor('2.5'), 30);
      });

      test('uses 30 days for a value below the range', () async {
        expect(await keptDataDaysFor('0'), 30);
        expect(await keptDataDaysFor('-5'), 30);
      });

      test('uses 30 days for a value above the range', () async {
        expect(await keptDataDaysFor('3651'), 30);
      });
    });
  });
}

class _TestAppModule extends Module {
  @override
  List<Module> get imports => [ConfigTestModule()];
}
