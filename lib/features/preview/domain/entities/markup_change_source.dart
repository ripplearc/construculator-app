// coverage:ignore-file
/// What started a markup change.
enum MarkupChangeSource {
  /// A tap on a chip, or on a "Back to" link.
  chip,

  /// A tap on the Overall or Per category button.
  tab,

  /// Apply in the markup form.
  formApply,

  /// Apply in the "not applied" message.
  messageApply,
}
