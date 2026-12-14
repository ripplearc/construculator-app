import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/preview_quantity_list_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantities_note_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:construculator/features/preview/presentation/widgets/document_quantity_list.dart';
import 'package:construculator/features/preview/presentation/widgets/quantities_note_banner.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/screenshot/font_loader.dart';

void main() {
  final l10n = AppLocalizationsEn();

  setUpAll(loadAppFontsAll);

  Widget makeTestableWidget(Widget child) => MaterialApp(
    theme: createTestTheme(),
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );

  const list = PreviewQuantityList(
    sections: [
      PreviewQuantitySection(
        category: MarkupCategory.material,
        rows: [
          PreviewQuantityRow(
            name: 'Flooring — floor area',
            quantity: 410.67,
            unit: QuantityUnit.squareFeet,
            orderQuantity: null,
          ),
          PreviewQuantityRow(
            name: 'Drywall sheets ½"',
            quantity: 13.25,
            unit: QuantityUnit.sheets,
            orderQuantity: 15,
          ),
          PreviewQuantityRow(
            name: '3" Seam Tape',
            quantity: 3,
            unit: QuantityUnit.rolls,
            orderQuantity: null,
          ),
        ],
      ),
      PreviewQuantitySection(
        category: MarkupCategory.labor,
        rows: [
          PreviewQuantityRow(
            name: 'Install crew',
            quantity: 1200,
            unit: QuantityUnit.hours,
            orderQuantity: null,
          ),
        ],
      ),
      PreviewQuantitySection(
        category: MarkupCategory.equipment,
        rows: [
          PreviewQuantityRow(
            name: 'Floor sander',
            quantity: 1,
            unit: QuantityUnit.days,
            orderQuantity: null,
          ),
        ],
      ),
    ],
  );

  group('DocumentQuantityList', () {
    testWidgets('prints a heading for each category that has lines', (
      tester,
    ) async {
      await tester.pumpWidget(
        makeTestableWidget(const DocumentQuantityList(quantityList: list)),
      );

      expect(find.text(l10n.costSectionMaterials), findsOneWidget);
      expect(find.text(l10n.costSectionLabor), findsOneWidget);
      expect(find.text(l10n.costSectionEquipment), findsOneWidget);
    });

    testWidgets('prints each quantity with its unit and no price', (
      tester,
    ) async {
      await tester.pumpWidget(
        makeTestableWidget(const DocumentQuantityList(quantityList: list)),
      );

      expect(
        find.text('410.67 ${l10n.previewUnitSymbolSquareFeet}'),
        findsOneWidget,
      );
      expect(
        find.text('13.25 ${l10n.previewUnitWordSheets(13.25)}'),
        findsOneWidget,
      );
      expect(find.text('3 ${l10n.previewUnitWordRolls(3)}'), findsOneWidget);
      expect(find.text('1,200 ${l10n.previewUnitSymbolHours}'), findsOneWidget);
      expect(find.text('1 ${l10n.previewUnitWordDays(1)}'), findsOneWidget);
      expect(find.textContaining(r'$'), findsNothing);
    });

    testWidgets('prints the order line only on the rows that have one', (
      tester,
    ) async {
      await tester.pumpWidget(
        makeTestableWidget(const DocumentQuantityList(quantityList: list)),
      );

      expect(
        find.byKey(
          DocumentQuantityList.orderLineKey(MarkupCategory.material, 1),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          l10n.previewOrderLine('15 ${l10n.previewUnitWordSheets(15)}'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          DocumentQuantityList.orderLineKey(MarkupCategory.material, 0),
        ),
        findsNothing,
      );
      expect(
        find.byKey(
          DocumentQuantityList.orderLineKey(MarkupCategory.material, 2),
        ),
        findsNothing,
      );
    });

    testWidgets('prints nothing for an estimate with no line', (tester) async {
      await tester.pumpWidget(
        makeTestableWidget(
          const DocumentQuantityList(
            quantityList: PreviewQuantityList(sections: []),
          ),
        ),
      );

      expect(find.text(l10n.costSectionMaterials), findsNothing);
    });
  });

  group('QuantitiesNoteBanner', () {
    Future<void> show(
      WidgetTester tester,
      QuantitiesNote note, {
      String? name = 'Judy',
    }) => tester.pumpWidget(
      makeTestableWidget(
        QuantitiesNoteBanner(note: note, recipientFirstName: name),
      ),
    );

    testWidgets('names the saved percentage', (tester) async {
      await show(tester, const QuantitiesNotePercentMarkup(15));

      expect(
        find.text(l10n.previewQuantitiesNotePercentNamed('Judy', '15')),
        findsOneWidget,
      );
    });

    testWidgets('keeps the decimals of a percentage', (tester) async {
      await show(tester, const QuantitiesNotePercentMarkup(12.5));

      expect(
        find.text(l10n.previewQuantitiesNotePercentNamed('Judy', '12.5')),
        findsOneWidget,
      );
    });

    testWidgets('names the saved dollar amount', (tester) async {
      await show(tester, const QuantitiesNoteAmountMarkup(50000));

      expect(
        find.text(l10n.previewQuantitiesNoteAmountNamed('Judy', r'$500.00')),
        findsOneWidget,
      );
    });

    testWidgets('says the markup of each category is saved', (tester) async {
      await show(tester, const QuantitiesNotePerCategoryMarkup());

      expect(
        find.text(l10n.previewQuantitiesNotePerCategoryNamed('Judy')),
        findsOneWidget,
      );
    });

    testWidgets('says only that there are no prices when there is no markup', (
      tester,
    ) async {
      await show(tester, const QuantitiesNoteNoMarkup());

      expect(
        find.text(l10n.previewQuantitiesNoteNoMarkupNamed('Judy')),
        findsOneWidget,
      );
    });

    testWidgets('drops the name while no client name is set', (tester) async {
      await show(tester, const QuantitiesNotePercentMarkup(15), name: null);

      expect(
        find.text(l10n.previewQuantitiesNotePercentUnnamed('15')),
        findsOneWidget,
      );
    });

    testWidgets('names no one in the other unnamed wordings', (tester) async {
      await show(tester, const QuantitiesNoteAmountMarkup(50000), name: null);
      expect(
        find.text(l10n.previewQuantitiesNoteAmountUnnamed(r'$500.00')),
        findsOneWidget,
      );

      await show(tester, const QuantitiesNotePerCategoryMarkup(), name: null);
      expect(
        find.text(l10n.previewQuantitiesNotePerCategoryUnnamed),
        findsOneWidget,
      );

      await show(tester, const QuantitiesNoteNoMarkup(), name: null);
      expect(
        find.text(l10n.previewQuantitiesNoteNoMarkupUnnamed),
        findsOneWidget,
      );
    });
  });
}
