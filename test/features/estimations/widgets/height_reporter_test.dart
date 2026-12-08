import 'package:construculator/features/estimation/presentation/widgets/height_reporter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<double?> reports;

  setUp(() => reports = []);

  Widget reporter({required double height, Key? key}) => HeightReporter(
    key: key,
    onHeightChanged: reports.add,
    child: SizedBox(height: height),
  );

  Future<void> pumpInColumn(WidgetTester tester, Widget child) =>
      tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(children: [child]),
        ),
      );

  testWidgets('reports the child height after the first layout', (
    tester,
  ) async {
    await pumpInColumn(tester, reporter(height: 40));

    expect(reports, [40]);
  });

  testWidgets('reports again only when the height changes, not when a new '
      'width lays it out at the same height', (tester) async {
    await pumpInColumn(
      tester,
      SizedBox(width: 200, child: reporter(height: 40)),
    );
    await pumpInColumn(
      tester,
      SizedBox(width: 300, child: reporter(height: 40)),
    );
    await pumpInColumn(
      tester,
      SizedBox(width: 300, child: reporter(height: 64)),
    );

    expect(reports, [40, 64]);
  });

  testWidgets('reports null when it leaves the screen', (tester) async {
    await pumpInColumn(tester, reporter(height: 40));
    await pumpInColumn(tester, const SizedBox(height: 40));

    expect(reports, [40, null]);
  });

  testWidgets('reports its height again when moved under a new parent', (
    tester,
  ) async {
    final key = GlobalKey();
    await pumpInColumn(tester, reporter(height: 40, key: key));
    await pumpInColumn(
      tester,
      Padding(
        padding: EdgeInsets.zero,
        child: reporter(height: 40, key: key),
      ),
    );

    expect(reports.last, 40);
    expect(reports, contains(null));
  });
}
