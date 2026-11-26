// coverage:ignore-file
import 'package:app_links/app_links.dart';
import 'package:construculator/libraries/app_links/interfaces/app_links_wrapper.dart';

/// [AppLinksWrapper] backed by the app_links plugin.
class AppLinksWrapperImpl implements AppLinksWrapper {
  final AppLinks _appLinks;

  /// Reads links from [appLinks], or from the plugin's shared instance.
  AppLinksWrapperImpl({AppLinks? appLinks})
    : _appLinks = appLinks ?? AppLinks();

  @override
  Stream<Uri> get links => _appLinks.uriLinkStream;
}
