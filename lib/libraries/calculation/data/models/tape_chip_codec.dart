import 'dart:convert';

import 'package:construculator/libraries/calculation/data/models/tape_value_codec.dart';
import 'package:construculator/libraries/calculator_engine/cost.dart';
import 'package:construculator/libraries/calculator_engine/models/calculator_preferences.dart';
import 'package:construculator/libraries/calculator_engine/models/chip.dart';
import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/typed_decimals.dart';
import 'package:construculator/libraries/calculator_engine/trades.dart';

/// Writes a tape's chip list as the `computation` JSON of a
/// `calculator_tapes` row and reads it back (Design Appendices D).
///
/// The JSON is an object with `schema_version` and `chips`. Every chip is
/// an object with a `type` — `fn_key` for a value under a function key,
/// `common` for a bare number, `result`, `bracket` or `error` — and the
/// fields that chip kind holds, so that a decoded list is equal to the one
/// encoded: a value chip keeps its tokens as typed, the exact quantity a
/// conversion re-spelled it from, the ton it was typed under and its key's
/// flags; a result keeps its key and value at full precision, and a count
/// the stored size it was made at (`size`, written only for a result that
/// carries one, so a tape with none reads and writes as before), and an
/// area a trade key named the key of the answer it named (`named_from`,
/// written the same way); a bracket
/// keeps what was typed inside it, whether it is open, and the list a
/// reopened bracket can be restored to. The operator that leads a chip is
/// its `op`; the values are written by `TapeValueCodec`.
///
/// [encode] may write a `text` beside each chip, the rendering under the
/// settings in force when the tape was banked, so a history card can show
/// the tape without re-running the formatter; [decode] does not read it.
/// A JSON whose `schema_version` is not [schemaVersion], or whose shape a
/// chip cannot be read from, is a [FormatException]: a tape written by a
/// later build is refused whole, never half-read. A bracket is one level
/// (Design Appendices D: no `bracket` among its chips), so a bracket
/// inside a bracket's chips, or inside the list it restores to, is
/// refused the same way, and so is a ton of another size than a
/// [TonDefinition]'s. A value chip whose plain number reads as a rise
/// ([ValueChip.plainNumberReadsRise]) writes `plain_rise: true`; the key is
/// left out otherwise, so a tape banked before it was added reads the same.
abstract final class TapeChipCodec {
  /// The version of the format this build writes and reads.
  static const int schemaVersion = 1;

  /// The key the format's version is written under.
  static const String versionKey = 'schema_version';

  static const String _chipsKey = 'chips';
  static const String _typeKey = 'type';
  static const String _textKey = 'text';
  static const String _keyKey = 'key';
  static const String _operatorKey = 'op';
  static const String _tokensKey = 'tokens';
  static const String _exactKey = 'exact';
  static const String _typedDegreesKey = 'typedDegrees';
  static const String _poundsPerTonKey = 'lbs_per_ton';
  static const String _keyWantsUnitKey = 'wants_unit';
  static const String _readsDegreesKey = 'degrees';
  static const String _plainNumberReadsRiseKey = 'plain_rise';
  static const String _followsARemovedResultKey = 'lost_left';
  static const String _isActiveKey = 'active';
  static const String _valueKey = 'value';
  static const String _innerKey = 'inner';
  static const String _isOpenKey = 'open';
  static const String _originalKey = 'original';
  static const String _errorKey = 'error';
  static const String _sizeKey = 'size';
  static const String _widthKey = 'width';
  static const String _heightKey = 'height';
  static const String _idKey = 'id';
  static const String _namedFromKey = 'named_from';
  static const String _rateKey = 'rate';
  static const String _unitKey = 'unit';
  static const String _dollarsKey = 'dollars';
  static const String _wasteKey = 'waste';
  static const String _densityKey = 'density';
  static const String _nameKey = 'name';
  static const String _poundsPerCubicYardKey = 'lbs_per_yd3';
  static const String _typedKey = 'typed';
  static const String _countKey = 'count';

  /// The JSON text of [chips]; [text] renders a chip for its `text`.
  static String encode(
    List<TapeChip> chips, {
    String Function(TapeChip chip)? text,
  }) => jsonEncode({
    versionKey: schemaVersion,
    _chipsKey: [for (final chip in chips) _chip(chip, text)],
  });

