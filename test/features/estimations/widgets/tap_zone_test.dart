import 'package:construculator/features/estimation/presentation/widgets/tap_zone.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<String> taps;

  setUp(() => taps = []);

  Widget control(String name, {double width = 40}) => GestureDetector(
    key: Key(name),
    behavior: HitTestBehavior.opaque,
    onTap: () => taps.add(name),
    child: SizedBox(width: width, height: 24),
  );

  Future<void> pumpRow(
    WidgetTester tester, {
    bool withScope = true,
    List<Widget>? controls,
    double spacing = 8,
  }) async {
    final row = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => taps.add('row'),
      child: SizedBox(
        height: 100,
        child: Row(
          spacing: spacing,
          children: controls ?? [TapZone(child: control('button'))],
        ),
      ),
    );
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: withScope ? TapZoneScope(child: row) : row,
        ),
      ),
    );
  }

  Future<void> pumpRows(
    WidgetTester tester, {
    required double rowHeight,
    Alignment alignment = Alignment.bottomLeft,
  }) {
    Widget row(String name, {Widget? child}) => GestureDetector(
      key: Key(name),
      behavior: HitTestBehavior.opaque,
      onTap: () => taps.add(name),
      child: SizedBox(height: rowHeight, width: 200, child: child),
    );
    return tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: TapZoneScope(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                row('above'),
                row(
                  'row',
                  child: Align(
                    alignment: alignment,
                    child: TapZone(child: control('button')),
                  ),
                ),
                row('below'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  group('TapZone', () {
    testWidgets('a tap 20 dp above or below a 24 dp control reaches it, not '
        'the row under it', (tester) async {
      await pumpRow(tester);
      final centre = tester.getCenter(find.byKey(const Key('button')));

      await tester.tapAt(centre - const Offset(0, 20));
      await tester.tapAt(centre + const Offset(0, 20));

      expect(taps, ['button', 'button']);
    });

    testWidgets('a zone at the bottom of its row takes no tap 2 dp below the '
        'row', (tester) async {
      await pumpRows(tester, rowHeight: 60);
      final row = tester.getRect(find.byKey(const Key('row')));

      await tester.tapAt(Offset(row.left + 20, row.bottom + 2));

      expect(taps, ['below']);
    });

    testWidgets('a zone at the bottom of its row keeps a 48 dp area by '
        'reaching higher', (tester) async {
      await pumpRows(tester, rowHeight: 60);
      final row = tester.getRect(find.byKey(const Key('row')));

      await tester.tapAt(Offset(row.left + 20, row.bottom - 46));

      expect(taps, ['button']);
    });

    testWidgets('a zone at the top of its row takes no tap 2 dp above the '
        'row, and keeps a 48 dp area by reaching lower', (tester) async {
      await pumpRows(tester, rowHeight: 60, alignment: Alignment.topLeft);
      final row = tester.getRect(find.byKey(const Key('row')));

      await tester.tapAt(Offset(row.left + 20, row.top - 2));
      await tester.tapAt(Offset(row.left + 20, row.top + 46));

      expect(taps, ['above', 'button']);
    });

    testWidgets('in a row shorter than 48 dp, a zone takes no tap 2 dp above '
        'or below the row', (tester) async {
      await pumpRows(tester, rowHeight: 40);
      final row = tester.getRect(find.byKey(const Key('row')));

      await tester.tapAt(Offset(row.left + 20, row.top - 2));
      await tester.tapAt(Offset(row.left + 20, row.bottom + 2));

      expect(taps, ['above', 'below']);
    });

    testWidgets('a plain control inside a zone area loses a tap near its edge '
        'to the zone, as the scope doc says', (tester) async {
      await pumpRow(
        tester,
        spacing: 0,
        controls: [
          control('plain', width: 80),
          TapZone(child: control('button', width: 24)),
        ],
      );
      final plain = tester.getRect(find.byKey(const Key('plain')));

      await tester.tapAt(Offset(plain.right - 4, plain.center.dy));

      expect(taps, ['button']);
    });

    testWidgets('a narrow control takes taps 20 dp left and right of its '
        'centre', (tester) async {
      await pumpRow(
        tester,
        controls: [
          const SizedBox(width: 40),
          TapZone(child: control('button', width: 16)),
        ],
      );
      final centre = tester.getCenter(find.byKey(const Key('button')));

      await tester.tapAt(centre - const Offset(20, 0));
      await tester.tapAt(centre + const Offset(20, 0));

      expect(taps, ['button', 'button']);
    });

    testWidgets('a tap more than 24 dp from the centre goes to the row', (
      tester,
    ) async {
      await pumpRow(tester);
      final centre = tester.getCenter(find.byKey(const Key('button')));

      await tester.tapAt(centre - const Offset(0, 26));
      await tester.tapAt(centre + const Offset(0, 26));

      expect(taps, ['row', 'row']);
    });

    testWidgets('a tap inside the areas of two zones goes to the nearer one', (
      tester,
    ) async {
      await pumpRow(
        tester,
        controls: [
          TapZone(child: control('left', width: 16)),
          TapZone(child: control('right', width: 16)),
        ],
      );
      final left = tester.getRect(find.byKey(const Key('left')));
      final right = tester.getRect(find.byKey(const Key('right')));

      // Both 48 dp areas hold these points; each is nearer one centre.
      await tester.tapAt(Offset(left.right + 1, left.top - 10));
      await tester.tapAt(Offset(right.left - 1, right.top - 10));

      expect(taps, ['left', 'right']);
    });

    testWidgets('a tap on a wide zone stays with it even when a small zone '
        'next to it has the nearer centre', (tester) async {
      await pumpRow(
        tester,
        controls: [
          TapZone(child: control('wide', width: 200)),
          TapZone(child: control('small', width: 16)),
        ],
      );
      final wide = tester.getRect(find.byKey(const Key('wide')));

      await tester.tapAt(Offset(wide.right - 1, wide.center.dy));

      expect(taps, ['wide']);
    });

    testWidgets('a tap on an empty part of the scope goes through to what is '
        'behind it', (tester) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps.add('behind'),
              ),
              TapZoneScope(
                child: SizedBox(
                  height: 200,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: TapZone(child: control('button')),
                  ),
                ),
              ),
            ],
          ),
        ),
      );

      await tester.tapAt(const Offset(300, 150));

      expect(taps, ['behind']);
    });

    testWidgets('a scope only takes taps inside its own box', (tester) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps.add('outside'),
            child: Center(
              child: TapZoneScope(child: TapZone(child: control('button'))),
            ),
          ),
        ),
      );
      final centre = tester.getCenter(find.byKey(const Key('button')));

      await tester.tapAt(centre - const Offset(0, 20));

      expect(taps, ['outside']);
    });

    testWidgets('a tap on another control outside every zone stays with it', (
      tester,
    ) async {
      await pumpRow(
        tester,
        controls: [
          control('plain'),
          TapZone(child: control('button')),
        ],
      );

      await tester.tap(find.byKey(const Key('plain')));

      expect(taps, ['plain']);
    });

    testWidgets('without a scope above it, the zone is only as big as the '
        'control', (tester) async {
      await pumpRow(tester, withScope: false);
      final centre = tester.getCenter(find.byKey(const Key('button')));

      await tester.tapAt(centre - const Offset(0, 20));

      expect(taps, ['row']);
    });

    testWidgets('a zone scrolled out of view takes no tap at the visible '
        'edge, and takes it again once scrolled back', (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: TapZoneScope(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps.add('row'),
                child: SizedBox(
                  height: 100,
                  child: SingleChildScrollView(
                    controller: scroll,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 40),
                        TapZone(child: control('button')),
                        const SizedBox(height: 200),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final x = tester.getCenter(find.byKey(const Key('button'))).dx;

      scroll.jumpTo(66);
      await tester.pump();
      await tester.tapAt(Offset(x, 3));
      scroll.jumpTo(30);
      await tester.pump();
      await tester.tapAt(Offset(x, 3));

      expect(taps, ['row', 'button']);
    });

    testWidgets('a zone that leaves the tree no longer takes taps', (
      tester,
    ) async {
      await pumpRow(tester);
      final centre = tester.getCenter(find.byKey(const Key('button')));
      await pumpRow(tester, controls: const [SizedBox(width: 40)]);

      await tester.tapAt(centre - const Offset(0, 20));

      expect(taps, ['row']);
    });
  });
}
