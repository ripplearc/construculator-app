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
  }) async {
    final row = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => taps.add('row'),
      child: SizedBox(
        height: 100,
        child: Row(
          spacing: 8,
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

  group('TapZone', () {
    testWidgets('a tap 20 dp above or below a 24 dp control reaches it, not '
        'the row under it', (tester) async {
      await pumpRow(tester);
      final centre = tester.getCenter(find.byKey(const Key('button')));

      await tester.tapAt(centre - const Offset(0, 20));
      await tester.tapAt(centre + const Offset(0, 20));

      expect(taps, ['button', 'button']);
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

    testWidgets('a tap between two zones goes to the nearer one', (
      tester,
    ) async {
      await pumpRow(
        tester,
        controls: [
          TapZone(child: control('left')),
          TapZone(child: control('right')),
        ],
      );
      final left = tester.getRect(find.byKey(const Key('left')));
      final right = tester.getRect(find.byKey(const Key('right')));

      await tester.tapAt(Offset(left.right + 1, left.top - 10));
      await tester.tapAt(Offset(right.left + 1, right.top - 10));

      expect(taps, ['left', 'right']);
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