  /// The tape as typed, from the `text` [encode] wrote beside each chip of
  /// [json]: the chips' texts in order, joined by spaces, with a space after
  /// the operator that leads a chip ("12 × 5 +", decision tree row 600) and
  /// around every operator inside a bracket ("2 + (3 × 4) × 5", row 576).
  /// A value under a function key is written after its key's name, as the
  /// tape shows it ("Length 22ft Width 18ft 8in"). An error chip is left
  /// out, its text being the error's code rather than words the tape shows;
  /// a chip with no text adds nothing, and a [json] that holds no chip list
  /// reads as empty.
  static String typedText(String json) {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException {
      return '';
    }
    if (decoded case {_chipsKey: final List<Object?> chips}) {
      return [
        for (final chip in chips)
          if (chip case {
            _typeKey: final type,
            _textKey: final String text,
          } when type != 'error' && text.isNotEmpty)
            switch (_spacedAfterOperator(text, chip[_operatorKey])) {
              final spaced when type == 'bracket' => _spacedInsideBracket(
                spaced,
              ),
              final spaced => switch (chip[_keyKey]) {
                final String key when type == 'fn_key' => _namedAfterOperator(
                  spaced,
                  key,
                  chip[_operatorKey],
                ),
                _ => spaced,
              },
            },
      ].join(' ');
    }
    return '';
  }

  static String _spacedAfterOperator(String text, Object? operatorName) {
    final symbol = Operator.values.asNameMap()[operatorName]?.symbol;
    if (symbol == null || !text.startsWith(symbol)) return text;
    final rest = text.substring(symbol.length);
    return rest.isEmpty ? symbol : '$symbol $rest';
  }

  static String _namedAfterOperator(
    String spaced,
    String key,
    Object? operatorName,
  ) {
    final symbol = Operator.values.asNameMap()[operatorName]?.symbol;
    if (symbol == null || !spaced.startsWith(symbol)) return '$key $spaced';
    final rest = spaced.substring(symbol.length).trimLeft();
    return rest.isEmpty ? '$symbol $key' : '$symbol $key $rest';
  }

  static String _spacedInsideBracket(String spaced) {
    final open = spaced.indexOf('(');
    if (open < 0) return spaced;
    final inside = spaced
        .substring(open + 1)
        .replaceAllMapped(_operatorSymbol, (match) => ' ${match[0]} ')
        .trim();
    return '${spaced.substring(0, open + 1)}$inside';
  }

  static final RegExp _operatorSymbol = RegExp(
    '[${Operator.values.map((operator) => operator.symbol).join()}]',
  );

  /// The chips [json] holds.
  static List<TapeChip> decode(String json) {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException {
      throw const FormatException('Unreadable tape: not JSON');
    }
    final root = TapeValueCodec.object(decoded, 'tape');
    if (root[versionKey] != schemaVersion) {
      throw FormatException('Unreadable tape: $versionKey ${root[versionKey]}');
    }
    return _chips(root[_chipsKey], _chipsKey);
  }

