// coverage:ignore-file
import 'package:construculator/libraries/network_status/interfaces/network_status.dart';

/// Tells the app whether the phone is online, and when that changes.
///
/// Works before login, because it does not depend on the sync service. Tests
/// drive it by hand with `FakeNetworkStatusService`.
abstract class NetworkStatusService {
  /// The status now.
  ///
  /// [NetworkStatus.unknown] until an internet check first gives an answer or
  /// the system reports no network, and never again after that.
  NetworkStatus get current;

  /// Emits the new value of [current] each time it changes, and only then.
  ///
  /// Several listeners are allowed. A listener that subscribes late does not
  /// get the current value, so it reads [current] first.
  Stream<NetworkStatus> get changes;

  /// When [current] last became online, or null while it is offline or unknown.
  ///
  /// Kept once for the whole app, so a screen that opens later still knows
  /// when the signal came back. Nothing is saved, so after each app start it
  /// is null until the first internet check passes.
  DateTime? get onlineSince;
}
