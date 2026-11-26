import 'dart:async';

import 'package:construculator/libraries/app_links/interfaces/app_links_wrapper.dart';

/// [AppLinksWrapper] that a test opens links on by hand.
///
/// Like the plugin, it holds a link opened before anyone listens and delivers
/// it to the first listener. It allows only one listener, so a test fails when
/// two objects listen to [links].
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
