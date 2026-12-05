import 'package:construculator/features/estimation/presentation/widgets/unfinished_cost_line_row.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/a11y/a11y_guidelines.dart';
import '../../helpers/cost_line_test_items.dart';

void main() {
  group('UnfinishedCostLineRow – accessibility', () {
    for (final (name, line) in [
      ('a new line', unfinishedLine()),
      ('a change to a saved line', unfinishedLine(costItemId: 'm1')),
    ]) {
      testWidgets('a11y: $name meets tap target, label and contrast '
          'guidelines in both themes', (tester) async {
        await setupA11yTest(tester);

        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          (theme) => MaterialApp(
            theme: theme,
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: UnfinishedCostLineRow(line: line, onTap: () {}),
            ),
          ),
          find.byKey(UnfinishedCostLineRow.rowKey),
        );
      });
    }
  });
}
