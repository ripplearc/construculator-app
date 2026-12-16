import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/presentation/widgets/unfinished_cost_line_row.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/cost_line_test_items.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));
  var taps = 0;

  setUp(() => taps = 0);

  Future<void> pumpRow(WidgetTester tester, UnfinishedCostLine line) =>
      tester.pumpWidget(
        MaterialApp(
          theme: CoreTheme.light(),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: UnfinishedCostLineRow(line: line, onTap: () => taps++),
          ),
        ),
      );

  String metaText(WidgetTester tester) => tester
      .widget<Text>(find.byKey(UnfinishedCostLineRow.metaKey))
      .textSpan!
      .toPlainText();

  testWidgets('a new line reads 1 unfinished line and Not added', (
    tester,
  ) async {
    await pumpRow(tester, unfinishedLine());

    expect(find.text(l10n.unfinishedLineTitle), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(UnfinishedCostLineRow.noteKey)).data,
      l10n.unfinishedLineNotAdded,
    );
    expect(find.text(l10n.unfinishedChangeTitle), findsNothing);
  });

  testWidgets('a change to a saved line reads 1 unfinished change and Not '
      'saved', (tester) async {
    await pumpRow(tester, unfinishedLine(costItemId: 'm1'));

    expect(find.text(l10n.unfinishedChangeTitle), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(UnfinishedCostLineRow.noteKey)).data,
      l10n.unfinishedChangeNotSaved,
    );
    expect(find.text(l10n.unfinishedLineTitle), findsNothing);
  });

  testWidgets('repeats what was typed, then asks to tap to finish it', (
    tester,
  ) async {
    await pumpRow(tester, unfinishedLine());

    expect(
      metaText(tester),
      r'Interior paint · 3 gal · $52.00/gal · 10% waste. Tap to finish it.',
    );
  });

  testWidgets('says New material when no name was typed', (tester) async {
    await pumpRow(tester, unfinishedLine(name: ''));

    expect(metaText(tester), startsWith(l10n.unfinishedLineNewMaterial));
  });

  testWidgets('shows no amount: the typed rate is its only price', (
    tester,
  ) async {
    await pumpRow(tester, unfinishedLine());

    expect(find.textContaining(r'$', findRichText: true), findsOneWidget);
    expect(metaText(tester), contains(r'$52.00/gal'));
  });

  testWidgets('reports a tap anywhere on the row', (tester) async {
    await pumpRow(tester, unfinishedLine());

    await tester.tap(find.text(l10n.unfinishedLineTitle));
    await tester.tap(find.byKey(UnfinishedCostLineRow.noteKey));

    expect(taps, 2);
  });
}
