import 'dart:async';

import 'package:construculator/libraries/network_status/interfaces/network_status.dart';
import 'package:construculator/libraries/network_status/interfaces/network_status_service.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';

/// [NetworkStatusService] that a test moves between its statuses by hand.
///
/// Starts online, as if the first check had already passed. A test for the time
/// before that check sets [NetworkStatus.unknown]. Changes are delivered
/// synchronously, so a test sees their effect without pumping.
///
/// [onlineSince] is read from the clock passed in, when the fake is created and
/// each time it goes online. With no clock it reads as [longAgo], so a test
/// that does not care about it sees a phone that has had signal for years.
class FakeNetworkStatusService implements NetworkStatusService {
  /// The [onlineSince] of a fake made with no clock.
  static final longAgo = DateTime.utc(1970);

  final Clock? _clock;
  final _changes = StreamController<NetworkStatus>.broadcast(sync: true);
  NetworkStatus _current = NetworkStatus.online;
  DateTime? _onlineSince;

  /// Creates the fake, online since [clock]'s time now, or since [longAgo].
  FakeNetworkStatusService({this._clock}) {
    _onlineSince = _now();
  }

  @override
  NetworkStatus get current => _current;

  @override
  Stream<NetworkStatus> get changes => _changes.stream;

  @override
  DateTime? get onlineSince => _onlineSince;

  /// Sets the status, and tells listeners if it differs from [current].
  void setStatus(NetworkStatus status) {
    if (status == _current) return;
    _current = status;
    _onlineSince = status == NetworkStatus.online ? _now() : null;
    _changes.add(status);
  }

  DateTime _now() => _clock?.now() ?? longAgo;

  /// Returns to online, for use between tests.
  void reset() => setStatus(NetworkStatus.online);

  /// Closes [changes].
  void dispose() => unawaited(_changes.close());
}
