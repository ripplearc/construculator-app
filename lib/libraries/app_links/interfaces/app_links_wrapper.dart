// coverage:ignore-file
/// The links the operating system opens the app with, such as a sign-in link
/// from an email.
///
/// Wraps the app_links plugin so code outside the plugin never imports it.
/// The plugin holds the link that started the app on the native side and
/// delivers it once, to the first listener. By convention exactly one object,
/// the sign-in link handler, listens to [links], and it does so before
/// anything else could.
abstract class AppLinksWrapper {
  /// Emits each link the app is opened with, starting with the one that
  /// launched the app, if any.
  Stream<Uri> get links;
}
