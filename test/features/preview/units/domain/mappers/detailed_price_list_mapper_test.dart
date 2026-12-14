import 'package:construculator/features/preview/domain/calculators/markup_charge_calculator.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_price_list_entity.dart';
import 'package:construculator/features/preview/domain/mappers/detailed_price_list_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/summary_price_list_mapper.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:flutter_test/flutter_test.dart';

const _flooring = MarkupLine(
  id: 'flooring',
  category: MarkupCategory.material,
  quantity: 410.67,
  unitPriceCents: 250,
  name: 'Flooring — floor area',
  quantityUnit: 'ft²',
);
const _paint = MarkupLine(
  id: 'paint',
  category: MarkupCategory.material,
  quantity: 3.3,
  printedQuantity: 3,
  unitPriceCents: 5200,
  name: 'Interior paint · ProClassic',
  quantityUnit: 'gal',
);
const _drywall = MarkupLine(
  id: 'drywall',
  category: MarkupCategory.material,
  quantity: 14.575,
  printedQuantity: 13.25,
  unitPriceCents: 1450,
  name: 'Drywall sheets ½"',
  quantityUnit: 'sheets',
);
const _seamTape = MarkupLine(
  id: 'seamTape',
  category: MarkupCategory.material,
  quantity: 3,
  unitPriceCents: 900,
  name: '3" Seam Tape',
  quantityUnit: 'rolls',
);
const _hangAndFinish = MarkupLine(
  id: 'hangAndFinish',
  category: MarkupCategory.labor,
  quantity: 16,
  unitPriceCents: 5200,
  name: 'Hang & finish',
  quantityUnit: 'h',
  rateUnit: 'h',
);
const _closetShelving = MarkupLine(
  id: 'closetShelving',
  category: MarkupCategory.labor,
  quantity: 10,
  unitPriceCents: 7250,
  name: 'Closet shelving',
  quantityUnit: 'h',
  rateUnit: 'h',
);
const _excavator = MarkupLine(
  id: 'excavator',
  category: MarkupCategory.equipment,
  quantity: 4,
  unitPriceCents: 14500,
  name: 'Mini excavator',
  quantityUnit: 'days',
  rateUnit: 'day',
);
const _delivery = MarkupLine(
  id: 'excavator-delivery',
  category: MarkupCategory.equipment,
  quantity: 1,
  unitPriceCents: 8500,
  name: 'Delivery',
  deliveryOfLineId: 'excavator',
);
const _estimate = [
  _flooring,
  _paint,
  _drywall,
  _seamTape,
  _hangAndFinish,
  _closetShelving,
  _excavator,
  _delivery,
];

MarkupValue _percent(double rate) =>
    MarkupValue(type: MarkupValueType.percentage, value: rate);

MarkupValue _dollars(double amount) =>
    MarkupValue(type: MarkupValueType.amount, value: amount);

MarkupConfiguration _overall(MarkupValue value) =>
    MarkupConfiguration(overallType: MarkupType.overall, overallValue: value);

PreviewPriceList _map(
  MarkupConfiguration configuration, {
  required bool showMarkup,
  List<MarkupLine> lines = _estimate,
}) => const DetailedPriceListMapper(SummaryPriceListMapper()).map(
  charge: const MarkupChargeCalculator().calculate(
    lines: lines,
    configuration: configuration,
  ),
  lines: lines,
  configuration: configuration,
  showMarkup: showMarkup,
);

PreviewPriceRow _row(PreviewPriceList list, MarkupCategory category) =>
    list.rows.firstWhere((row) => row.category == category);

PreviewPriceLine _line(PreviewPriceList list, String id) =>
    list.rows.expand((row) => row.lines).firstWhere((line) => line.id == id);

