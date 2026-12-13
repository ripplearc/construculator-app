import 'package:sentry_flutter/sentry_flutter.dart';

final _httpOrWebSocketUrl = RegExp(
  r'''(?:https?|wss?)://[^\s"'<>]+''',
  caseSensitive: false,
);

final _queryOrFragmentStart = RegExp(r'[?#]');

/// Removes the query string and fragment from every http(s) and ws(s) URL in
/// [text]. A URL ends at whitespace, a quote or an angle bracket, so text after
/// an unencoded space in a query is kept. Relative paths and URLs without a
/// scheme are not recognised.
///
/// Request filters travel in the query string, for example
/// `search_term=eq.<term>` in a PostgREST delete, so a URL printed by an
/// exception or an HTTP breadcrumb can carry what the user typed.
String scrubUrlsInText(String text) =>
    text.replaceAllMapped(_httpOrWebSocketUrl, (match) {
      final url = match.group(0) ?? '';
      final end = url.indexOf(_queryOrFragmentStart);
      return end == -1 ? url : url.substring(0, end);
    });

/// `beforeBreadcrumb` hook: scrubs URLs in the breadcrumb message and in every
/// string inside its data, including nested maps and lists, and drops the
/// SDK's separate `http.query` and `http.fragment` entries. Objects other than
/// strings, maps and lists inside the data are not scrubbed.
///
/// Returns null, which drops the breadcrumb, if scrubbing fails.
Breadcrumb? scrubBreadcrumbUrls(Breadcrumb? breadcrumb, Hint hint) {
  if (breadcrumb == null) return null;
  try {
    final message = breadcrumb.message;
    final data = breadcrumb.data;
    if (message != null) breadcrumb.message = scrubUrlsInText(message);
    if (data != null) {
      breadcrumb.data = <String, dynamic>{
        for (final entry in data.entries)
          if (entry.key != 'http.query' && entry.key != 'http.fragment')
            entry.key: _scrubValue(entry.value),
      };
    }
    return breadcrumb;
  } catch (_) {
    // The SDK sends the original object when a hook throws, so a failed
    // scrub must drop the breadcrumb instead of sending unscrubbed text.
    return null;
  }
}

/// `beforeSend` hook: scrubs URLs in the event message, exception values, tags,
/// transaction name and custom contexts, which is where `AppLogger.error` puts
/// its message.
///
/// The request is replaced by one that keeps only the method and the URL
/// without query string and fragment. Headers, cookies, body and environment
/// are dropped on purpose. `extra`, `user`, exception mechanism data, the
/// breadcrumbs already attached to the event and transaction spans are not
/// scrubbed.
///
/// Returns null, which drops the event, if scrubbing fails.
SentryEvent? scrubEventUrls(SentryEvent event, Hint hint) {
  try {
    final message = event.message;
    final request = event.request;
    final tags = event.tags;
    final transaction = event.transaction;
    if (message != null) {
      final template = message.template;
      final params = message.params;
      message.formatted = scrubUrlsInText(message.formatted);
      if (template != null) message.template = scrubUrlsInText(template);
      if (params != null) message.params = _scrubValue(params) as List<dynamic>;
    }
    for (final exception in event.exceptions ?? const <SentryException>[]) {
      final value = exception.value;
      if (value != null) exception.value = scrubUrlsInText(value);
    }
    if (tags != null) {
      event.tags = {
        for (final tag in tags.entries) tag.key: scrubUrlsInText(tag.value),
      };
    }
    if (transaction != null) event.transaction = scrubUrlsInText(transaction);
    for (final key in event.contexts.keys.toList()) {
      final context = event.contexts[key];
      if (context is Map || context is String) {
        event.contexts[key] = _scrubValue(context);
      }
    }
    if (request != null) {
      final url = request.url;
      // ignore: no_direct_instantiation, reason: SDK value object, not a service
      event.request = SentryRequest(
        url: url == null ? null : scrubUrlsInText(url),
        method: request.method,
      );
    }
    return event;
  } catch (_) {
    // The SDK sends the original object when a hook throws, so a failed
    // scrub must drop the event instead of sending unscrubbed text.
    return null;
  }
}

dynamic _scrubValue(dynamic value) => switch (value) {
  String() => scrubUrlsInText(value),
  Map() => {
    for (final entry in value.entries) entry.key: _scrubValue(entry.value),
  },
  List() => [for (final item in value) _scrubValue(item)],
  _ => value,
};
