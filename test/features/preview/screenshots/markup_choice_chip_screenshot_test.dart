import 'package:construculator/features/preview/presentation/widgets/markup_choice_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/screenshot/font_loader.dart';

void main() {
  const size = Size(360, 220);

  setUpAll(loadAppFontsAll);

  screenshotThemeGroups('MarkupChoiceChip Screenshot Tests', (theme, suffix) {
    testWidgets('selected, unselected and a category chip', (tester) async {
      const testName = 'markup_choice_chip_states';
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: MarkupChoiceChip(
                          label: '15%',
                          isSelected: true,
                          onTap: () {},
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: MarkupChoiceChip(
                          label: '20%',
                          isSelected: false,
                          onTap: () {},
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: MarkupChoiceChip(
                          label: 'Materials',
                          detail: '20%',
                          isSelected: true,
                          onTap: () {},
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/$testName/${size.width}x${size.height}/$testName$suffix.png',
        ),
      );
    });
  });
}
