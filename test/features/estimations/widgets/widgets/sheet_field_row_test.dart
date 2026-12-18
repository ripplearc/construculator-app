import 'package:construculator/features/estimation/presentation/widgets/sheet_field_row.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

void main() {
  var taps = 0;

  setUp(() => taps = 0);

  Future<void> pumpRow(
    WidgetTester tester, {
    bool tappable = true,
    Widget? value,
    FocusNode? focusNode,
    ThemeData? theme,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? CoreTheme.light(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SheetFieldRow(
            key: const Key('row'),
            label: 'Quantity',
            onTap: tappable ? () => taps++ : null,
            focusNode: focusNode,
            child:
                value ??
                const SizedBox(
                  key: Key('value'),
                  height: 24,
                  width: 40,
                  child: Text('3'),
                ),
          ),
        ),
      ),
    );
  }

  testWidgets('shows the label above the value and a divider under both', (
    tester,
  ) async {
    await pumpRow(tester);

    final label = tester.getRect(find.text('Quantity'));
    final value = tester.getRect(find.byKey(const Key('value')));
    expect(label.bottom, lessThan(value.top));
    expect(find.byType(CoreDivider), findsOneWidget);
    expect(
      tester.getRect(find.byType(CoreDivider)).top,
      greaterThanOrEqualTo(value.bottom),
    );
  });

  testWidgets('is 65 dp tall like the storyboard field: label 12 dp from the '
      'top, 4 dp to the value, 8 dp to the divider, plus the divider', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        home: Scaffold(
          body: SheetFieldRow(
            key: const Key('row'),
            label: 'Quantity',
            child: const SizedBox(key: Key('value'), height: 24),
          ),
        ),
      ),
    );

    final row = tester.getRect(find.byKey(const Key('row')));
    final label = tester.getRect(find.text('Quantity'));
    final value = tester.getRect(find.byKey(const Key('value')));
    expect(label.top - row.top, 12);
    expect(value.top - label.bottom, 4);
    expect(row.height, 12 + 16 + 4 + 24 + 8 + 1);
  });

  testWidgets('draws the label in Body Small, as the storyboard field does', (
    tester,
  ) async {
    await pumpRow(tester);

    final label = tester.widget<Text>(find.text('Quantity'));
    final theme = CoreTheme.light().extension<AppTypographyExtension>()!;
    expect(label.style!.fontSize, theme.bodySmallRegular.fontSize);
    expect(label.style!.height, theme.bodySmallRegular.height);
  });

  testWidgets('reports a tap on the label, the empty space and the value', (
    tester,
  ) async {
    await pumpRow(tester);
    final row = tester.getRect(find.byKey(const Key('row')));

    await tester.tap(find.text('Quantity'));
    await tester.tapAt(Offset(row.right - 8, row.top + 30));
    await tester.tap(find.byKey(const Key('value')));

    expect(taps, 3);
  });

  testWidgets('gives a button inside the row the tap instead of the row', (
    tester,
  ) async {
    var buttonTaps = 0;
    await pumpRow(
      tester,
      value: TextButton(
        key: const Key('inner_button'),
        onPressed: () => buttonTaps++,
        child: const Text('Liters'),
      ),
    );

    await tester.tap(find.byKey(const Key('inner_button')));

    expect(buttonTaps, 1);
    expect(taps, 0);
  });

  testWidgets('insets the divider and the label 20 dp from the edges, as the '
      'storyboard form does', (tester) async {
    await pumpRow(tester);

    final row = tester.getRect(find.byKey(const Key('row')));
    final divider = tester.getRect(
      find.descendant(
        of: find.byType(CoreDivider),
        matching: find.byType(DecoratedBox),
      ),
    );
    expect(divider.left - row.left, 20);
    expect(row.right - divider.right, 20);
    expect(tester.getRect(find.text('Quantity')).left - row.left, 20);
  });

  testWidgets('draws the rule in the outline colour of the storyboard', (
    tester,
  ) async {
    await pumpRow(tester);

    expect(
      tester.widget<CoreDivider>(find.byType(CoreDivider)).color,
      CoreTheme.light().coreColors.lineDarkOutline,
    );
  });

  testWidgets('is announced once, by the value, with no extra stop for the '
      'row', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpRow(
      tester,
      value: Semantics(
        label: 'Quantity',
        child: SizedBox(key: Key('value'), height: 24, width: 40),
      ),
    );

    expect(find.bySemanticsLabel('Quantity'), findsOneWidget);
    expect(
      tester.getSemantics(find.byKey(const Key('value'))),
      matchesSemantics(label: 'Quantity'),
    );
    handle.dispose();
  });

  testWidgets('does nothing on a tap when no handler is given', (tester) async {
    await pumpRow(tester, tappable: false);

    await tester.tap(find.text('Quantity'));

    expect(taps, 0);
  });

  testWidgets('a long label next to a tag wraps instead of overflowing', (
    tester,
  ) async {
    const label = 'A label long enough to need a second line here';
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        home: const Scaffold(
          body: SizedBox(
            width: 220,
            child: SheetFieldRow(
              label: label,
              labelTrailing: SizedBox(key: Key('tag'), width: 80, height: 20),
              child: SizedBox(height: 24),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    final labelRect = tester.getRect(find.text(label));
    expect(labelRect.height, greaterThan(24));
    expect(
      labelRect.right,
      lessThanOrEqualTo(tester.getRect(find.byKey(const Key('tag'))).left),
    );
  });

  Color? dividerColor(WidgetTester tester) =>
      tester.widget<CoreDivider>(find.byKey(SheetFieldRow.dividerKey)).color;

  for (final (name, theme) in [
    ('light', CoreTheme.light()),
    ('dark', CoreTheme.dark()),
  ]) {
    testWidgets('in $name theme the divider turns outlineHover while the '
        'field has focus and back to lineDarkOutline when it loses it', (
      tester,
    ) async {
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);
      await pumpRow(
        tester,
        focusNode: focusNode,
        theme: theme,
        value: Focus(
          focusNode: focusNode,
          child: const SizedBox(height: 24, width: 40),
        ),
      );
      final colors = theme.coreColors;
      expect(colors.outlineHover, isNot(colors.lineDarkOutline));
      expect(dividerColor(tester), colors.lineDarkOutline);

      focusNode.requestFocus();
      await tester.pump();
      expect(dividerColor(tester), colors.outlineHover);

      focusNode.unfocus();
      await tester.pumpAndSettle();
      expect(dividerColor(tester), colors.lineDarkOutline);
    });
  }

  testWidgets('keeps the divider 1 dp and the row the same height while '
      'focused', (tester) async {
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);
    await pumpRow(
      tester,
      focusNode: focusNode,
      value: Focus(
        focusNode: focusNode,
        child: const SizedBox(height: 24, width: 40),
      ),
    );
    final idleHeight = tester.getSize(find.byKey(const Key('row'))).height;

    focusNode.requestFocus();
    await tester.pump();

    expect(tester.getSize(find.byKey(const Key('row'))).height, idleHeight);
    expect(tester.getSize(find.byKey(SheetFieldRow.dividerKey)).height, 1);
  });
}
