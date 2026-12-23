import 'dart:io';

import 'package:construculator/libraries/auth/sign_in_links/sign_in_link_parser.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

const _androidNamespace = 'http://schemas.android.com/apk/res/android';

String _androidAttribute(XmlElement element, String name) =>
    element.getAttribute(name, namespace: _androidNamespace) ?? '';

Iterable<String> _namesOf(XmlElement filter, String child) => filter
    .findElements(child)
    .map((element) => _androidAttribute(element, 'name'));

XmlElement _mainActivity(XmlDocument manifest) => manifest
    .findAllElements('activity')
    .singleWhere(
      (activity) => _androidAttribute(activity, 'name') == '.MainActivity',
    );

bool _isViewFilter(XmlElement filter) =>
    _namesOf(filter, 'action').contains('android.intent.action.VIEW');

bool _routesScheme(XmlElement filter, String scheme) => filter
    .findElements('data')
    .any((data) => _androidAttribute(data, 'scheme') == scheme);

const _flavors = ['fishfood', 'dogfood', 'prod'];
const _schemePlaceholder = r'${signInLinkScheme}';
const _iosSchemeVariable = r'$(SIGN_IN_LINK_SCHEME)';

String _androidSchemeOf(String flavorizrGradle, String flavor) => RegExp(
  '^ {8}$flavor \\{\$(?:(?!^ {8}\\}).)*?'
  r'^ +manifestPlaceholders = \[signInLinkScheme: "([^"]*)"\]$',
  multiLine: true,
  dotAll: true,
).firstMatch(flavorizrGradle)![1]!;

List<String> _iosSchemesIn(String xcconfig) =>
    RegExp(r'^SIGN_IN_LINK_SCHEME=(.*)$', multiLine: true)
        .allMatches(File('ios/Flutter/$xcconfig.xcconfig').readAsStringSync())
        .map((match) => match[1]!)
        .toList();

Map<String, XmlElement> _topLevelPlistEntries(XmlDocument plist) {
  final entries = plist.rootElement
      .findElements('dict')
      .single
      .childElements
      .toList();
  final keys = [
    for (var i = 0; i < entries.length - 1; i += 2) entries[i].innerText,
  ];
  expect(keys, equals(keys.toSet().toList()), reason: 'a duplicate plist key');
  return {
    for (var i = 0; i < entries.length - 1; i += 2)
      entries[i].innerText: entries[i + 1],
  };
}

Iterable<String> _urlSchemesOf(XmlElement urlType) {
  final entries = urlType.childElements.toList();
  for (var i = 0; i < entries.length - 1; i += 2) {
    if (entries[i].innerText == 'CFBundleURLSchemes') {
      return entries[i + 1].findElements('string').map((s) => s.innerText);
    }
  }
  return const [];
}

