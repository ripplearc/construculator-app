import 'package:construculator/features/preview/presentation/widgets/markup_choice_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/screenshot/font_loader.dart';

void main() {
  const chipKey = Key('chip');
  final colors = createTestTheme().extension<AppColorsExtension>()!;

  setUpAll(loadAppFontsAll);

  Widget makeTestableWidget({
    required bool isSelected,
    String? detail,
    VoidCallback? onTap,
  }) => MaterialApp(
    theme: createTestTheme(),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 160,
          child: MarkupChoiceChip(
            key: chipKey,
            label: 'Materials',
            detail: detail,
            isSelected: isSelected,
            onTap: onTap ?? () {},
          ),
        ),
      ),
    ),
  );

  BoxDecoration decorationOf(WidgetTester tester) {
    final container = tester.widget<Container>(
      find.descendant(
        of: find.byKey(chipKey),
        matching: find.byType(Container),
      ),
    );
    return container.decoration! as BoxDecoration;
  }

  testWidgets('a selected chip has the blue fill and a 2 dp link outline', (
    tester,
  ) async {
    await tester.pumpWidget(makeTestableWidget(isSelected: true));

    final decoration = decorationOf(tester);
    expect(decoration.color, colors.chipBlue);
    expect(decoration.border, Border.all(color: colors.textLink, width: 2));
    expect(decoration.borderRadius, BorderRadius.circular(CoreSpacing.space7));
  });

  testWidgets(
    'an unselected chip is the page colour with a 1 dp grey outline',
    (tester) async {
      await tester.pumpWidget(makeTestableWidget(isSelected: false));

      final decoration = decorationOf(tester);
      expect(decoration.color, colors.pageBackground);
      expect(decoration.border, Border.all(color: colors.lineMid));
    },
  );

  testWidgets('a chip with a detail shows a regular name over a bold rate', (
    tester,
  ) async {
    await tester.pumpWidget(
      makeTestableWidget(isSelected: true, detail: '20%'),
    );

    final name = tester.widget<Text>(find.text('Materials')).style!;
    final rate = tester.widget<Text>(find.text('20%')).style!;
    expect(name.fontWeight, FontWeight.w400);
    expect(rate.fontWeight, FontWeight.w600);
    expect(rate.fontSize, greaterThan(name.fontSize!));
  });

  testWidgets('an unselected chip with no detail has a regular label', (
    tester,
  ) async {
    await tester.pumpWidget(makeTestableWidget(isSelected: false));

    expect(
      tester.widget<Text>(find.text('Materials')).style!.fontWeight,
      FontWeight.w400,
    );
  });

  testWidgets('a selected chip with no detail has a semibold label', (
    tester,
  ) async {
    await tester.pumpWidget(makeTestableWidget(isSelected: true));

    expect(
      tester.widget<Text>(find.text('Materials')).style!.fontWeight,
      FontWeight.w600,
    );
  });

  testWidgets('a pressed chip is filled with the mid grey', (tester) async {
    await tester.pumpWidget(makeTestableWidget(isSelected: true));

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(chipKey)),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(decorationOf(tester).color, colors.backgroundGrayMid);
    await gesture.up();
  });

  testWidgets('a chip takes keyboard focus and shows the focus ring', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      makeTestableWidget(isSelected: false, onTap: () => taps++),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    expect(
      decorationOf(tester).border,
      Border.all(color: colors.outlineFocus, width: 2),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(taps, 1);
  });
}
