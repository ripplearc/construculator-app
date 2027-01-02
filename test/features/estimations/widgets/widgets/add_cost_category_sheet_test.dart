import 'dart:ui' as ui;

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/presentation/widgets/add_cost_category_sheet.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));
  CostItemType? picked;
  var wasClosed = false;

  setUp(() {
    picked = null;
    wasClosed = false;
  });

  Future<void> openSheet(
    WidgetTester tester, {
    ThemeData? theme,
    Key? screenKey,
  }) async {
    await tester.pumpWidget(
      RepaintBoundary(
        key: screenKey,
        child: MaterialApp(
          theme: theme ?? CoreTheme.light(),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                key: const Key('open'),
                onPressed: () async {
                  picked = await AddCostCategorySheet.show(context);
                  wasClosed = true;
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
  }

  testWidgets('draws each row icon in the dark orient colour', (tester) async {
    await openSheet(tester);

    final iconDark = CoreTheme.light()
        .extension<AppColorsExtension>()!
        .iconDark;
    for (final type in CostItemType.values) {
      expect(
        find.descendant(
          of: find.byKey(AddCostCategorySheet.rowKey(type)),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is CoreIconWidget &&
                widget.size == CoreIconSize.size20 &&
                widget.color == iconDark,
          ),
        ),
        findsOneWidget,
        reason: type.name,
      );
    }
  });

  testWidgets('puts the row title right above its subtitle', (tester) async {
    await openSheet(tester);

    final title = find.text(l10n.addCostCategoryLaborTitle);
    final subtitle = find.text(l10n.addCostCategoryLaborSubtitle);
    expect(
      tester.getTopLeft(subtitle).dy - tester.getBottomLeft(title).dy,
      lessThan(2),
    );
  });

  testWidgets('lists Material, Labor and Equipment in that order', (
    tester,
  ) async {
    await openSheet(tester);

    final tops = [
      for (final type in CostItemType.values)
        tester.getTopLeft(find.byKey(AddCostCategorySheet.rowKey(type))).dy,
    ];
    expect(tops, orderedEquals([...tops]..sort()));
    expect(find.text(l10n.addCostSheetTitle), findsOneWidget);
    expect(find.text(l10n.addCostSheetSubtitle), findsOneWidget);
    expect(find.text(l10n.addCostCategoryMaterialSubtitle), findsOneWidget);
    expect(find.text(l10n.addCostCategoryMaterialTitle), findsOneWidget);
    expect(find.text(l10n.addCostCategoryLaborTitle), findsOneWidget);
    expect(find.text(l10n.addCostCategoryEquipmentTitle), findsOneWidget);
  });

  testWidgets('keeps the last row above the system navigation bar', (
    tester,
  ) async {
    const navigationBarHeight = 48.0;
    final ratio = tester.view.devicePixelRatio;
    tester.view.padding = FakeViewPadding(bottom: navigationBarHeight * ratio);
    tester.view.viewPadding = FakeViewPadding(
      bottom: navigationBarHeight * ratio,
    );
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);

    await openSheet(tester);

    final lastRowBottom = tester
        .getBottomLeft(
          find.byKey(AddCostCategorySheet.rowKey(CostItemType.equipment)),
        )
        .dy;
    final usableBottom =
        tester.view.physicalSize.height / ratio - navigationBarHeight;
    expect(lastRowBottom, lessThanOrEqualTo(usableBottom));
  });

  for (final type in CostItemType.values) {
    testWidgets('returns ${type.name} when its row is tapped', (tester) async {
      await openSheet(tester);

      await tester.tap(find.byKey(AddCostCategorySheet.rowKey(type)));
      await tester.pumpAndSettle();

      expect(picked, type);
    });
  }

  for (final (themeName, theme) in [
    ('light', CoreTheme.light()),
    ('dark', CoreTheme.dark()),
  ]) {
    for (final type in CostItemType.values) {
      testWidgets('in the $themeName theme, holding a finger on the '
          '${type.name} row fills that row only with Grey Mid', (tester) async {
        final screen = GlobalKey();
        await openSheet(tester, theme: theme, screenKey: screen);

        Future<Uint8List> pixelsOf(CostItemType row) async {
          final boundary =
              screen.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final rect = tester.getRect(
            find.byKey(AddCostCategorySheet.rowKey(row)),
          );
          final bytes = await tester.runAsync(() async {
            final layer = boundary.debugLayer! as OffsetLayer;
            final image = await layer.toImage(rect);
            final data = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            image.dispose();
            return data!.buffer.asUint8List();
          });
          return bytes!;
        }

        final before = {
          for (final row in CostItemType.values) row: await pixelsOf(row),
        };

        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(AddCostCategorySheet.rowKey(type))),
        );
        await tester.pumpAndSettle();

        final changedRows = [
          for (final row in CostItemType.values)
            if (!listEquals(await pixelsOf(row), before[row])) row,
        ];
        expect(changedRows, [type]);

        final topLeftPixel = (await pixelsOf(type)).sublist(0, 4);
        final grayMid = theme.coreColors.backgroundGrayMid;
        expect(topLeftPixel, [
          for (final channel in [grayMid.r, grayMid.g, grayMid.b, grayMid.a])
            (channel * 255).round(),
        ]);

        await gesture.cancel();
        await tester.pumpAndSettle();
      });
    }
  }

  testWidgets('turns the splash off on every row', (tester) async {
    await openSheet(tester);

    for (final type in CostItemType.values) {
      final row = tester.widget<InkWell>(
        find.byKey(AddCostCategorySheet.rowKey(type)),
      );
      expect(row.splashFactory, NoSplash.splashFactory, reason: type.name);
    }
  });

  testWidgets('closes with no pick when the user taps outside', (tester) async {
    await openSheet(tester);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(wasClosed, isTrue);
    expect(picked, isNull);
  });

  testWidgets('closes with no pick when the user swipes down', (tester) async {
    await openSheet(tester);

    await tester.fling(
      find.byType(AddCostCategorySheet),
      const Offset(0, 600),
      1500,
    );
    await tester.pumpAndSettle();

    expect(wasClosed, isTrue);
    expect(picked, isNull);
  });

  testWidgets('announces the title as a heading', (tester) async {
    final handle = tester.ensureSemantics();
    await openSheet(tester);

    expect(
      tester
          .getSemantics(find.text(l10n.addCostSheetTitle))
          .getSemanticsData()
          .flagsCollection
          .isHeader,
      isTrue,
    );
    handle.dispose();
  });
}
