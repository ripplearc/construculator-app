import 'package:construculator/features/estimation/presentation/widgets/side_by_side_or_stacked.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const firstKey = Key('first');
  const secondKey = Key('second');
  const gap = 12.0;
  const width = 400.0;
  const half = (width - gap) / 2;

  Future<void> pump(
    WidgetTester tester, {
    required double firstWidth,
    double secondWidth = 50,
    VoidCallback? onFirst,
    VoidCallback? onSecond,
  }) => tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: SideBySideOrStacked(
            spacing: gap,
            first: GestureDetector(
              key: firstKey,
              behavior: HitTestBehavior.opaque,
              onTap: onFirst,
              child: SizedBox(width: firstWidth, height: 48),
            ),
            second: GestureDetector(
              key: secondKey,
              behavior: HitTestBehavior.opaque,
              onTap: onSecond,
              child: SizedBox(width: secondWidth, height: 48),
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('puts both side by side at equal widths when both fit', (
    tester,
  ) async {
    await pump(tester, firstWidth: 120);

    final first = tester.getRect(find.byKey(firstKey));
    final second = tester.getRect(find.byKey(secondKey));
    expect(first.width, half);
    expect(second.width, half);
    expect(second.top, first.top);
    expect(second.left - first.right, gap);
  });

  testWidgets('keeps them side by side when one needs exactly half', (
    tester,
  ) async {
    await pump(tester, firstWidth: half);

    expect(
      tester.getRect(find.byKey(secondKey)).top,
      tester.getRect(find.byKey(firstKey)).top,
    );
  });

  testWidgets('stacks both at full width when one needs more than half', (
    tester,
  ) async {
    await pump(tester, firstWidth: half + 1);

    final first = tester.getRect(find.byKey(firstKey));
    final second = tester.getRect(find.byKey(secondKey));
    expect(first.width, width);
    expect(second.width, width);
    expect(second.top - first.bottom, gap);
    expect(
      tester.getSize(find.byType(SideBySideOrStacked)).height,
      48 + gap + 48,
    );
  });

  for (final (layout, firstWidth) in [
    ('side by side', 120.0),
    ('stacked', half + 1),
  ]) {
    testWidgets('a tap reaches each child when $layout', (tester) async {
      final taps = <String>[];
      await pump(
        tester,
        firstWidth: firstWidth,
        onFirst: () => taps.add('first'),
        onSecond: () => taps.add('second'),
      );

      await tester.tap(find.byKey(firstKey));
      await tester.tap(find.byKey(secondKey));

      expect(taps, ['first', 'second']);
    });
  }

  for (final (layout, firstWidth, height) in [
    ('side by side', 120.0, 48.0),
    ('stacked', half + 1, 48 + gap + 48),
  ]) {
    testWidgets('reports its $layout height before layout', (tester) async {
      await pump(tester, firstWidth: firstWidth);
      final pair = tester.renderObject<RenderBox>(
        find.byType(SideBySideOrStacked),
      );

      expect(pair.size, Size(width, height));
      expect(
        pair.getDryLayout(const BoxConstraints(maxWidth: width)),
        pair.size,
      );
      expect(pair.getMinIntrinsicHeight(width), height);
      expect(pair.getMaxIntrinsicHeight(width), height);
    });

    testWidgets('keeps its $layout height inside IntrinsicHeight', (
      tester,
    ) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: IntrinsicHeight(
                child: SideBySideOrStacked(
                  spacing: gap,
                  first: SizedBox(key: firstKey, width: firstWidth, height: 48),
                  second: const SizedBox(key: secondKey, width: 50, height: 48),
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.getSize(find.byType(SideBySideOrStacked)).height, height);
      expect(tester.getSize(find.byKey(secondKey)).height, 48);
    });
  }

  testWidgets('needs twice the wider child plus the gap to sit side by side, '
      'and the wider child alone to stack', (tester) async {
    await pump(tester, firstWidth: 120);
    final pair = tester.renderObject<RenderBox>(
      find.byType(SideBySideOrStacked),
    );

    expect(pair.getMaxIntrinsicWidth(double.infinity), 120 * 2 + gap);
    expect(pair.getMinIntrinsicWidth(double.infinity), 120);
  });

  testWidgets('reports the least and the most height its children need', (
    tester,
  ) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: SideBySideOrStacked(
              spacing: gap,
              first: const _MinMaxHeightBox(),
              second: const SizedBox(width: 50, height: 10),
            ),
          ),
        ),
      ),
    );
    final pair = tester.renderObject<RenderBox>(
      find.byType(SideBySideOrStacked),
    );

    expect(pair.getMinIntrinsicHeight(width), 40);
    expect(pair.getMaxIntrinsicHeight(width), 60);
  });

  testWidgets('moves the children apart when the spacing changes', (
    tester,
  ) async {
    Widget pair(double spacing) => Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: SideBySideOrStacked(
            spacing: spacing,
            first: const SizedBox(key: firstKey, width: 50, height: 48),
            second: const SizedBox(key: secondKey, width: 50, height: 48),
          ),
        ),
      ),
    );
    await tester.pumpWidget(pair(gap));

    await tester.pumpWidget(pair(gap * 2));

    expect(
      tester.getRect(find.byKey(secondKey)).left -
          tester.getRect(find.byKey(firstKey)).right,
      gap * 2,
    );
  });

  testWidgets('a child that cannot report its width fails at once', (
    tester,
  ) async {
    final errors = <FlutterErrorDetails>[];
    final reportError = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = reportError);

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SideBySideOrStacked(
          spacing: gap,
          first: LayoutBuilder(builder: (_, _) => const SizedBox()),
          second: const SizedBox(),
        ),
      ),
    );
    FlutterError.onError = reportError;

    expect(
      errors.first.exceptionAsString(),
      contains('does not support returning intrinsic dimensions'),
    );
  });
}

class _MinMaxHeightBox extends LeafRenderObjectWidget {
  const _MinMaxHeightBox();

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMinMaxHeightBox();
}

class _RenderMinMaxHeightBox extends RenderBox {
  @override
  double computeMinIntrinsicWidth(double height) => 50;

  @override
  double computeMaxIntrinsicWidth(double height) => 50;

  @override
  double computeMinIntrinsicHeight(double width) => 40;

  @override
  double computeMaxIntrinsicHeight(double width) => 60;

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(const Size(50, 60));

  @override
  void performLayout() => size = computeDryLayout(constraints);
}