  static Map<String, Object?> _chip(
    TapeChip chip,
    String Function(TapeChip chip)? text,
  ) => {
    ...switch (chip) {
      ValueChip() => {
        _typeKey: chip.key == null ? 'common' : 'fn_key',
        _keyKey: chip.key,
        _operatorKey: chip.operator?.name,
        _tokensKey: TapeValueCodec.entry(chip.entry),
        _exactKey: switch (chip.exact) {
          final exact? => {
            _valueKey: TapeValueCodec.quantity(exact.value),
            _tokensKey: TapeValueCodec.entry(exact.spelled),
            ..._typed(exact.typed),
            if (exact.typedDegrees case final typed?)
              _typedDegreesKey: TapeValueCodec.entry(typed),
          },
          null => null,
        },
        _poundsPerTonKey: chip.poundsPerTon,
        _keyWantsUnitKey: chip.keyWantsUnit,
        _readsDegreesKey: chip.readsDegrees,
        if (chip.plainNumberReadsRise) _plainNumberReadsRiseKey: true,
        if (chip.followsARemovedResult) _followsARemovedResultKey: true,
        _isActiveKey: chip.isActive,
      },
      ResultChip() => {
        _typeKey: 'result',
        _keyKey: chip.key,
        _operatorKey: chip.operator?.name,
        _valueKey: TapeValueCodec.quantity(chip.value),
        if (chip.size case final size?)
          _sizeKey: {
            _widthKey: TapeValueCodec.quantity(size.width),
            _heightKey: TapeValueCodec.quantity(size.height),
            _idKey: size.id,
          },
        _namedFromKey: ?chip.namedFrom,
        if (chip.rate case final rate?)
          _rateKey: {
            _unitKey: rate.unit.name,
            _dollarsKey: rate.dollars,
            _wasteKey: rate.wastePercent,
          },
        if (chip.density case final density?)
          _densityKey: {
            _nameKey: density.name,
            _poundsPerCubicYardKey: density.poundsPerCubicYard,
          },
        ..._typed(chip.typed),
      },
      BracketChip() => {
        _typeKey: 'bracket',
        _operatorKey: chip.operator?.name,
        _innerKey: [for (final inner in chip.inner) _chip(inner, null)],
        _isOpenKey: chip.isOpen,
        if (chip.followsARemovedResult) _followsARemovedResultKey: true,
        _originalKey: switch (chip.original) {
          final original? => [for (final c in original) _chip(c, null)],
          null => null,
        },
      },
      ErrorChip() => {
        _typeKey: 'error',
        _errorKey: chip.error.name,
        _keyKey: ?chip.trigKey,
      },
    },
    if (text != null) _textKey: text(chip),
  };

  static Map<String, Object?> _typed(TypedDecimals typed) => {
    if (typed != TypedDecimals.none)
      _typedKey: {
        _countKey: typed.count,
        TapeValueCodec.unitKey: ?typed.homeUnit?.name,
        TapeValueCodec.spellingKey: ?typed.homeSpelling?.name,
      },
  };

  static TypedDecimals _typedFrom(Map<String, Object?> json, String where) {
    final typed = json[_typedKey];
    if (typed == null) return TypedDecimals.none;
    final path = '$where.$_typedKey';
    final object = TapeValueCodec.object(typed, path);
    final count = TapeValueCodec.optionalInteger(object, _countKey, path) ?? 0;
    if (count < 0) throw FormatException('Unreadable tape: $path.$_countKey');
    return TypedDecimals(
      count,
      unit: TapeValueCodec.optionalUnit(object, path),
      spelling: TapeValueCodec.optionalSpelling(object, path),
    );
  }

  static List<TapeChip> _chips(
    Object? json,
    String where, {
    bool insideBracket = false,
  }) => [
    for (final (index, chip) in TapeValueCodec.list(json, where).indexed)
      _chipFrom(
        TapeValueCodec.object(chip, '$where[$index]'),
        '$where[$index]',
        insideBracket: insideBracket,
      ),
  ];

