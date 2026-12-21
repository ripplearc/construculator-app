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
    bool showsValidUntil = true,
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
    showsValidUntil: showsValidUntil,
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
              kind: PreviewReferenceKind.estimate,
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

    testWidgets('has no price list where none is built yet', (tester) async {
      await tester.pumpWidget(makeTestableWidget(document(list: null)));

      expect(find.text(l10n.estimateTotalLabel), findsNothing);
    });
  });
}
