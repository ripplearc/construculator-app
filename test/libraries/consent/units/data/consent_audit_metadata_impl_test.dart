import 'package:construculator/libraries/consent/consent_library_module.dart';
import 'package:construculator/libraries/consent/interfaces/consent_audit_metadata.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';

class _ConsentTestModule extends Module {
  @override
  List<Module> get imports => [
    ConsentLibraryModule(FakeAppBootstrapFactory.create(appVersion: '2.3.1')),
  ];
}

void main() {
  group('ConsentAuditMetadataImpl', () {
    late ConsentAuditMetadata metadata;

    setUp(() {
      Modular.init(_ConsentTestModule());
      metadata = Modular.get<ConsentAuditMetadata>();
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      Modular.destroy();
    });

    test('reports the app version it was built with', () {
      expect(metadata.appVersion, '2.3.1');
    });

    // The names AnalyticsRepositoryImpl sends as `platform`, so a consent row
    // and an analytics event name the same device the same way. Its test
    // pins the same six names.
    const analyticsPlatformNames = {
      TargetPlatform.iOS: 'ios',
      TargetPlatform.android: 'android',
      TargetPlatform.macOS: 'macos',
      TargetPlatform.windows: 'windows',
      TargetPlatform.linux: 'linux',
      TargetPlatform.fuchsia: 'fuchsia',
    };

    test('reports every platform by the name analytics uses', () {
      for (final platform in TargetPlatform.values) {
        debugDefaultTargetPlatformOverride = platform;
        expect(
          metadata.platform,
          analyticsPlatformNames[platform],
          reason: '$platform',
        );
      }
    });
  });
}