  static TapeChip _chipFrom(
    Map<String, Object?> json,
    String where, {
    required bool insideBracket,
  }) => switch (json[_typeKey]) {
    'fn_key' || 'common' => ValueChip(
      key: TapeValueCodec.optionalText(json, _keyKey, where),
      operator: _operator(json, where),
      entry: TapeValueCodec.entryFrom(json[_tokensKey], '$where.$_tokensKey'),
      exact: switch (json[_exactKey]) {
        null => null,
        final exact => _exact(
          TapeValueCodec.object(exact, '$where.$_exactKey'),
          '$where.$_exactKey',
        ),
      },
      poundsPerTon: _poundsPerTon(json, where),
      keyWantsUnit: TapeValueCodec.flag(json, _keyWantsUnitKey, where),
      readsDegrees: TapeValueCodec.flag(json, _readsDegreesKey, where),
      plainNumberReadsRise: TapeValueCodec.optionalFlag(
        json,
        _plainNumberReadsRiseKey,
        where,
      ),
      followsARemovedResult: TapeValueCodec.optionalFlag(
        json,
        _followsARemovedResultKey,
        where,
      ),
      isActive: TapeValueCodec.flag(json, _isActiveKey, where),
    ),
    'result' => ResultChip(
      key: TapeValueCodec.text(json, _keyKey, where),
      operator: _operator(json, where),
      value: TapeValueCodec.quantityFrom(json[_valueKey], '$where.$_valueKey'),
      size: switch (json[_sizeKey]) {
        null => null,
        final size => _size(
          TapeValueCodec.object(size, '$where.$_sizeKey'),
          '$where.$_sizeKey',
        ),
      },
      namedFrom: TapeValueCodec.optionalText(json, _namedFromKey, where),
      rate: switch (json[_rateKey]) {
        null => null,
        final rate => _rate(
          TapeValueCodec.object(rate, '$where.$_rateKey'),
          '$where.$_rateKey',
        ),
      },
      density: switch (json[_densityKey]) {
        null => null,
        final density => _density(
          TapeValueCodec.object(density, '$where.$_densityKey'),
          '$where.$_densityKey',
        ),
      },
      typed: _typedFrom(json, where),
    ),
    'bracket' when insideBracket => throw FormatException(
      'Unreadable tape: $where.$_typeKey',
    ),
    'bracket' => BracketChip(
      operator: _operator(json, where),
      inner: _chips(json[_innerKey], '$where.$_innerKey', insideBracket: true),
      isOpen: TapeValueCodec.flag(json, _isOpenKey, where),
      followsARemovedResult: TapeValueCodec.optionalFlag(
        json,
        _followsARemovedResultKey,
        where,
      ),
      original: switch (json[_originalKey]) {
        null => null,
        final original => _chips(
          original,
          '$where.$_originalKey',
          insideBracket: true,
        ),
      },
    ),
    'error' => ErrorChip(
      CalculationError.values.asNameMap()[json[_errorKey]] ??
          (throw FormatException('Unreadable tape: $where.$_errorKey')),
      trigKey: TapeValueCodec.optionalText(json, _keyKey, where),
    ),
    _ => throw FormatException('Unreadable tape: $where.$_typeKey'),
  };

  static CostRate _rate(Map<String, Object?> json, String where) => CostRate(
    unit:
        RateUnit.values.asNameMap()[json[_unitKey]] ??
        (throw FormatException('Unreadable tape: $where.$_unitKey')),
    dollars: _real(json, _dollarsKey, where),
    wastePercent: _real(json, _wasteKey, where),
  );

  static NamedDensity _density(Map<String, Object?> json, String where) =>
      NamedDensity(
        name: TapeValueCodec.text(json, _nameKey, where),
        poundsPerCubicYard: _real(json, _poundsPerCubicYardKey, where),
      );

  static double _real(Map<String, Object?> json, String key, String where) =>
      switch (json[key]) {
        final num value => value.toDouble(),
        _ => throw FormatException('Unreadable tape: $where.$key'),
      };

  static PieceSize _size(Map<String, Object?> json, String where) => PieceSize(
    width: _length(json[_widthKey], '$where.$_widthKey'),
    height: _length(json[_heightKey], '$where.$_heightKey'),
    id: TapeValueCodec.optionalText(json, _idKey, where),
  );

  static Length _length(Object? json, String where) =>
      switch (TapeValueCodec.quantityFrom(json, where)) {
        final Length length => length,
        _ => throw FormatException('Unreadable tape: $where'),
      };

  static ExactSpelling _exact(Map<String, Object?> json, String where) => (
    value: TapeValueCodec.quantityFrom(json[_valueKey], '$where.$_valueKey'),
    spelled: TapeValueCodec.entryFrom(json[_tokensKey], '$where.$_tokensKey'),
    typed: _typedFrom(json, where),
    typedDegrees: switch (json[_typedDegreesKey]) {
      null => null,
      final typed => TapeValueCodec.entryFrom(
        typed,
        '$where.$_typedDegreesKey',
      ),
    },
  );

  static int? _poundsPerTon(Map<String, Object?> json, String where) =>
      switch (TapeValueCodec.optionalInteger(json, _poundsPerTonKey, where)) {
        null => null,
        final pounds
            when TonDefinition.values.any(
              (ton) => ton.poundsPerTon == pounds,
            ) =>
          pounds,
        _ => throw FormatException('Unreadable tape: $where.$_poundsPerTonKey'),
      };

  static Operator? _operator(Map<String, Object?> json, String where) =>
      switch (json[_operatorKey]) {
        null => null,
        final name =>
          Operator.values.asNameMap()[name] ??
              (throw FormatException('Unreadable tape: $where.$_operatorKey')),
      };
}
