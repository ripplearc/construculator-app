import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/preview_document_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_price_list_entity.dart';
import 'package:construculator/features/preview/presentation/widgets/document_letterhead.dart';
import 'package:construculator/features/preview/presentation/widgets/document_price_list.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_document_view.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/screenshot/font_loader.dart';

void main() {
  final l10n = AppLocalizationsEn();

  setUpAll(loadAppFontsAll);

  const priceList = PreviewPriceList(
    rows: [
      PreviewPriceRow(category: MarkupCategory.material, amountCents: 165423),
      PreviewPriceRow(category: MarkupCategory.labor, amountCents: 179060),
      PreviewPriceRow(category: MarkupCategory.equipment, amountCents: 76475),
    ],
    subtotalCents: null,
    markup: null,
    totalCents: 420958,
  );

  Widget makeTestableWidget(PreviewDocument document) => MaterialApp(
    theme: createTestTheme(),
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: PreviewDocumentView(document: document)),
  );

  PreviewDocument document({
    String? companyName,
    String? preparedForName,
    PreviewReference? reference,
    DateTime? validUntil,
    String? scopeOfWork,
    bool showsTerms = true,
    String? terms,
    PreviewPriceList? list = priceList,
  }) => PreviewDocument(
    companyName: companyName,
    estimateName: 'Bedroom 2 — flooring & drywall',
    preparedForName: preparedForName,
    reference: reference,
    validUntil: validUntil,
    scopeOfWork: scopeOfWork,
    showsTerms: showsTerms,
    terms: terms,
    priceList: list,
  );

  group('a draft with nothing filled in', () {
    testWidgets('shows only dashed placeholders, no headings', (tester) async {
      await tester.pumpWidget(makeTestableWidget(document()));

      expect(find.text(l10n.previewCompanyNamePlaceholder), findsOneWidget);
      expect(find.text(l10n.previewPreparedForPlaceholder), findsOneWidget);
      expect(find.text(l10n.previewScopePlaceholder), findsOneWidget);
      expect(find.text(l10n.previewTermsPlaceholder), findsOneWidget);
      expect(find.text(l10n.previewScopeHeading), findsNothing);
      expect(find.text(l10n.previewTermsHeading), findsNothing);
    });

    testWidgets('has no reference line and Valid until is 30 days away', (
      tester,
    ) async {
      await tester.pumpWidget(makeTestableWidget(document()));

      expect(find.byKey(DocumentLetterhead.referenceKey), findsNothing);
      expect(find.text(l10n.previewValidUntilBeforeSend(30)), findsOneWidget);
    });

    testWidgets('ends with the mark of the app', (tester) async {
      await tester.pumpWidget(makeTestableWidget(document()));
      await tester.scrollUntilVisible(
        find.byKey(PreviewDocumentView.markKey),
        200,
        scrollable: find.descendant(
          of: find.byKey(PreviewDocumentView.documentKey),
          matching: find.byType(Scrollable),
        ),
      );

      expect(find.text(l10n.previewMadeWithMark), findsOneWidget);
    });

    testWidgets('opens at the top', (tester) async {
      await tester.pumpWidget(makeTestableWidget(document()));

      final scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(PreviewDocumentView.documentKey),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scrollable.position.pixels, 0);
    });
  });

  group('a filled-in document', () {
    testWidgets('prints the names, scope and terms with their headings', (
      tester,
    ) async {
      await tester.pumpWidget(
        makeTestableWidget(
          document(
            companyName: 'Rivera Drywall & Finish',
            preparedForName: 'Judy Smith',
            scopeOfWork: 'Supply and install flooring.',
            terms: '50% deposit on acceptance.',
          ),
        ),
      );

      expect(find.text('Rivera Drywall & Finish'), findsOneWidget);
      expect(find.text('Bedroom 2 — flooring & drywall'), findsOneWidget);
      expect(find.text(l10n.previewPreparedForLabel), findsOneWidget);
      expect(find.text('Judy Smith'), findsOneWidget);
      expect(find.text(l10n.previewScopeHeading), findsOneWidget);
      expect(find.text('Supply and install flooring.'), findsOneWidget);
      expect(find.text(l10n.previewCompanyNamePlaceholder), findsNothing);
      expect(find.text(l10n.previewScopePlaceholder), findsNothing);
    });

    testWidgets('prints the reference and dates of the last send', (
      tester,
    ) async {
      await tester.pumpWidget(
        makeTestableWidget(
          document(
            reference: PreviewReference(
              number: 1042,
              sentAt: DateTime(2026, 4, 22, 9, 30),
            ),
            validUntil: DateTime(2026, 5, 22),
          ),
        ),
      );

      expect(
        find.text(l10n.previewReferenceLine('1042', 'Apr 22, 2026')),
        findsOneWidget,
      );
      expect(find.text('May 22, 2026'), findsOneWidget);
      expect(find.text(l10n.previewValidUntilBeforeSend(30)), findsNothing);
    });

    testWidgets('leaves the terms out at a level that hides them', (
      tester,
    ) async {
      await tester.pumpWidget(
        makeTestableWidget(
          document(showsTerms: false, terms: '50% deposit on acceptance.'),
        ),
      );

      expect(find.byKey(PreviewDocumentView.termsKey), findsNothing);
      expect(find.text('50% deposit on acceptance.'), findsNothing);
    });
  });

  group('the price list', () {
    testWidgets('prints a row for each category and the total last', (
      tester,
    ) async {
      await tester.pumpWidget(makeTestableWidget(document()));

      expect(find.text(l10n.costSectionMaterials), findsOneWidget);
      expect(find.text(r'$1,654.23'), findsOneWidget);
      expect(find.text(l10n.costSectionLabor), findsOneWidget);
      expect(find.text(r'$1,790.60'), findsOneWidget);
      expect(find.text(l10n.costSectionEquipment), findsOneWidget);
      expect(find.text(r'$764.75'), findsOneWidget);
      expect(find.text(l10n.estimateTotalLabel), findsOneWidget);
      expect(find.text(r'$4,209.58'), findsOneWidget);
      expect(find.byKey(DocumentPriceList.subtotalKey), findsNothing);
      expect(find.byKey(DocumentPriceList.markupKey), findsNothing);
    });

    testWidgets('leaves out a category that has no lines', (tester) async {
      await tester.pumpWidget(
        makeTestableWidget(
          document(
            list: const PreviewPriceList(
              rows: [
                PreviewPriceRow(
                  category: MarkupCategory.material,
                  amountCents: 100000,
                ),
              ],
              subtotalCents: null,
              markup: null,
              totalCents: 100000,
            ),
          ),
        ),
      );

      expect(find.text(l10n.costSectionMaterials), findsOneWidget);
      expect(find.text(l10n.costSectionLabor), findsNothing);
      expect(find.text(l10n.costSectionEquipment), findsNothing);
    });

    testWidgets('prints the subtotal and the markup with its rate', (
      tester,
    ) async {
      await tester.pumpWidget(
        makeTestableWidget(
          document(
            list: const PreviewPriceList(
              rows: [
                PreviewPriceRow(
                  category: MarkupCategory.material,
                  amountCents: 143662,
                ),
                PreviewPriceRow(
                  category: MarkupCategory.labor,
                  amountCents: 155700,
                ),
                PreviewPriceRow(
                  category: MarkupCategory.equipment,
                  amountCents: 66500,
                ),
              ],
              subtotalCents: 365862,
              markup: PreviewMarkupRow(ratePercent: 15, amountCents: 55096),
              totalCents: 420958,
            ),
          ),
        ),
      );

      expect(find.text(l10n.previewSubtotalLabel), findsOneWidget);
      expect(find.text(r'$3,658.62'), findsOneWidget);
      expect(find.text(l10n.previewMarkupWithRateLabel('15')), findsOneWidget);
      expect(find.text(r'$550.96'), findsOneWidget);
      expect(find.text(r'$4,209.58'), findsOneWidget);
    });

    testWidgets('prints a rate with decimals, and a markup with no rate', (
      tester,
    ) async {
      PreviewPriceList listWith(double? rate) => PreviewPriceList(
        rows: const [
          PreviewPriceRow(category: MarkupCategory.material, amountCents: 100),
        ],
        subtotalCents: 100,
        markup: PreviewMarkupRow(ratePercent: rate, amountCents: 10),
        totalCents: 110,
      );

      await tester.pumpWidget(
        makeTestableWidget(document(list: listWith(12.5))),
      );
      expect(
        find.text(l10n.previewMarkupWithRateLabel('12.5')),
        findsOneWidget,
      );

      await tester.pumpWidget(
        makeTestableWidget(document(list: listWith(null))),
      );
      expect(find.text(l10n.previewMarkupLabel), findsOneWidget);
    });

    testWidgets('keeps every amount whole at the largest text size', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(3)),
          child: makeTestableWidget(document()),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text(r'$4,209.58'), findsOneWidget);
    });

    testWidgets('puts no band and no line on a Summary category row', (
      tester,
    ) async {
      await tester.pumpWidget(makeTestableWidget(document()));

      for (final category in MarkupCategory.values) {
        expect(
          find.byKey(DocumentPriceList.categoryBandKey(category)),
          findsNothing,
        );
      }
      expect(
        find.byKey(DocumentPriceList.categoryRowKey(MarkupCategory.material)),
        findsOneWidget,
      );
    });

    testWidgets('has no price list where none is built yet', (tester) async {
      await tester.pumpWidget(makeTestableWidget(document(list: null)));

      expect(find.text(l10n.estimateTotalLabel), findsNothing);
    });
  });

  group('the Detailed price list', () {
    const detailedList = PreviewPriceList(
      rows: [
        PreviewPriceRow(
          category: MarkupCategory.material,
          amountCents: 102668,
          lines: [
            PreviewPriceLine(
              id: 'flooring',
              name: 'Flooring — floor area',
              quantity: 410.67,
              quantityUnit: 'ft²',
              amountCents: 102668,
              unitPriceCents: null,
              rateUnit: '',
              deliveryFeeCents: null,
            ),
          ],
        ),
        PreviewPriceRow(
          category: MarkupCategory.labor,
          amountCents: 83200,
          lines: [
            PreviewPriceLine(
              id: 'hang',
              name: 'Hang & finish',
              quantity: 16,
              quantityUnit: 'h',
              amountCents: 83200,
              unitPriceCents: 5200,
              rateUnit: 'h',
              deliveryFeeCents: null,
            ),
          ],
        ),
        PreviewPriceRow(
          category: MarkupCategory.equipment,
          amountCents: 66500,
          lines: [
            PreviewPriceLine(
              id: 'excavator',
              name: 'Mini excavator',
              quantity: 4,
              quantityUnit: 'days',
              amountCents: 66500,
              unitPriceCents: 14500,
              rateUnit: 'day',
              deliveryFeeCents: 8500,
            ),
          ],
        ),
      ],
      subtotalCents: 252368,
      markup: PreviewMarkupRow(ratePercent: 15, amountCents: 37855),
      totalCents: 290223,
    );

    Future<void> showDetailed(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(makeTestableWidget(document(list: detailedList)));
    }

    testWidgets('puts a shaded band on each category with lines', (
      tester,
    ) async {
      await showDetailed(tester);

      for (final category in MarkupCategory.values) {
        expect(
          find.byKey(DocumentPriceList.categoryBandKey(category)),
          findsOneWidget,
          reason: category.name,
        );
      }
    });

    testWidgets('marks each category band as a heading for a screen reader', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await showDetailed(tester);

      expect(
        tester.getSemantics(
          find.byKey(DocumentPriceList.categoryBandKey(MarkupCategory.labor)),
        ),
        matchesSemantics(
          label: '${l10n.costSectionLabor}\n\$832.00',
          isHeader: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('shows each category band with its total', (tester) async {
      await showDetailed(tester);

      expect(
        find.descendant(
          of: find.byKey(
            DocumentPriceList.categoryRowKey(MarkupCategory.labor),
          ),
          matching: find.text(r'$832.00'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(
            DocumentPriceList.categoryRowKey(MarkupCategory.labor),
          ),
          matching: find.text(l10n.costSectionLabor),
        ),
        findsOneWidget,
      );
    });

    testWidgets('shows the name, amount and quantity of a Materials line', (
      tester,
    ) async {
      await showDetailed(tester);

      final line = find.byKey(DocumentPriceList.lineRowKey('flooring'));
      expect(
        find.descendant(of: line, matching: find.text('Flooring — floor area')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: line, matching: find.text(r'$1,026.68')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: line, matching: find.text('410.67 ft²')),
        findsOneWidget,
      );
    });

    testWidgets('shows the quantity and unit price of a Labor line', (
      tester,
    ) async {
      await showDetailed(tester);

      final line = find.byKey(DocumentPriceList.lineRowKey('hang'));
      expect(
        find.descendant(of: line, matching: find.text(r'16 h at $52.00/h')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: line, matching: find.text(r'$832.00')),
        findsOneWidget,
      );
    });

    testWidgets('shows the delivery fee in the line of its equipment', (
      tester,
    ) async {
      await showDetailed(tester);

      final line = find.byKey(DocumentPriceList.lineRowKey('excavator'));
      expect(
        find.descendant(
          of: line,
          matching: find.text(r'4 days at $145.00/day + $85.00 delivery'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('ends with the Subtotal, the Markup row and the Total', (
      tester,
    ) async {
      await showDetailed(tester);

      expect(find.byKey(DocumentPriceList.subtotalKey), findsOneWidget);
      expect(find.text(l10n.previewMarkupWithRateLabel('15')), findsOneWidget);
      expect(find.text(r'$2,902.23'), findsOneWidget);
    });

    testWidgets('reads each line as one phrase for a screen reader', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await showDetailed(tester);

      expect(
        tester.getSemantics(find.byKey(DocumentPriceList.lineRowKey('hang'))),
        matchesSemantics(label: 'Hang & finish\n\$832.00\n16 h at \$52.00/h'),
      );
      handle.dispose();
    });
  });
}
