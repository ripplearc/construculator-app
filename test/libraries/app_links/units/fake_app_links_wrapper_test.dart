import 'package:construculator/libraries/app_links/testing/fake_app_links_wrapper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FakeAppLinksWrapper', () {
    late FakeAppLinksWrapper wrapper;

    setUp(() {
      // ignore: no_direct_instantiation, reason: the fake under test is built by hand
      wrapper = FakeAppLinksWrapper();
      addTearDown(wrapper.dispose);
    });

    test('delivers a link opened while listening', () async {
      final received = <Uri>[];
      wrapper.links.listen(received.add);

      wrapper.open(Uri.parse('app://link/1'));

      expect(received, [Uri.parse('app://link/1')]);
    });

    test(
      'holds a link opened before anyone listens for the first listener',
      () async {
        wrapper.open(Uri.parse('app://link/cold-start'));

        expect(await wrapper.links.first, Uri.parse('app://link/cold-start'));
      },
    );

    test('reports a failure to its listener', () async {
      final failure = expectLater(wrapper.links, emitsError(isA<StateError>()));

      wrapper.fail(StateError('plugin failed'));

      await failure;
    });

    test('allows only one listener', () {
      wrapper.links.listen((_) {});

      expect(() => wrapper.links.listen((_) {}), throwsStateError);
    });

    test('reports whether something listens', () {
      expect(wrapper.hasListener, isFalse);

      wrapper.links.listen((_) {});

      expect(wrapper.hasListener, isTrue);
    });
  });
}
