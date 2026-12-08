import 'package:construculator/features/estimation/presentation/widgets/guarded_quick_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

void main() {
  const phone = Size(412, 917);
  const contentKey = Key('sheet_content');

  Future<void> openSheet(
    WidgetTester tester, {
    required double contentHeight,
    double statusBarHeight = 0,
  }) async {
    tester.view.physicalSize = phone;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(top: statusBarHeight);
    tester.view.viewPadding = FakeViewPadding(top: statusBarHeight);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const Key('open'),
                onPressed: () => GuardedQuickSheet.show<void>(
                  context: context,
                  backgroundColor: CoreTheme.light().coreColors.pageBackground,
                  child: SingleChildScrollView(
                    child: SizedBox(key: contentKey, height: contentHeight),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
  }

  Rect sheetRect(WidgetTester tester) =>
      tester.getRect(find.byType(GuardedQuickSheet));

  testWidgets('puts 8 dp above and 8 dp below the 4 dp handle, as the '
      'storyboard sheet does', (tester) async {
    await openSheet(tester, contentHeight: 200);

    final sheet = sheetRect(tester);
    final handleArea = tester.getRect(find.byKey(GuardedQuickSheet.handleKey));
    final bar = tester.getRect(
      find.descendant(
        of: find.byKey(GuardedQuickSheet.handleKey),
        matching: find.byWidgetPredicate(
          (widget) => widget is SizedBox && widget.height == CoreSpacing.space1,
        ),
      ),
    );
    expect(bar.top - sheet.top, 8);
    expect(handleArea.bottom - bar.bottom, 8);
    expect(tester.getRect(find.byKey(contentKey)).top - bar.bottom, 8);
  });

  testWidgets('a sheet taller than the phone stops 44 dp below the top of '
      'the screen', (tester) async {
    await openSheet(tester, contentHeight: 2000);

    expect(sheetRect(tester).top, 44);
    expect(sheetRect(tester).bottom, phone.height);
  });

  testWidgets('a tall sheet stops below a status bar taller than 44 dp', (
    tester,
  ) async {
    await openSheet(tester, contentHeight: 2000, statusBarHeight: 60);

    expect(sheetRect(tester).top, 60);
  });

  testWidgets('a short sheet is as tall as its handle and content', (
    tester,
  ) async {
    await openSheet(tester, contentHeight: 300);

    expect(sheetRect(tester).height, 8 + 4 + 8 + 300);
    expect(sheetRect(tester).bottom, phone.height);
  });
}
