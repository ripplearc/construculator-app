import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CalculatorLabelFormatter.sizeRowSpoken', () {
    CalculatorSizeRow rowOf(String width, String height, Unit sideUnit) =>
        CalculatorSizeRow(
          id: 'sheet',
          sizeText: '',
          countText: '',
          count: const TradeCount(
            trade: Trade.drywall,
            area: Area(1),
            size: PieceSize(
              width: Length(3072, unit: Unit.inch),
              height: Length(6144, unit: Unit.inch),
            ),
          ),
          editorFields: const [],
          widthNumber: width,
          heightNumber: height,
          sideUnit: sideUnit,
        );

    test('a side is said with its unit spelled out, singular for exactly '
        'one: 1 inch by 96 inches, 1.5 inches, and under Metric 1 '
        'millimeter by 2400 millimeters (row 633)', () {
      final labels = CalculatorLabelFormatter(AppLocalizationsEn());

      expect(
        labels.sizeRowSpoken(rowOf('1', '96', Unit.inch)),
        '1 inch by 96 inches',
      );
      expect(
        labels.sizeRowSpoken(rowOf('1.5', '48', Unit.inch)),
        '1.5 inches by 48 inches',
      );
      expect(
        labels.sizeRowSpoken(rowOf('1', '2400', Unit.millimetre)),
        '1 millimeter by 2400 millimeters',
      );
    });
  });
}
