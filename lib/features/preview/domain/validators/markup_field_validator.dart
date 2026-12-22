/// What a markup field holds: a percentage or a dollar amount.
enum MarkupFieldKind {
  /// A rate such as `12.5`.
  percent,

  /// A flat amount such as `500.25`.
  amount,
}

/// Why a key was not taken.
enum MarkupFieldHint {
  /// The rate would pass 999%.
  rateTooLarge,

  /// The rate would get a second decimal or a second dot.
  rateTooManyDecimals,

  /// The amount would pass $999,999.99.
  amountTooLarge,

  /// The amount would get a third decimal or a second dot.
  amountTooManyDecimals,
}

/// The text a markup field holds after a key, and why the key was refused.
class MarkupFieldEdit {
  /// The field text after the key. The old text when the key was refused.
  final String text;

  /// Why the key was refused, or null when it was taken.
  final MarkupFieldHint? hint;

  /// Creates the result of one key.
  const MarkupFieldEdit(this.text, [this.hint]);

  /// Whether the key was taken.
  bool get isAccepted => hint == null;
}

/// Applies one key to a markup field and keeps the field inside its limits.
///
/// A rate takes 0 to 999 with one decimal. An amount takes up to 999,999.99
/// with two decimals. A key that would break a limit is not taken.
class MarkupFieldValidator {
  const MarkupFieldValidator._();

  static const _maxPercentTenths = 9990;
  static const _maxAmountCents = 99999999;
  static const _percentDecimals = 1;
  static const _amountDecimals = 2;

  /// The text after [key] is added to [current].
  ///
  /// [key] is a digit `0` to `9` or `.`. When [replacesAll] is true the whole
  /// field is selected, so [key] starts a new value.
  static MarkupFieldEdit insert({
    required String current,
    required String key,
    required MarkupFieldKind kind,
    bool replacesAll = false,
  }) {
    final base = replacesAll ? '' : current;
    final candidate = _normalise(base, key);
    final hint = _refusal(candidate, kind);
    return hint == null
        ? MarkupFieldEdit(candidate)
        : MarkupFieldEdit(current, hint);
  }

  /// The text after the last key of [current] is deleted.
  static String deleteLast(String current) =>
      current.isEmpty ? current : current.substring(0, current.length - 1);

  /// The value of [text] in tenths of a percent, or null for an empty field.
  static int? percentTenths(String text) =>
      text.isEmpty ? null : _scale(text, _percentDecimals);

  /// The value of [text] in cents, or null for an empty field.
  static int? amountCents(String text) =>
      text.isEmpty ? null : _scale(text, _amountDecimals);

  static String _normalise(String base, String key) {
    if (key == '.') return base.isEmpty ? '0.' : '$base.';
    if (base == '0') return key;
    return '$base$key';
  }

  static MarkupFieldHint? _refusal(String candidate, MarkupFieldKind kind) {
    final decimals = switch (kind) {
      MarkupFieldKind.percent => _percentDecimals,
      MarkupFieldKind.amount => _amountDecimals,
    };
    final parts = candidate.split('.');
    final tooManyDecimals =
        parts.length > 2 || (parts.length == 2 && parts[1].length > decimals);
    if (tooManyDecimals) {
      return switch (kind) {
        MarkupFieldKind.percent => MarkupFieldHint.rateTooManyDecimals,
        MarkupFieldKind.amount => MarkupFieldHint.amountTooManyDecimals,
      };
    }
    final scaled = _scale(candidate, decimals);
    return switch (kind) {
      MarkupFieldKind.percent when scaled > _maxPercentTenths =>
        MarkupFieldHint.rateTooLarge,
      MarkupFieldKind.amount when scaled > _maxAmountCents =>
        MarkupFieldHint.amountTooLarge,
      _ => null,
    };
  }

  static int _scale(String text, int decimals) {
    final parts = text.split('.');
    final whole = parts[0].isEmpty ? '0' : parts[0];
    final fraction = (parts.length == 2 ? parts[1] : '').padRight(
      decimals,
      '0',
    );
    return int.parse('$whole$fraction');
  }
}
