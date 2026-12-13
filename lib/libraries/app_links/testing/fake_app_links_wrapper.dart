import 'dart:async';

import 'package:construculator/libraries/app_links/interfaces/app_links_wrapper.dart';

/// [AppLinksWrapper] that a test opens links on by hand.
///
/// Like the plugin, it holds a link opened before anyone listens and delivers
/// it to the first listener. Unlike the plugin, it allows only one listener.
/// The plugin lets a second listener subscribe, and that listener silently
/// misses the launch link, so this fake makes a test fail instead.
class FakeAppLinksWrapper implements AppLinksWrapper {
  final _links = StreamController<Uri>(sync: true);

  @override
  Stream<Uri> get links => _links.stream;

  /// Whether something is listening to [links].
  bool get hasListener => _links.hasListener;

  /// Opens the app with [link], as if the operating system had.
  void open(Uri link) => _links.add(link);

  /// Makes [links] report [error], as if the plugin had failed.
  void fail(Object error) => _links.addError(error);

  /// Closes [links], for use at the end of a test.
  void dispose() => unawaited(_links.close());
}
