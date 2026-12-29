import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../utils/screenshot/font_loader.dart';

void main() {
  setUpAll(loadAppFontsAll);

  group('the messages that name the bracket key', () {
    final labels = CalculatorLabelFormatter(AppLocalizationsEn());
    final messages = [
      labels.toastBody(const CalculatorEditingGroupToast()),
      labels.toastBody(const CalculatorFinishTheEditToast()),
      for (final operator in ['+', '−', '×', '÷'])
        labels.toastBody(
          CalculatorBracketNeedsANumberToast(operator: operator),
        ),
    ];

    test('the bracket key never breaks over two lines, at widths from 120 to '
        '400 dp and text sizes from 1.0 to 3.0', () {
      final style = CoreTheme.light().coreTypography.bodyLargeSemiBold.copyWith(
        fontFamily: 'Roboto',
      );
      for (final message in messages) {
        final opening = message.indexOf('(');
        final closing = message.indexOf(')');
        for (final textScale in [1.0, 1.3, 2.0, 3.0]) {
          final painter = TextPainter(
            text: TextSpan(text: message, style: style),
            textDirection: TextDirection.ltr,
            textScaler: TextScaler.linear(textScale),
          );
          double topOf(int offset) => painter
              .getBoxesForSelection(
                TextSelection(baseOffset: offset, extentOffset: offset + 1),
              )
              .single
              .top;
          for (var width = 120.0; width <= 400; width++) {
            painter.layout(maxWidth: width);
            expect(
              topOf(closing),
              topOf(opening),
              reason: '"$message" at $width dp and text size $textScale',
            );
          }
          painter.dispose();
        }
      }
    });

    test('the bracket key is written with a no-break space in the three '
        'messages', () {
      for (final message in messages) {
        expect(message, contains('(\u00a0)'));
        expect(message, isNot(contains('( )')));
      }
    });
  });
}
