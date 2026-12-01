/// What the app means by a sign-out that it starts itself.
enum SignOutIntent {
  /// Run the shared delete routine for this sign-out.
  delete,

  /// Keep the data and save the sign-out date, unless nobody owns the data.
  keep,

  /// The queue item that started the sign-out already did the work, so the
  /// event the sign-out causes does nothing.
  handled,
}

/// Holds the intent of the sign-out that the running queue item has started,
/// until the event it causes arrives.
///
/// The event service takes the intent when the event arrives, so a late event
/// is still handled by the intent of the item that started it.
class PendingSignOutIntent {
  SignOutIntent? _intent;

  /// Remembers [intent] for the next sign-out event.
  void set(SignOutIntent intent) => _intent = intent;

  /// Returns the remembered intent and forgets it.
  SignOutIntent? take() {
    final intent = _intent;
    _intent = null;
    return intent;
  }

  /// Forgets the remembered intent.
  void clear() => _intent = null;
}