void main() {
  group('markup as its own line', () {
    final list = _map(_overall(_percent(15)), showMarkup: true);

    test('every line keeps its cost, and the bands read the category cost', () {
      expect(_row(list, MarkupCategory.material).amountCents, 143662);
      expect(_line(list, 'flooring').amountCents, 102668);
      expect(_line(list, 'paint').amountCents, 17160);
      expect(_line(list, 'drywall').amountCents, 21134);
      expect(_line(list, 'seamTape').amountCents, 2700);
    });

    test(
      'a Materials line prints its quantity without waste, and no price',
      () {
        expect(_line(list, 'drywall').quantity, 13.25);
        expect(_line(list, 'drywall').quantityUnit, 'sheets');
        expect(_line(list, 'drywall').unitPriceCents, isNull);
        expect(_line(list, 'paint').quantity, 3);
        expect(_line(list, 'flooring').quantity, 410.67);
      },
    );

    test('a Labor line prints its own unit price', () {
      expect(_line(list, 'hangAndFinish').unitPriceCents, 5200);
      expect(_line(list, 'hangAndFinish').rateUnit, 'h');
      expect(_line(list, 'hangAndFinish').amountCents, 83200);
    });

    test('a delivery fee prints in the same line as its equipment', () {
      final excavator = _line(list, 'excavator');

      expect(excavator.unitPriceCents, 14500);
      expect(excavator.deliveryFeeCents, 8500);
      expect(excavator.amountCents, 66500);
      expect(excavator.rateUnit, 'day');
    });

    test('the delivery fee has no line of its own', () {
      expect(
        _row(list, MarkupCategory.equipment).lines.map((line) => line.id),
        ['excavator'],
      );
    });

    test('the Subtotal, the Markup row and the Total follow', () {
      expect(list.subtotalCents, 365862);
      expect(list.markup?.amountCents, 55096);
      expect(list.markup?.ratePercent, 15);
      expect(list.totalCents, 420958);
    });
  });

  group('a percentage markup in the prices', () {
    final list = _map(_overall(_percent(15)), showMarkup: false);

    test('the category bands read Materials, Labor and Equipment totals', () {
      expect(_row(list, MarkupCategory.material).amountCents, 165423);
      expect(_row(list, MarkupCategory.labor).amountCents, 179060);
      expect(_row(list, MarkupCategory.equipment).amountCents, 76475);
    });

    test('a Labor line prints its new unit price and amount', () {
      expect(_line(list, 'hangAndFinish').unitPriceCents, 5980);
      expect(_line(list, 'hangAndFinish').amountCents, 95680);
    });

    test('a Materials line carries its markup and prints no unit price', () {
      expect(_line(list, 'flooring').amountCents, 118273);
      expect(_line(list, 'flooring').unitPriceCents, isNull);
      expect(_line(list, 'flooring').quantity, 410.67);
    });

    test(
      'the delivery fee is marked up and prints with the new unit price',
      () {
        final excavator = _line(list, 'excavator');

        expect(excavator.unitPriceCents, 16675);
        expect(excavator.deliveryFeeCents, 9775);
        expect(excavator.amountCents, 76475);
      },
    );

    test('there is no Subtotal and no Markup row', () {
      expect(list.subtotalCents, isNull);
      expect(list.markup, isNull);
      expect(list.totalCents, 420958);
    });
  });

  group('a dollar markup in the prices', () {
    final list = _map(_overall(_dollars(500)), showMarkup: false);

    test('the lines carry their share of the amount', () {
      expect(_line(list, 'flooring').amountCents, 116699);
      expect(_line(list, 'hangAndFinish').amountCents, 94571);
      expect(_line(list, 'closetShelving').amountCents, 82408);
    });

    test('Labor and Equipment print the quantity alone', () {
      expect(_line(list, 'hangAndFinish').unitPriceCents, isNull);
      expect(_line(list, 'excavator').unitPriceCents, isNull);
    });

    test(
      'the delivery fee does not print, but its amount stays in the line',
      () {
        final excavator = _line(list, 'excavator');

        expect(excavator.deliveryFeeCents, isNull);
        expect(
          excavator.amountCents,
          _row(list, MarkupCategory.equipment).amountCents,
        );
      },
    );

    test('the Total is the cost plus exactly the amount', () {
      expect(list.totalCents, 415862);
    });
  });

  group('a dollar markup as its own line', () {
    final list = _map(_overall(_dollars(500)), showMarkup: true);

    test('every line keeps its cost and the Markup row prints no rate', () {
      expect(_line(list, 'flooring').amountCents, 102668);
      expect(_line(list, 'hangAndFinish').unitPriceCents, 5200);
      expect(list.subtotalCents, 365862);
      expect(list.markup?.ratePercent, isNull);
      expect(list.markup?.amountCents, 50000);
      expect(list.totalCents, 415862);
    });
  });

  group('a flat amount on one category, in the prices', () {
    final list = _map(
      MarkupConfiguration(
        overallType: MarkupType.granular,
        overallValue: _percent(0),
        materialValue: _percent(20),
        laborValue: _dollars(200),
        equipmentValue: _percent(10),
      ),
      showMarkup: false,
    );

    test('Labor lines print the new unit price, rounded to the cent', () {
      expect(_line(list, 'hangAndFinish').unitPriceCents, 5868);
      expect(_line(list, 'hangAndFinish').amountCents, 93888);
      expect(_line(list, 'closetShelving').unitPriceCents, 8181);
      expect(_line(list, 'closetShelving').amountCents, 81810);
    });

    test('a Materials line prints no unit price', () {
      expect(_line(list, 'flooring').unitPriceCents, isNull);
      expect(_line(list, 'flooring').amountCents, 123201);
    });
  });

  group('0%', () {
    test('has no Subtotal and no Markup row, and the Total is the cost', () {
      final list = _map(_overall(_percent(0)), showMarkup: true);

      expect(list.subtotalCents, isNull);
      expect(list.markup, isNull);
      expect(list.totalCents, 365862);
      expect(_line(list, 'hangAndFinish').unitPriceCents, 5200);
      expect(_line(list, 'hangAndFinish').amountCents, 83200);
    });
  });

  group('rows and order', () {
    test('an empty category is hidden', () {
      final list = _map(
        _overall(_percent(15)),
        showMarkup: false,
        lines: [_flooring, _excavator],
      );

      expect(list.rows.map((row) => row.category), [
        MarkupCategory.material,
        MarkupCategory.equipment,
      ]);
    });

    test('categories keep their order whatever the order of the lines', () {
      final list = _map(
        _overall(_percent(15)),
        showMarkup: false,
        lines: [_excavator, _hangAndFinish, _flooring],
      );

      expect(list.rows.map((row) => row.category), MarkupCategory.values);
    });

    test('the lines of a category keep the order they were created in', () {
      final list = _map(
        _overall(_percent(15)),
        showMarkup: false,
        lines: [_seamTape, _flooring, _paint],
      );

      expect(_row(list, MarkupCategory.material).lines.map((line) => line.id), [
        'seamTape',
        'flooring',
        'paint',
      ]);
    });

    test('an estimate with no lines has no rows', () {
      final list = _map(_overall(_percent(15)), showMarkup: false, lines: []);

      expect(list.rows, isEmpty);
      expect(list.totalCents, 0);
    });
  });

  group('a delivery fee that cannot fold into a line', () {
    test('one with no matching line prints as a line of its own', () {
      const orphan = MarkupLine(
        id: 'orphan',
        category: MarkupCategory.equipment,
        quantity: 1,
        unitPriceCents: 8500,
        name: 'Delivery',
        deliveryOfLineId: 'gone',
      );

      final list = _map(
        _overall(_percent(0)),
        showMarkup: false,
        lines: [_excavator, orphan],
      );

      expect(
        _row(list, MarkupCategory.equipment).lines.map((line) => line.id),
        ['excavator', 'orphan'],
      );
      expect(_line(list, 'excavator').deliveryFeeCents, isNull);
    });

    test(
      'one in another category than its line prints as a line of its own',
      () {
        const misplaced = MarkupLine(
          id: 'misplaced',
          category: MarkupCategory.labor,
          quantity: 1,
          unitPriceCents: 8500,
          name: 'Delivery',
          deliveryOfLineId: 'excavator',
        );

        final list = _map(
          _overall(_percent(0)),
          showMarkup: false,
          lines: [_excavator, misplaced],
        );

        expect(_row(list, MarkupCategory.labor).lines.single.id, 'misplaced');
        expect(_line(list, 'excavator').deliveryFeeCents, isNull);
      },
    );

    test('a second fee for the same line prints as a line of its own', () {
      const second = MarkupLine(
        id: 'second-fee',
        category: MarkupCategory.equipment,
        quantity: 1,
        unitPriceCents: 1000,
        name: 'Fuel',
        deliveryOfLineId: 'excavator',
      );

      final list = _map(
        _overall(_percent(0)),
        showMarkup: false,
        lines: [_excavator, _delivery, second],
      );

      expect(
        _row(list, MarkupCategory.equipment).lines.map((line) => line.id),
        ['excavator', 'second-fee'],
      );
    });
  });

  group('odd lines never lose money from the lines', () {
    int sumOf(PreviewPriceList list, MarkupCategory category) => _row(
      list,
      category,
    ).lines.fold(0, (sum, line) => sum + line.amountCents);

    test('a fee on a Materials line prints as a line of its own', () {
      const fee = MarkupLine(
        id: 'flooring-fee',
        category: MarkupCategory.material,
        quantity: 1,
        unitPriceCents: 1000,
        name: 'Delivery',
        deliveryOfLineId: 'flooring',
      );

      final list = _map(
        _overall(_percent(15)),
        showMarkup: false,
        lines: [_flooring, fee],
      );

      expect(_row(list, MarkupCategory.material).lines.map((line) => line.id), [
        'flooring',
        'flooring-fee',
      ]);
      expect(
        sumOf(list, MarkupCategory.material),
        _row(list, MarkupCategory.material).amountCents,
      );
    });

    test('a fee that points at itself prints as a line of its own', () {
      const selfFee = MarkupLine(
        id: 'self',
        category: MarkupCategory.equipment,
        quantity: 1,
        unitPriceCents: 700,
        name: 'Fee',
        deliveryOfLineId: 'self',
      );

      final list = _map(
        _overall(_percent(0)),
        showMarkup: false,
        lines: [_excavator, selfFee],
      );

      expect(
        _row(list, MarkupCategory.equipment).lines.map((line) => line.id),
        ['excavator', 'self'],
      );
      expect(
        sumOf(list, MarkupCategory.equipment),
        _row(list, MarkupCategory.equipment).amountCents,
      );
    });

    test('a fee that points at another fee prints as a line of its own', () {
      const chained = MarkupLine(
        id: 'chained',
        category: MarkupCategory.equipment,
        quantity: 1,
        unitPriceCents: 700,
        name: 'Fee on a fee',
        deliveryOfLineId: 'excavator-delivery',
      );

      final list = _map(
        _overall(_percent(0)),
        showMarkup: false,
        lines: [_excavator, _delivery, chained],
      );

      expect(
        _row(list, MarkupCategory.equipment).lines.map((line) => line.id),
        ['excavator', 'chained'],
      );
      expect(
        sumOf(list, MarkupCategory.equipment),
        _row(list, MarkupCategory.equipment).amountCents,
      );
    });

    test('two lines with one id each keep their own name and amount', () {
      const first = MarkupLine(
        id: 'same',
        category: MarkupCategory.labor,
        quantity: 1,
        unitPriceCents: 1000,
        name: 'First',
        quantityUnit: 'h',
        rateUnit: 'h',
      );
      const second = MarkupLine(
        id: 'same',
        category: MarkupCategory.labor,
        quantity: 2,
        unitPriceCents: 3000,
        name: 'Second',
        quantityUnit: 'h',
        rateUnit: 'h',
      );

      final list = _map(
        _overall(_percent(10)),
        showMarkup: false,
        lines: [first, second],
      );

      final lines = _row(list, MarkupCategory.labor).lines;
      expect(lines.map((line) => line.name), ['First', 'Second']);
      expect(lines.map((line) => line.amountCents), [1100, 6600]);
    });

    test('a line with quantity 0 prints with no amount', () {
      const free = MarkupLine(
        id: 'free',
        category: MarkupCategory.labor,
        quantity: 0,
        unitPriceCents: 5200,
        name: 'Free',
        quantityUnit: 'h',
        rateUnit: 'h',
      );

      final list = _map(
        _overall(_percent(15)),
        showMarkup: false,
        lines: [free],
      );

      expect(_line(list, 'free').amountCents, 0);
      expect(_line(list, 'free').quantity, 0);
    });
  });

  group('a delivery fee', () {
    test('listed before its equipment still folds into it', () {
      final list = _map(
        _overall(_percent(0)),
        showMarkup: false,
        lines: [_delivery, _excavator],
      );

      expect(
        _row(list, MarkupCategory.equipment).lines.map((line) => line.id),
        ['excavator'],
      );
      expect(_line(list, 'excavator').deliveryFeeCents, 8500);
    });

    test('of 0 prints no delivery part', () {
      const freeDelivery = MarkupLine(
        id: 'free-delivery',
        category: MarkupCategory.equipment,
        quantity: 1,
        unitPriceCents: 0,
        name: 'Delivery',
        deliveryOfLineId: 'excavator',
      );

      final list = _map(
        _overall(_percent(0)),
        showMarkup: false,
        lines: [_excavator, freeDelivery],
      );

      expect(_line(list, 'excavator').deliveryFeeCents, isNull);
      expect(_line(list, 'excavator').amountCents, 58000);
    });

    test(
      'with a flat amount on Equipment keeps the lines adding up to the band',
      () {
        final list = _map(
          MarkupConfiguration(
            overallType: MarkupType.granular,
            overallValue: _percent(0),
            equipmentValue: _dollars(200),
          ),
          showMarkup: false,
        );
        final excavator = _line(list, 'excavator');

        expect(
          excavator.amountCents,
          _row(list, MarkupCategory.equipment).amountCents,
        );
        expect(excavator.amountCents, 86500);
        expect(excavator.unitPriceCents, 18861);
        expect(excavator.deliveryFeeCents, 11056);
      },
    );
  });

  group('a markup per category as its own line', () {
    test('every line keeps its cost', () {
      final list = _map(
        MarkupConfiguration(
          overallType: MarkupType.granular,
          overallValue: _percent(0),
          materialValue: _percent(20),
          laborValue: _dollars(200),
          equipmentValue: _percent(10),
        ),
        showMarkup: true,
      );

      expect(_line(list, 'flooring').amountCents, 102668);
      expect(_line(list, 'hangAndFinish').unitPriceCents, 5200);
      expect(_line(list, 'hangAndFinish').amountCents, 83200);
      expect(list.subtotalCents, 365862);
      expect(list.markup?.ratePercent, isNull);
      expect(list.markup?.amountCents, 55380);
    });
  });

  group('a charge that was not worked out from the lines', () {
    test('is refused instead of pairing the wrong amounts', () {
      const calculator = MarkupChargeCalculator();
      final charge = calculator.calculate(
        lines: [_flooring],
        configuration: _overall(_percent(15)),
      );

      expect(
        () => const DetailedPriceListMapper(SummaryPriceListMapper()).map(
          charge: charge,
          lines: [_flooring, _paint],
          configuration: _overall(_percent(15)),
          showMarkup: false,
        ),
        throwsAssertionError,
      );
    });
  });
}
