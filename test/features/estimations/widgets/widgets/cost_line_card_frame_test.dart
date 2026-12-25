import 'package:construculator/features/estimation/presentation/widgets/cost_line_card_frame.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

void main() {
  var taps = 0;

  setUp(() => taps = 0);

  Future<void> pumpFrame(
    WidgetTester tester, {
    required bool isHighlighted,
    bool isDashed = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CostLineCardFrame(
            key: const Key('line_frame'),
            isHighlighted: isHighlighted,
            isDashed: isDashed,
            onTap: () => taps++,
            child: const Text('Interior paint · ProClassic'),
          ),
        ),
      ),
    );
  }

  Iterable<Decoration> decorations(WidgetTester tester) => tester
      .widgetList<DecoratedBox>(
        find.descendant(
          of: find.byKey(const Key('line_frame')),
          matching: find.byType(DecoratedBox),
        ),
      )
      .map((box) => box.decoration);

  BoxDecoration decoration(WidgetTester tester) =>
      decorations(tester).whereType<BoxDecoration>().single;

  testWidgets('draws a blue border and blue fill when highlighted', (
    tester,
  ) async {
    await pumpFrame(tester, isHighlighted: true);
    final colors = AppColorsExtension.of(
      tester.element(find.byKey(const Key('line_frame'))),
    );

    final box = decoration(tester);
    expect(box.color, colors.backgroundBlueLight);
    expect((box.border! as Border).top.color, colors.tabsHighlight);
  });

  testWidgets('draws a grey border and a white fill otherwise', (tester) async {
    await pumpFrame(tester, isHighlighted: false);
    final colors = AppColorsExtension.of(
      tester.element(find.byKey(const Key('line_frame'))),
    );

    final box = decoration(tester);
    expect(box.color, colors.pageBackground);
    expect((box.border! as Border).top.color, colors.lineLight);
  });

  for (final isHighlighted in [true, false]) {
    testWidgets(
      'draws the library card shadow when '
      '${isHighlighted ? 'highlighted' : 'not highlighted'}',
      (tester) async {
        await pumpFrame(tester, isHighlighted: isHighlighted);

        expect(decoration(tester).boxShadow, CoreShadows.small);
      },
    );
  }

  testWidgets('keeps the same corners and padding when highlighted', (
    tester,
  ) async {
    await pumpFrame(tester, isHighlighted: false);
    final plain = decoration(tester).borderRadius;
    final plainSize = tester.getSize(find.byKey(const Key('line_frame')));

    await pumpFrame(tester, isHighlighted: true);

    expect(decoration(tester).borderRadius, plain);
    expect(tester.getSize(find.byKey(const Key('line_frame'))), plainSize);
  });

  testWidgets('adds no shadow of its own and no animation when highlighted', (
    tester,
  ) async {
    await pumpFrame(tester, isHighlighted: true);
    final highlighted = decoration(tester).boxShadow;
    expect(find.byType(AnimatedContainer), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);

    await pumpFrame(tester, isHighlighted: false);
    expect(highlighted, decoration(tester).boxShadow);
  });

  testWidgets('reports a tap on the line', (tester) async {
    await pumpFrame(tester, isHighlighted: true);

    await tester.tap(find.text('Interior paint · ProClassic'));

    expect(taps, 1);
  });

  testWidgets('draws a dashed mid grey border and no solid one when dashed', (
    tester,
  ) async {
    await pumpFrame(tester, isHighlighted: false, isDashed: true);
    final colors = AppColorsExtension.of(
      tester.element(find.byKey(const Key('line_frame'))),
    );

    expect(decoration(tester).border, isNull);
    expect(
      decorations(tester).whereType<CoreDashedBorderDecoration>().single,
      CoreDashedBorderDecoration(
        color: colors.lineMid,
        strokeWidth: 1,
        radius: 14,
        dashLength: 3,
        gapLength: 2,
      ),
    );
  });

  testWidgets('draws no dashes when not dashed', (tester) async {
    await pumpFrame(tester, isHighlighted: false);

    expect(
      decorations(tester).whereType<CoreDashedBorderDecoration>(),
      isEmpty,
    );
  });

  testWidgets('keeps the same size, fill and shadow when dashed', (
    tester,
  ) async {
    await pumpFrame(tester, isHighlighted: false);
    final plain = decoration(tester);
    final plainSize = tester.getSize(find.byKey(const Key('line_frame')));

    await pumpFrame(tester, isHighlighted: false, isDashed: true);

    final dashed = decoration(tester);
    expect(dashed.color, plain.color);
    expect(dashed.boxShadow, plain.boxShadow);
    expect(dashed.borderRadius, plain.borderRadius);
    expect(tester.getSize(find.byKey(const Key('line_frame'))), plainSize);
  });
}
