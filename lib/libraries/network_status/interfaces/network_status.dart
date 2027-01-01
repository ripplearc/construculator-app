// coverage:ignore-file
/// Whether the phone can reach the internet.
///
/// [unknown] is not [offline]. Compare with [offline] before telling the user
/// there is no signal, and with [online] before relying on a signal.
enum NetworkStatus {
  /// Nothing has said yet whether the phone can reach the internet.
  unknown,

  /// The phone can reach the internet.
  online,

  /// The phone has no network, or its network cannot reach the internet.
  offline,
}
