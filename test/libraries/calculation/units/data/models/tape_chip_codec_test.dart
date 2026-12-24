import 'dart:convert';

import 'package:construculator/libraries/calculation/data/models/tape_chip_codec.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const length = ValueChip(
    key: 'Length',
    entry: EntryBuffer([Token(digits: '22', unit: Unit.foot)]),
    isActive: false,
  );
  const width = ValueChip(
    key: 'Width',
    entry: EntryBuffer([
      Token(digits: '18', unit: Unit.foot),
      Token(digits: '8', unit: Unit.inch),
    ]),
    isActive: false,
  );
  final area = ResultChip(
    key: 'Area',
    value: Area(410.67 * 4096 * 144, unit: Unit.foot),
  );
  const two = ValueChip(
    entry: EntryBuffer([Token(digits: '2')]),
    isActive: false,
  );
  const three = ValueChip(
    operator: Operator.add,
    entry: EntryBuffer([Token(digits: '3')]),
    isActive: false,
  );
  const four = ValueChip(
    operator: Operator.multiply,
    entry: EntryBuffer([Token(digits: '4')]),
    isActive: false,
  );

  group('TapeChipCodec', () {
    test('every chip kind round-trips with its payload: a named value, a '
        'bare number, a result, an open and a closed bracket with what a '
        'reopened one restores to, and an error', () {
      const converted = ValueChip(
        key: 'Width',
        entry: EntryBuffer([
          Token(digits: '6.222', unit: Unit.yard, typedAs: '18ft 8in'),
        ]),
        exact: (
          value: Length(14336, unit: Unit.footInch),
          spelled: EntryBuffer([Token(digits: '6.222', unit: Unit.yard)]),
          typed: TypedDecimals.none,
          typedDegrees: null,
        ),
        isActive: false,
      );
      const ton = ValueChip(
        operator: Operator.add,
        entry: EntryBuffer([Token(digits: '2', unit: Unit.ton)]),
        poundsPerTon: 2240,
        isActive: false,
      );
      const pitch = ValueChip(
        key: 'Pitch',
        entry: EntryBuffer([Token(digits: '30')]),
        keyWantsUnit: false,
        readsDegrees: true,
      );
      final chips = <TapeChip>[
        length,
        width,
        area,
        converted,
        ton,
        pitch,
        const ResultChip(
          key: 'Calc',
          value: Scalar(14),
          operator: Operator.multiply,
        ),
        const BracketChip(
          operator: Operator.add,
          inner: [three, four],
          isOpen: false,
        ),
        const BracketChip(
          operator: Operator.multiply,
          inner: [two],
          original: [two, three],
        ),
        const BracketChip(),
        const ErrorChip(CalculationError.dimensionError),
        const ErrorChip(CalculationError.divisionByZero),
        const ErrorChip(CalculationError.outOfRange, trigKey: 'Tangent'),
        const ValueChip(key: 'Height', entry: EntryBuffer([])),
        const BracketChip(inner: [two], isOpen: false),
        length,
      ];
      final json = TapeChipCodec.encode(chips);
      final read = TapeChipCodec.decode(json);
      expect(read, chips);
      for (final (index, chip) in read.indexed) {
        expect(chip.runtimeType, chips[index].runtimeType, reason: '$chip');
      }
      final readPitch = read[5] as ValueChip;
      expect(readPitch.keyWantsUnit, isFalse);
      expect(readPitch.readsDegrees, isTrue);
      expect(readPitch.isActive, isTrue);
      expect((read[3] as ValueChip).exact, converted.exact);
      expect((read[4] as ValueChip).poundsPerTon, 2240);
      expect(read.sublist(14), [
        const BracketChip(inner: [two], isOpen: false),
        length,
      ]);
    });

    test('a bracket inside a bracket\'s chips, or inside the list it '
        'restores to, is refused as an unreadable tape (Design Appendices '
        'D: a bracket is one level)', () {
      const nested = BracketChip(
        operator: Operator.add,
        inner: [three],
        isOpen: false,
      );
      for (final (chips, where) in [
        (
          const [
            BracketChip(inner: [two, nested], isOpen: false),
          ],
          'chips[0].inner[1].type',
        ),
        (
          const [
            two,
            BracketChip(
              operator: Operator.multiply,
              inner: [two],
              original: [nested],
            ),
          ],
          'chips[1].original[0].type',
        ),
      ]) {
        expect(
          () => TapeChipCodec.decode(TapeChipCodec.encode(chips)),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'Unreadable tape: $where',
            ),
          ),
          reason: where,
        );
      }
      expect(
        TapeChipCodec.decode(
          TapeChipCodec.encode(const [
            BracketChip(inner: [two], original: [two, three]),
            nested,
          ]),
        ),
        const [
          BracketChip(inner: [two], original: [two, three]),
          nested,
        ],
      );
    });

    test('a ton of another size than the short or the long ton is refused '
        'as an unreadable tape', () {
      String tonChip(Object pounds) => jsonEncode({
        'schema_version': 1,
        'chips': [
          {
            'type': 'common',
            'tokens': [
              {'n': '2', 'unit': 'ton'},
            ],
            'lbs_per_ton': pounds,
            'wants_unit': true,
            'degrees': false,
            'active': false,
          },
        ],
      });
      for (final pounds in [0, -2000, 1000, 2204]) {
        expect(
          () => TapeChipCodec.decode(tonChip(pounds)),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'Unreadable tape: chips[0].lbs_per_ton',
            ),
          ),
          reason: '$pounds',
        );
      }
      for (final ton in TonDefinition.values) {
        expect(
          (TapeChipCodec.decode(tonChip(ton.poundsPerTon)).single as ValueChip)
              .poundsPerTon,
          ton.poundsPerTon,
        );
      }
    });

    test('a magnitude too large for a double reads as no number, and is '
        'refused as an unreadable tape', () {
      expect(
        () => TapeChipCodec.decode(
          '{"schema_version":1,"chips":[{"type":"result","key":"Calc",'
          '"value":{"dim":"scalar","value":1e400,"pads":false}}]}',
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'Unreadable tape: chips[0].value.value',
          ),
        ),
      );
    });

    test('a Pitch chip whose plain number reads as a rise keeps that '
        'reading, and a tape written without the flag reads as degrees '
        '(CA-1541)', () {
      const roof = ValueChip(
        key: 'Pitch',
        entry: EntryBuffer([Token(digits: '8')]),
        keyWantsUnit: false,
        readsDegrees: true,
        plainNumberReadsRise: true,
        isActive: false,
      );
      final json = TapeChipCodec.encode([roof, two]);
      final chips = jsonDecode(json)['chips'] as List;
      expect((chips.first as Map)['plain_rise'], isTrue);
      expect(chips.last as Map, isNot(contains('plain_rise')));
      expect(TapeChipCodec.decode(json), [roof, two]);
      final older = TapeChipCodec.encode([
        roof.copyWith(plainNumberReadsRise: false),
      ]);
      expect(TapeChipCodec.decode(older), [
        roof.copyWith(plainNumberReadsRise: false),
      ]);
      expect(
        () => TapeChipCodec.decode(
          older.replaceFirst('"degrees":true', '"degrees":true,"plain_rise":1'),
        ),
        throwsFormatException,
      );
    });

    test('a step whose left value was removed is still one when its tape is '
        'read back, and a tape saved before the mark reads as it did', () {
      const step = ValueChip(
        operator: Operator.multiply,
        entry: EntryBuffer([Token(digits: '10')]),
        isActive: false,
      );
      const bracket = BracketChip(
        operator: Operator.add,
        inner: [two],
        isOpen: false,
      );
      final chips = [
        step.copyWith(followsARemovedResult: true),
        bracket.copyWith(followsARemovedResult: true),
        step,
        bracket,
      ];
      final json = TapeChipCodec.encode(chips);
      final saved = jsonDecode(json)['chips'] as List;
      expect(
        [for (final chip in saved) (chip as Map)['lost_left']],
        [true, true, null, null],
      );
      final read = TapeChipCodec.decode(json);
      expect(read, chips);
      expect(
        Tape(chips: read.take(1).toList()).pressEquals(),
        const TapeRefused(TapeRefusal.stepLostItsValue),
      );
      expect(
        () => TapeChipCodec.decode(
          json.replaceFirst('"lost_left":true', '"lost_left":1'),
        ),
        throwsFormatException,
      );
    });

    test('a count keeps the stored size it was made at, with the name of '
        'its stored row or with none; a result with no size writes no size, '
        'so a tape banked before reads as it did (rule 4.7)', () {
      PieceSize sheet({String? id}) => PieceSize(
        width: const Length(48 * Length.ticksPerInch, unit: Unit.inch),
        height: const Length(96 * Length.ticksPerInch, unit: Unit.inch),
        id: id,
      );
      final chips = <TapeChip>[
        const ResultChip(key: 'Area', value: Area(180.0 * 147456)),
        ResultChip(
          key: 'Number of sheets',
          value: const Scalar(5.625),
          size: sheet(id: 'sheet_48x96in'),
        ),
        ResultChip(
          key: 'Number of sheets',
          value: const Scalar(5.625),
          size: sheet(),
        ),
      ];

      final json = TapeChipCodec.encode(chips);
      final written =
          (jsonDecode(json) as Map<String, Object?>)['chips']! as List<Object?>;

      expect(TapeChipCodec.decode(json), chips);
      expect(
        (written[0]! as Map<String, Object?>).containsKey('size'),
        isFalse,
      );
      expect(
        ((written[1]! as Map<String, Object?>)['size']!
            as Map<String, Object?>)['id'],
        'sheet_48x96in',
      );
    });

    test('a cost keeps the rate it was priced at, dollars and waste per '
        'unit; a result with no rate writes none, and a rate per an unknown '
        'unit or with no number is refused naming where it sits (E1, '
        'CA-1067; rule 4.7)', () {
      const rate = CostRate(
        unit: RateUnit.squareFoot,
        dollars: 12.3,
        wastePercent: 7,
      );
      const chips = <TapeChip>[
        ResultChip(key: 'Calc', value: Area(16000.0 * 147456)),
        ResultChip(key: 'Cost', value: Money(21057600), rate: rate),
      ];

      final json = TapeChipCodec.encode(chips);
      final written =
          (jsonDecode(json) as Map<String, Object?>)['chips']! as List<Object?>;

      expect(TapeChipCodec.decode(json), chips);
      expect(
        (written[0]! as Map<String, Object?>).containsKey('rate'),
        isFalse,
      );
      expect((written[1]! as Map<String, Object?>)['rate'], {
        'unit': 'squareFoot',
        'dollars': 12.3,
        'waste': 7.0,
      });

      String tape(Map<String, Object?> rate) => jsonEncode({
        'schema_version': 1,
        'chips': [
          {
            'type': 'result',
            'key': 'Cost',
            'value': {'dim': 'money', 'value': 100},
            'rate': rate,
          },
        ],
      });
      expect(
        () => TapeChipCodec.decode(
          tape({'unit': 'perHour', 'dollars': 1, 'waste': 0}),
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('chips[0].rate.unit'),
          ),
        ),
      );
      expect(
        () => TapeChipCodec.decode(
          tape({'unit': 'squareFoot', 'dollars': 'twelve', 'waste': 0}),
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('chips[0].rate.dollars'),
          ),
        ),
      );
    });

    test('a weight keeps the material it was weighed as, name and pounds '
        'per cubic yard; a weight with no material writes none, and a '
        'material with no number is refused naming where it sits (E1, '
        'CA-1067; rules 4.7 and 4.8)', () {
      const concrete = NamedDensity(name: 'concrete', poundsPerCubicYard: 4050);
      const chips = <TapeChip>[
        ResultChip(
          key: 'Weight',
          value: Weight(810000, unit: Unit.ton),
        ),
        ResultChip(
          key: 'Weight',
          value: Weight(810000, unit: Unit.ton),
          density: concrete,
        ),
      ];

      final json = TapeChipCodec.encode(chips);
      final written =
          (jsonDecode(json) as Map<String, Object?>)['chips']! as List<Object?>;

      expect(TapeChipCodec.decode(json), chips);
      expect(
        (written[0]! as Map<String, Object?>).containsKey('density'),
        isFalse,
      );
      expect((written[1]! as Map<String, Object?>)['density'], {
        'name': 'concrete',
        'lbs_per_yd3': 4050.0,
      });
      expect(
        () => TapeChipCodec.decode(
          jsonEncode({
            'schema_version': 1,
            'chips': [
              {
                'type': 'result',
                'key': 'Weight',
                'value': (written[1]! as Map<String, Object?>)['value'],
                'density': {'name': 'concrete', 'lbs_per_yd3': 'heavy'},
              },
            ],
          }),
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('chips[0].density.lbs_per_yd3'),
          ),
        ),
      );
    });

    test('a size whose side is no length, or is missing, is refused naming '
        'where it sits', () {
      final side =
          (jsonDecode(
                TapeChipCodec.encode(const [
                  ResultChip(
                    key: 'Width',
                    value: Length(48 * Length.ticksPerInch, unit: Unit.inch),
                  ),
                ]),
              )
              as Map<String, Object?>);
      final length =
          ((side['chips']! as List<Object?>).single!
              as Map<String, Object?>)['value'];
      final scalar =
          (((jsonDecode(
                            TapeChipCodec.encode(const [
                              ResultChip(key: 'Calc', value: Scalar(2)),
                            ]),
                          )
                          as Map<String, Object?>)['chips']!
                      as List<Object?>)
                  .single!
              as Map<String, Object?>)['value'];
      String tape(Map<String, Object?> size) => jsonEncode({
        'schema_version': 1,
        'chips': [
          {
            'type': 'result',
            'key': 'Number of sheets',
            'value': scalar,
            'size': size,
          },
        ],
      });

      expect(
        () => TapeChipCodec.decode(tape({'width': scalar, 'height': length})),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('chips[0].size.width'),
          ),
        ),
      );
      expect(
        () => TapeChipCodec.decode(tape({'width': length})),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('chips[0].size.height'),
          ),
        ),
      );
    });

    test('an area a trade key named keeps the answer it named, and a result '
        'that names none writes no named_from', () {
      final chips = <TapeChip>[
        const ResultChip(
          key: 'Drywall covered area',
          value: Area(352.0 * 147456),
          namedFrom: 'Wall area',
        ),
        const ResultChip(key: 'Calc', value: Scalar(2)),
      ];

      final json = TapeChipCodec.encode(chips);
      final written =
          (jsonDecode(json) as Map<String, Object?>)['chips']! as List<Object?>;

      expect(TapeChipCodec.decode(json), chips);
      expect((written[0]! as Map<String, Object?>)['named_from'], 'Wall area');
      expect(
        (written[1]! as Map<String, Object?>).containsKey('named_from'),
        isFalse,
      );
    });

    test('an empty tape round-trips as an empty chip list', () {
      final json = TapeChipCodec.encode([]);
      expect(jsonDecode(json), {'schema_version': 1, 'chips': []});
      expect(TapeChipCodec.decode(json), isEmpty);
    });

    test('the JSON is versioned and types its chips the way Appendix D '
        'does: fn_key, common, result, bracket, and error', () {
      final json = jsonDecode(
        TapeChipCodec.encode([
          length,
          two,
          area,
          const BracketChip(inner: [three], isOpen: false),
          const ErrorChip(CalculationError.outOfRange),
        ]),
      );
      expect(json['schema_version'], 1);
      expect(
        [for (final chip in json['chips'] as List) chip['type']],
        ['fn_key', 'common', 'result', 'bracket', 'error'],
      );
      final first = (json['chips'] as List).first as Map;
      expect(first['key'], 'Length');
      expect(first['tokens'], [
        {
          'n': '22',
          'd': null,
          'unit': 'foot',
          'p': 1,
          'm': null,
          's': null,
          't': null,
        },
      ]);
      expect(first['op'], isNull);
      expect(first['exact'], isNull);
      expect(first['active'], isFalse);
      expect(first, isNot(contains('text')));
      final bracket = (json['chips'] as List)[3] as Map;
      expect((bracket['inner'] as List).single['op'], 'add');
      expect(bracket['open'], isFalse);
      expect(bracket['original'], isNull);
    });

    test('a text beside each chip is written when asked for, and ignored '
        'on read', () {
      final json = TapeChipCodec.encode(
        [length, area],
        text: (chip) => switch (chip) {
          ValueChip(:final entry) => entry.text,
          ResultChip(:final key) => key,
          BracketChip() || ErrorChip() => '',
        },
      );
      expect(
        [for (final chip in jsonDecode(json)['chips'] as List) chip['text']],
        ['22ft', 'Area'],
      );
      expect(TapeChipCodec.decode(json), [length, area]);
    });

    test('typedText reads the tape as typed from the texts beside its '
        'chips, joined by spaces with a space after each leading operator '
        '(row 600: "12 × 5 +"), leaving out an error chip, a chip with no '
        'text or an empty one, keeping whole a text its operator does not '
        'lead, and reading anything that holds no chip list as empty', () {
      final json = jsonEncode({
        'schema_version': 1,
        'chips': [
          {'type': 'common', 'text': '12'},
          {'type': 'common', 'op': 'multiply', 'text': '×5'},
          {'type': 'common', 'text': ''},
          {'type': 'result'},
          {'type': 'error', 'text': 'tooLarge'},
          {'type': 'bracket', 'op': 'subtract', 'text': '−(3×4)'},
          {'type': 'result', 'op': 'add', 'text': '60ft²'},
          {'type': 'common', 'op': 'add', 'text': '+'},
        ],
      });
      expect(TapeChipCodec.typedText(json), '12 × 5 − (3 × 4) 60ft² +');
      expect(TapeChipCodec.typedText('not a tape'), '');
      expect(TapeChipCodec.typedText(jsonEncode({'schema_version': 1})), '');
      expect(TapeChipCodec.typedText(jsonEncode(['12'])), '');
    });

    test('typedText spaces every operator inside a bracket, open or closed, '
        'as the tape spells it (decision tree row 576: "2 + (3 × 4) × 5")', () {
      String typed(List<Map<String, Object?>> chips) => TapeChipCodec.typedText(
        jsonEncode({'schema_version': 1, 'chips': chips}),
      );

      expect(
        typed([
          {'type': 'common', 'text': '2'},
          {'type': 'bracket', 'op': 'add', 'text': '+(3×4'},
        ]),
        '2 + (3 × 4',
      );
      expect(
        typed([
          {'type': 'common', 'text': '2'},
          {'type': 'bracket', 'op': 'add', 'text': '+(3×4)'},
          {'type': 'common', 'op': 'multiply', 'text': '×5'},
        ]),
        '2 + (3 × 4) × 5',
      );
      expect(
        typed([
          {'type': 'bracket', 'text': '(8÷2−1+3)'},
        ]),
        '(8 ÷ 2 − 1 + 3)',
      );
      expect(
        typed([
          {'type': 'common', 'text': '2'},
          {'type': 'bracket', 'op': 'subtract', 'text': '−(3×'},
        ]),
        '2 − (3 ×',
      );
      expect(
        typed([
          {'type': 'bracket', 'text': '('},
        ]),
        '(',
      );
    });

    test('typedText writes each value under a function key after its key\'s '
        'name, after the operator that leads it, so [Length] 2 2 ft [Width] '
        '1 8 ft 8 in reads "Length 22ft Width 18ft 8in"; a bare number and a '
        'result keep their text alone', () {
      String typed(List<Map<String, Object?>> chips) => TapeChipCodec.typedText(
        jsonEncode({'schema_version': 1, 'chips': chips}),
      );

      expect(
        typed([
          {'type': 'fn_key', 'key': 'Length', 'text': '22ft'},
          {'type': 'fn_key', 'key': 'Width', 'text': '18ft 8in'},
        ]),
        'Length 22ft Width 18ft 8in',
      );
      expect(
        typed([
          {'type': 'fn_key', 'key': 'Length', 'text': '22ft'},
          {'type': 'fn_key', 'key': 'Width', 'op': 'multiply', 'text': '×18ft'},
          {'type': 'result', 'key': 'Calc', 'op': 'add', 'text': '+396ft²'},
          {'type': 'common', 'op': 'add', 'text': '+4'},
        ]),
        'Length 22ft × Width 18ft + 396ft² + 4',
      );
      expect(
        typed([
          {'type': 'fn_key', 'key': 'Width', 'op': 'add', 'text': '+'},
        ]),
        '+ Width',
      );
    });

    test('the version-1 wire format of a banked rectangle is pinned', () {
      const wire =
          '{"schema_version":1,"chips":['
          '{"type":"fn_key","key":"Length","op":null,'
          '"tokens":[{"n":"22","d":null,"unit":"foot","p":1,"m":null,"s":null,"t":null}],'
          '"exact":null,"lbs_per_ton":null,"wants_unit":true,"degrees":false,"active":false},'
          '{"type":"result","key":"Area","op":null,'
          '"value":{"dim":"area","value":242221056.0,"unit":"foot"}}]}';
      expect(TapeChipCodec.decode(wire), [
        length,
        const ResultChip(
          key: 'Area',
          value: Area(242221056, unit: Unit.foot),
        ),
      ]);
      expect(
        TapeChipCodec.encode([
          length,
          const ResultChip(
            key: 'Area',
            value: Area(242221056, unit: Unit.foot),
          ),
        ]),
        wire,
      );
    });

    test('after a tape saved before CA-1639 is opened, the strip does not '
        'offer its accepted sheet count again', () {
      const wire =
          '{"schema_version":1,"chips":['
          '{"type":"common","key":null,"op":null,'
          '"tokens":[{"n":"180","d":null,"unit":"foot","p":2,"m":null,"s":null,"t":null}],'
          '"exact":null,"lbs_per_ton":null,"wants_unit":true,"degrees":false,"active":false},'
          '{"type":"result","key":"Number of sheets","op":null,'
          '"value":{"dim":"scalar","value":5.625,"decimals":2,"pads":true}}]}';
      final stores = TradeStores(
        sheetSizes: [
          for (final height in [96, 108, 120])
            PieceSize(
              width: const Length(48 * 64, unit: Unit.inch),
              height: Length(height * 64, unit: Unit.inch),
            ),
        ],
      );
      final offers = const Arbiter()
          .arbitrate(Tape(chips: TapeChipCodec.decode(wire)), stores)
          .offers;

      expect(
        [for (final offer in offers) offer.value],
        const [Scalar(5, padsDecimals: true), Scalar(4.5, padsDecimals: true)],
      );
    });

    group('the decimals typed on the way', () {
      const volume = Volume(91.125, unit: Unit.yard);
      final typed = TypedDecimals(3, unit: Unit.yard);
      const spelled = EntryBuffer([
        Token(digits: '91.13', unit: Unit.foot, power: 3),
      ]);

      test('are kept with a result and with a converted number', () {
        final chips = [
          ValueChip(
            entry: spelled,
            exact: (
              value: const Volume(91.125),
              spelled: spelled,
              typed: typed,
              typedDegrees: null,
            ),
            isActive: false,
          ),
          ResultChip(key: Tape.calcKey, value: volume, typed: typed),
          ResultChip(
            key: Tape.calcKey,
            value: const Angle(40.125),
            typed: TypedDecimals(3),
          ),
          ResultChip(
            key: DeterministicRules.pitchDegreesKey,
            value: const Angle(30.125),
            typed: TypedDecimals(3, spelling: AngleSpelling.degrees),
          ),
        ];
        expect(TapeChipCodec.decode(TapeChipCodec.encode(chips)), chips);
      });

      test('are kept beside the text of an angle typed in degrees, so that it '
          'reads as it was typed after D:M:S and back', () {
        const inSeconds = EntryBuffer([
          Token(digits: '38', minutes: '30', seconds: '00'),
        ]);
        final chips = [
          ValueChip(
            key: 'Sine',
            entry: inSeconds,
            exact: (
              value: const Angle(
                38.5,
                spelling: AngleSpelling.degreesMinutesSeconds,
              ),
              spelled: inSeconds,
              typed: TypedDecimals(1),
              typedDegrees: const EntryBuffer([Token(digits: '38.5')]),
            ),
            keyWantsUnit: false,
            isActive: false,
          ),
        ];
        final read = TapeChipCodec.decode(TapeChipCodec.encode(chips));
        expect(read, chips);
        expect(
          (read.single as ValueChip).typedDegrees,
          const EntryBuffer([Token(digits: '38.5')]),
        );
      });

      test(
        'are written as the count and the first unit or spelling, and not at all when '
        'there are none',
        () {
          Object? typedOf(TypedDecimals typed) =>
              (jsonDecode(
                        TapeChipCodec.encode([
                          ResultChip(key: 'Calc', value: volume, typed: typed),
                        ]),
                      )['chips']
                      as List)
                  .cast<Map<String, Object?>>()
                  .single['typed'];

          expect(typedOf(typed), {'count': 3, 'unit': 'yard'});
          expect(typedOf(TypedDecimals(3)), {'count': 3});
          expect(typedOf(TypedDecimals(3, spelling: AngleSpelling.grade)), {
            'count': 3,
            'spelling': 'grade',
          });
          expect(typedOf(TypedDecimals.none), isNull);
        },
      );

      test('are none for a tape saved before they were kept', () {
        const wire =
            '{"schema_version":1,"chips":['
            '{"type":"result","key":"Calc","op":null,'
            '"value":{"dim":"scalar","value":5.625,"decimals":2,"pads":true}}]}';
        expect(TapeChipCodec.decode(wire).single.typed, TypedDecimals.none);
      });

      test('cannot be fewer than none, or anything but a count, a unit and '
          'a spelling', () {
        for (final (typed, where) in [
          ('{"count":-1}', 'chips[0].typed.count'),
          ('{"count":"3"}', 'chips[0].typed.count'),
          ('{"count":3,"unit":"league"}', 'chips[0].typed.unit'),
          ('{"count":3,"spelling":"slope"}', 'chips[0].typed.spelling'),
          ('3', 'chips[0].typed'),
        ]) {
          expect(
            () => TapeChipCodec.decode(
              '{"schema_version":1,"chips":['
              '{"type":"result","key":"Calc","op":null,'
              '"value":{"dim":"scalar","value":5.625,"decimals":2,'
              '"pads":true},"typed":$typed}]}',
            ),
            throwsA(
              isA<FormatException>().having(
                (e) => e.message,
                'message',
                'Unreadable tape: $where',
              ),
            ),
            reason: typed,
          );
        }
      });
    });

    test('a tape of another schema version, or no JSON, is refused whole', () {
      for (final json in [
        '{"schema_version":2,"chips":[]}',
        '{"schema_version":0,"chips":[]}',
        '{"schema_version":-1,"chips":[]}',
        '{"schema_version":"1","chips":[]}',
        '{"chips":[]}',
        '{"schema_version":1}',
        '[]',
        'not json',
        '',
      ]) {
        expect(
          () => TapeChipCodec.decode(json),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              startsWith('Unreadable tape'),
            ),
          ),
          reason: json,
        );
      }
    });

    test('a chip that cannot be read names where it sits, as a format '
        'error', () {
      final cases = <String, Object?>{
        'chips': 'none',
        'chips[0]': [7],
        'chips[0].type': [
          {'type': 'rune'},
        ],
        'chips[0].tokens': [
          {
            'type': 'common',
            'wants_unit': true,
            'degrees': false,
            'active': true,
          },
        ],
        'chips[0].wants_unit': [
          {'type': 'common', 'tokens': [], 'degrees': false, 'active': true},
        ],
        'chips[0].op': [
          {
            'type': 'common',
            'op': 'plus',
            'tokens': [],
            'wants_unit': true,
            'degrees': false,
            'active': true,
          },
        ],
        'chips[0].lbs_per_ton': [
          {
            'type': 'common',
            'tokens': [],
            'lbs_per_ton': '2000',
            'wants_unit': true,
            'degrees': false,
            'active': true,
          },
        ],
        'chips[0].exact.value': [
          {
            'type': 'common',
            'tokens': [],
            'exact': {'tokens': []},
            'wants_unit': true,
            'degrees': false,
            'active': true,
          },
        ],
        'chips[0].key': [
          {
            'type': 'result',
            'value': {'dim': 'scalar', 'value': 1, 'pads': false},
          },
        ],
        'chips[0].value': [
          {'type': 'result', 'key': 'Calc', 'value': 1},
        ],
        'chips[0].inner': [
          {'type': 'bracket', 'open': true},
        ],
        'chips[0].inner[0].type': [
          {
            'type': 'bracket',
            'inner': [
              {'type': 'rune'},
            ],
            'open': true,
          },
        ],
        'chips[0].original': [
          {'type': 'bracket', 'inner': [], 'open': false, 'original': {}},
        ],
        'chips[0].error': [
          {'type': 'error', 'error': 'overflow'},
        ],
      };
      for (final MapEntry(key: where, value: chips) in cases.entries) {
        final json = jsonEncode({'schema_version': 1, 'chips': chips});
        expect(
          () => TapeChipCodec.decode(json),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'Unreadable tape: $where',
            ),
          ),
          reason: where,
        );
      }
    });

    test('a tape saved and restored goes on to the same answers as one that '
        'was never saved', () {
      Tape changed(TapeOutcome outcome) {
        if (outcome case TapeChanged(:final tape)) return tape;
        throw StateError('expected the tape to change, got $outcome');
      }

      Tape press(Tape tape, String keys) => keys
          .split(' ')
          .fold(
            tape,
            (tape, key) => changed(switch (key) {
              'm' => tape.pressUnit(Unit.metre),
              '×' => tape.pressOperator(Operator.multiply),
              '−' => tape.pressOperator(Operator.subtract),
              '+' => tape.pressOperator(Operator.add),
              '=' => tape.pressEquals(),
              'SIN' => tape.pressTrigKey(TrigFunction.sine),
              _ => tape.typeDigit(key),
            }),
          );
      const formatter = QuantityFormatter();
      String lastResult(Tape tape) =>
          formatter.format((tape.chips.last as ResultChip).value);

      const limit = '1 9 9 9 9 9 9 9';
      const tiny = '. 0 0 0 0 0 0 0 1';
      for (final (before, after, answer) in [
        ('$limit + . 0 0 0 0 0 1 =', '− $limit =', '0.000001'),
        ('$limit m m + $tiny m m =', '− $limit m m =', 'Under 0.0001m²'),
        ('1 0 m × SIN 3 7 =', '− 6 . 0 1 8 1 5 0 2 3 1 5 2 0 5 m =', '0m'),
        ('. 1 2 3 4 5 6 7 8 9 0 1 2 3 4', '5 + 0 =', '0.12'),
      ]) {
        final tape = press(const Tape(), before);
        final restored = Tape(
          chips: TapeChipCodec.decode(TapeChipCodec.encode(tape.chips)),
        );
        expect(lastResult(press(tape, after)), answer, reason: before);
        expect(lastResult(press(restored, after)), answer, reason: before);
      }
    });
  });
}
