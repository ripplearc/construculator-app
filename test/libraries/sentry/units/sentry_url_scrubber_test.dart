// ignore_for_file: no_direct_instantiation

import 'package:construculator/libraries/sentry/sentry_url_scrubber.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

T present<T>(T? value) {
  if (value == null) fail('expected a value but found null');
  return value;
}

Breadcrumb scrubbedBreadcrumb(Breadcrumb breadcrumb) =>
    present(scrubBreadcrumbUrls(breadcrumb, Hint()));

SentryEvent scrubbedEvent(SentryEvent event) =>
    present(scrubEventUrls(event, Hint()));

void main() {
  group('scrubUrlsInText', () {
    test('drops the query string of a URL inside text', () {
      expect(
        scrubUrlsInText(
          'ClientException: Connection reset, '
          'uri=https://p.supabase.co/rest/v1/search_history'
          '?user_id=eq.u1&search_term=eq.jane.doe%40example.com',
        ),
        'ClientException: Connection reset, '
        'uri=https://p.supabase.co/rest/v1/search_history',
      );
    });

    test('drops the fragment of a URL', () {
      expect(
        scrubUrlsInText('open https://example.com/terms#jane-doe now'),
        'open https://example.com/terms now',
      );
    });

    test('cleans every URL in the text', () {
      expect(
        scrubUrlsInText('http://a.test/x?q=1 then https://b.test/y?q=2'),
        'http://a.test/x then https://b.test/y',
      );
    });

    test('recognises the scheme in any letter case and web socket URLs', () {
      expect(
        scrubUrlsInText(
          'HTTPS://a.test/x?q=1 and wss://b.test/s?apikey=k&vsn=1',
        ),
        'HTTPS://a.test/x and wss://b.test/s',
      );
    });

    test('drops the whole query even when it contains a parenthesis', () {
      expect(
        scrubUrlsInText('uri=https://a.test/t?search_term=eq.foo)%20bar'),
        'uri=https://a.test/t',
      );
    });

    test('keeps the quote that closes a quoted URL', () {
      expect(
        scrubUrlsInText(
          '''failed 'https://a.test/x?q=secret' and "https://a.test/y?q=secret" twice''',
        ),
        '''failed 'https://a.test/x' and "https://a.test/y" twice''',
      );
    });

    test('keeps a URL without a query and text without a URL', () {
      expect(
        scrubUrlsInText('see https://example.com/terms'),
        'see https://example.com/terms',
      );
      expect(scrubUrlsInText('what?# is not a url'), 'what?# is not a url');
    });

    test(
      'handles empty text, a query with a fragment and a fragment first',
      () {
        expect(scrubUrlsInText(''), '');
        expect(scrubUrlsInText('https://a.test/x?a=1#b'), 'https://a.test/x');
        expect(
          scrubUrlsInText('https://a.test/x#f?q=secret'),
          'https://a.test/x',
        );
      },
    );

    test('does not recognise a URL without a scheme', () {
      expect(scrubUrlsInText('a.test/x?q=1'), 'a.test/x?q=1');
    });

    test('returns a very long URL-only text unchanged', () {
      final text = 'https://a.com/' * 20000;

      expect(scrubUrlsInText(text), text);
    });
  });

  group('scrubBreadcrumbUrls', () {
    test('cleans the message and string data values', () {
      final breadcrumb = Breadcrumb(
        message: 'GET https://a.test/rest/v1/t?search_term=eq.jane',
        data: {
          'url': 'https://a.test/rest/v1/t?search_term=eq.jane',
          'status_code': 500,
        },
      );

      final scrubbed = scrubbedBreadcrumb(breadcrumb);

      expect(scrubbed.message, 'GET https://a.test/rest/v1/t');
      expect(scrubbed.data, {
        'url': 'https://a.test/rest/v1/t',
        'status_code': 500,
      });
    });

    test('cleans strings inside nested maps and lists', () {
      final breadcrumb = Breadcrumb(
        data: {
          'request': {
            'url': 'https://a.test/t?search_term=eq.jane',
            'attempts': ['https://a.test/t?q=jane', 2],
          },
        },
      );

      final scrubbed = scrubbedBreadcrumb(breadcrumb);

      expect(scrubbed.data, {
        'request': {
          'url': 'https://a.test/t',
          'attempts': ['https://a.test/t', 2],
        },
      });
    });

    test('drops the SDK query and fragment entries', () {
      final breadcrumb = Breadcrumb(
        data: {
          'url': 'https://a.test/rest/v1/t',
          'http.query': 'search_term=eq.jane',
          'http.fragment': 'jane',
          'method': 'DELETE',
        },
      );

      final scrubbed = scrubbedBreadcrumb(breadcrumb);

      expect(scrubbed.data, {
        'url': 'https://a.test/rest/v1/t',
        'method': 'DELETE',
      });
    });

    test('drops a breadcrumb it cannot scrub', () {
      final cyclic = <String, dynamic>{};
      cyclic['self'] = cyclic;
      final breadcrumb = Breadcrumb(
        message: 'https://a.test/t?q=jane',
        data: cyclic,
      );

      expect(scrubBreadcrumbUrls(breadcrumb, Hint()), isNull);
    });

    test('passes a missing breadcrumb through', () {
      expect(scrubBreadcrumbUrls(null, Hint()), isNull);
    });
  });

  group('scrubEventUrls', () {
    test('cleans the message, the exception values and the request', () {
      final event = SentryEvent(
        message: SentryMessage(
          'failed: https://a.test/t?search_term=eq.jane',
          template: 'failed: %s https://a.test/t?search_term=eq.jane',
          params: ['https://a.test/t?search_term=eq.jane'],
        ),
        exceptions: [
          SentryException(
            type: 'ClientException',
            value: 'reset, uri=https://a.test/t?search_term=eq.jane',
          ),
        ],
        request: SentryRequest(
          url: 'https://a.test/t?search_term=eq.jane',
          method: 'DELETE',
          queryString: 'search_term=eq.jane',
          fragment: 'jane',
          cookies: 'session=abc',
          headers: {'authorization': 'Bearer token'},
          data: {'search_term': 'jane'},
        ),
      );

      final scrubbed = scrubbedEvent(event);

      expect(present(scrubbed.message).formatted, 'failed: https://a.test/t');
      expect(present(scrubbed.message).template, 'failed: %s https://a.test/t');
      expect(present(scrubbed.message).params, ['https://a.test/t']);
      expect(
        present(scrubbed.exceptions).single.value,
        'reset, uri=https://a.test/t',
      );
      expect(present(scrubbed.request).url, 'https://a.test/t');
      expect(present(scrubbed.request).method, 'DELETE');
      expect(present(scrubbed.request).queryString, isNull);
      expect(present(scrubbed.request).fragment, isNull);
      expect(present(scrubbed.request).cookies, isNull);
      expect(present(scrubbed.request).headers, isEmpty);
      expect(present(scrubbed.request).data, isNull);
    });

    test('cleans the log message AppLogger puts into the log context', () {
      final event = SentryEvent(contexts: Contexts());
      event.contexts['log'] = {
        'message': '[Repo] failed, uri=https://a.test/t?search_term=eq.jane',
      };

      final scrubbed = scrubbedEvent(event);

      expect(scrubbed.contexts['log'], {
        'message': '[Repo] failed, uri=https://a.test/t',
      });
    });

    test('drops an event it cannot scrub', () {
      final cyclic = <String, dynamic>{};
      cyclic['self'] = cyclic;
      final event = SentryEvent(contexts: Contexts());
      event.contexts['log'] = cyclic;

      expect(scrubEventUrls(event, Hint()), isNull);
    });

    test('cleans a context that holds a string', () {
      final event = SentryEvent(contexts: Contexts());
      event.contexts['note'] = 'see https://a.test/t?q=jane';

      final scrubbed = scrubbedEvent(event);

      expect(scrubbed.contexts['note'], 'see https://a.test/t');
    });

    test('leaves SDK contexts that are not maps or strings alone', () {
      final device = SentryDevice(name: 'https://a.test/t?q=jane');
      final event = SentryEvent(contexts: Contexts(device: device));

      final scrubbed = scrubbedEvent(event);

      expect(scrubbed.contexts.device, same(device));
      expect(present(scrubbed.contexts.device).name, 'https://a.test/t?q=jane');
    });

    test('cleans tags and the transaction name', () {
      final event = SentryEvent(
        tags: {'url': 'https://a.test/t?q=jane', 'logger_tag': 'Repo'},
        transaction: 'GET https://a.test/t?q=jane',
      );

      final scrubbed = scrubbedEvent(event);

      expect(scrubbed.tags, {'url': 'https://a.test/t', 'logger_tag': 'Repo'});
      expect(scrubbed.transaction, 'GET https://a.test/t');
    });

    test('keeps an exception without a value and a request without a URL', () {
      final event = SentryEvent(
        message: SentryMessage('plain'),
        exceptions: [SentryException(type: 'StateError', value: null)],
        request: SentryRequest(method: 'GET'),
      );

      final scrubbed = scrubbedEvent(event);

      expect(present(scrubbed.message).formatted, 'plain');
      expect(present(scrubbed.exceptions).single.value, isNull);
      expect(present(scrubbed.request).url, isNull);
      expect(present(scrubbed.request).method, 'GET');
    });

    test('leaves an event without a message, exceptions or request alone', () {
      final scrubbed = scrubbedEvent(SentryEvent());

      expect(scrubbed.message, isNull);
      expect(scrubbed.exceptions, isNull);
      expect(scrubbed.request, isNull);
    });
  });
}