void main() {
  group('the sign-in link registration', () {
    late XmlDocument androidManifest;
    late Map<String, XmlElement> iosInfoPlist;

    setUpAll(() {
      androidManifest = XmlDocument.parse(
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
      );
      iosInfoPlist = _topLevelPlistEntries(
        XmlDocument.parse(File('ios/Runner/Info.plist').readAsStringSync()),
      );
    });

    group('on Android', () {
      late XmlElement mainActivity;
      late List<XmlElement> callbackFilters;

      setUp(() {
        mainActivity = _mainActivity(androidManifest);
        callbackFilters = mainActivity
            .findElements('intent-filter')
            .where((filter) => _routesScheme(filter, _schemePlaceholder))
            .toList();
      });

      test('lets another app start the main activity', () {
        expect(_androidAttribute(mainActivity, 'exported'), 'true');
        expect(_androidAttribute(mainActivity, 'enabled'), isNot('false'));
      });

      test('has no other VIEW filter that could receive a link', () {
        final viewFilters = mainActivity
            .findElements('intent-filter')
            .where(_isViewFilter);

        expect(viewFilters, equals(callbackFilters));
      });

      test('keeps a warm start in the running activity', () {
        expect(_androidAttribute(mainActivity, 'launchMode'), 'singleTop');
      });

      test('declares one VIEW filter for the callback link', () {
        expect(callbackFilters, hasLength(1));
        expect(
          _namesOf(callbackFilters.single, 'action'),
          contains('android.intent.action.VIEW'),
        );
        expect(
          _namesOf(callbackFilters.single, 'category'),
          containsAll([
            'android.intent.category.DEFAULT',
            'android.intent.category.BROWSABLE',
          ]),
        );
      });

      test('routes only the callback scheme and host, with no path', () {
        final dataElements = callbackFilters.single.findElements('data');

        expect(
          dataElements.map((data) => _androidAttribute(data, 'scheme')),
          everyElement(anyOf(_schemePlaceholder, isEmpty)),
        );
        expect(
          dataElements.map((data) => _androidAttribute(data, 'host')),
          allOf(
            contains(SignInLinkParser.callbackHost),
            everyElement(anyOf(SignInLinkParser.callbackHost, isEmpty)),
          ),
        );
        expect(
          dataElements
              .expand((data) => data.attributes)
              .map((attribute) => attribute.name.local),
          isNot(
            anyElement(
              anyOf(
                startsWith('path'),
                'port',
                'mimeType',
                'mimeGroup',
                'ssp',
                'sspPrefix',
              ),
            ),
          ),
        );
      });

      test('does not mark the filter for removal by the manifest merger', () {
        expect(
          callbackFilters.single.attributes.map(
            (attribute) => attribute.name.local,
          ),
          isNot(contains('node')),
        );
      });

      test('leaves link handling to the sign-in link handler', () {
        final deepLinking = mainActivity
            .findElements('meta-data')
            .where(
              (data) =>
                  _androidAttribute(data, 'name') ==
                  'flutter_deeplinking_enabled',
            )
            .single;

        expect(_androidAttribute(deepLinking, 'value'), 'false');
      });
    });

    group('per flavor', () {
      late String flavorizrGradle;

      setUpAll(() {
        flavorizrGradle = File(
          'android/app/flavorizr.gradle',
        ).readAsStringSync();
      });

      test('every Android flavor is checked here', () {
        final declared = RegExp(
          r'^ {8}(\w+) \{$',
          multiLine: true,
        ).allMatches(flavorizrGradle).map((match) => match[1]);

        expect(declared, unorderedEquals(_flavors));
      });

      test('no two flavors share a scheme', () {
        final schemes = _flavors.map(SignInLinkParser.callbackSchemeFor);

        expect(schemes.toSet(), hasLength(_flavors.length));
      });

      for (final flavor in _flavors) {
        test('$flavor registers on Android the scheme the app accepts', () {
          expect(
            _androidSchemeOf(flavorizrGradle, flavor),
            SignInLinkParser.callbackSchemeFor(flavor),
          );
        });

        test('$flavor registers on iOS the scheme the app accepts', () {
          for (final mode in ['Debug', 'Profile', 'Release']) {
            expect(_iosSchemesIn('$flavor$mode'), [
              SignInLinkParser.callbackSchemeFor(flavor),
            ], reason: mode);
          }
        });
      }

      test('a build without a flavor registers on iOS the default scheme', () {
        for (final mode in ['Debug', 'Release']) {
          expect(_iosSchemesIn(mode), [
            SignInLinkParser.callbackSchemeFor(null),
          ], reason: mode);
        }
      });
    });

    group('on iOS', () {
      test('declares the callback scheme as a URL type', () {
        final urlTypes = iosInfoPlist['CFBundleURLTypes']!;

        expect(urlTypes.name.local, 'array');
        expect(
          urlTypes.findElements('dict').expand(_urlSchemesOf),
          equals([_iosSchemeVariable]),
        );
      });

      test('leaves link handling to the sign-in link handler', () {
        expect(iosInfoPlist['FlutterDeepLinkingEnabled']!.name.local, 'false');
      });
    });
  });
}
