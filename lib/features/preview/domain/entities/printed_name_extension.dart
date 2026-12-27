/// Reads the first name out of a name printed on the estimate.
extension PrintedName on String? {
  /// The first word of the name, or null when the name is missing or blank.
  ///
  /// A name of one word is returned whole.
  String? get firstWord {
    final words = this?.trim().split(RegExp(r'\s+')) ?? const [];
    return words.isEmpty || words.first.isEmpty ? null : words.first;
  }
}
