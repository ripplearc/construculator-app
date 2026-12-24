import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/preview_document_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_price_list_entity.dart';
import 'package:construculator/features/preview/presentation/widgets/document_letterhead.dart';
import 'package:construculator/features/preview/presentation/widgets/document_price_list.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_document_view.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/screenshot/font_loader.dart';

void main() {
  final l10n = AppLocalizationsEn();
  final colors = createTestTheme().extension<AppColorsExtension>()!;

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

  group('the look of the document', () {
    testWidgets('paints the border in front of the bands and the text', (
      tester,
    ) async {
      await tester.pumpWidget(makeTestableWidget(document()));

      final sheet = tester.widget<DecoratedBox>(
        find.byKey(PreviewDocumentView.sheetKey),
      );
      expect(sheet.position, DecorationPosition.foreground);
      expect(
        (sheet.decoration as BoxDecoration).border,
        Border.all(color: colors.lineLight),
      );
    });

    testWidgets('draws the rule under the estimate name in the dark blue', (
      tester,
    ) async {
      await tester.pumpWidget(makeTestableWidget(document()));

      expect(
        tester.widget<ColoredBox>(find.byKey(DocumentLetterhead.ruleKey)).color,
        colors.iconDark,
      );
    });

    testWidgets('closes the client band and the Total with a grey line', (
      tester,
    ) async {
      await tester.pumpWidget(makeTestableWidget(document()));

      final band = tester.widget<DecoratedBox>(
        find.byKey(DocumentLetterhead.clientBandKey),
      );
      final total = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byKey(DocumentPriceList.totalKey),
          matching: find.byType(DecoratedBox),
        ),
      );
      for (final box in [band, total]) {
        expect(
          (box.decoration as BoxDecoration).border,
          Border(bottom: BorderSide(color: colors.lineLight)),
        );
      }
    });

    testWidgets(
      'sets the letterhead and the text blocks in the storyboard sizes',
      (tester) async {
        await tester.pumpWidget(
          makeTestableWidget(
            document(
              preparedForName: 'Judy Smith',
              scopeOfWork: 'Supply and install flooring.',
              terms: '50% deposit on acceptance.',
            ),
          ),
        );

        TextStyle? styleOf(Key key) =>
            tester.widget<Text>(find.byKey(key)).style;
        TextStyle? blockText(Key key, String text) => tester
            .widget<Text>(
              find.descendant(of: find.byKey(key), matching: find.text(text)),
            )
            .style;
        final estimateName = styleOf(DocumentLetterhead.estimateNameKey)!;
        final preparedFor = styleOf(DocumentLetterhead.preparedForNameKey)!;
        final validUntil = styleOf(DocumentLetterhead.validUntilKey)!;
        final scopeHeading = blockText(
          PreviewDocumentView.scopeKey,
          l10n.previewScopeHeading,
        )!;
        final scopeBody = blockText(
          PreviewDocumentView.scopeKey,
          'Supply and install flooring.',
        )!;
        final termsBody = blockText(
          PreviewDocumentView.termsKey,
          '50% deposit on acceptance.',
        )!;
        expect(estimateName.fontWeight, FontWeight.w400);
        expect(preparedFor.fontWeight, FontWeight.w500);
        expect(validUntil.fontWeight, FontWeight.w500);
        expect(preparedFor.fontSize, estimateName.fontSize);
        expect(validUntil.fontSize, estimateName.fontSize);
        expect(scopeBody.fontSize, estimateName.fontSize);
        expect(scopeHeading.fontSize, lessThan(scopeBody.fontSize!));
        expect(termsBody.fontSize, scopeHeading.fontSize);
      },
    );

    testWidgets('draws the dashed underline of a placeholder in grey', (
      tester,
    ) async {
      await tester.pumpWidget(makeTestableWidget(document()));

      final placeholder = tester.widget<Text>(
        find.text(l10n.previewScopePlaceholder),
      );
      expect(placeholder.style!.decorationColor, colors.lineLight);
      expect(placeholder.style!.decorationStyle, TextDecorationStyle.dashed);
    });
  });

  group('the Subtotal and Markup rows', () {
    const withMarkup = PreviewPriceList(
      rows: [
        PreviewPriceRow(category: MarkupCategory.material, amountCents: 100),
      ],
      subtotalCents: 100,
      markup: PreviewMarkupRow(
        ratePercent: 10,
        amountCents: 10,
        basis: PreviewMarkupBasis.rate,
      ),
      totalCents: 110,
    );

    BoxBorder? borderOf(WidgetTester tester, Key rowKey) =>
        (tester
                    .widget<DecoratedBox>(
                      find.descendant(
                        of: find.byKey(rowKey),
                        matching: find.byType(DecoratedBox),
                      ),
                    )
                    .decoration
                as BoxDecoration)
            .border;

    testWidgets('have a thick line above Subtotal and none between the two', (
      tester,
    ) async {
      await tester.pumpWidget(makeTestableWidget(document(list: withMarkup)));

      final subtotal =
          borderOf(tester, DocumentPriceList.subtotalKey)! as Border;
      final markup = borderOf(tester, DocumentPriceList.markupKey)! as Border;
      final category =
          borderOf(
                tester,
                DocumentPriceList.categoryRowKey(MarkupCategory.material),
              )!
              as Border;
      expect(subtotal.top.width, greaterThan(category.bottom.width));
      expect(subtotal.bottom, BorderSide.none);
      expect(markup.top, BorderSide.none);
      expect(markup.bottom, BorderSide(color: colors.lineLight));
    });

    testWidgets('use a smaller label, and only the Subtotal amount is grey', (
      tester,
    ) async {
      await tester.pumpWidget(makeTestableWidget(document(list: withMarkup)));

      TextStyle? styleOf(Key rowKey, String text) => tester
          .widget<Text>(
            find.descendant(of: find.byKey(rowKey), matching: find.text(text)),
          )
          .style;
      final categoryLabel = styleOf(
        DocumentPriceList.categoryRowKey(MarkupCategory.material),
        l10n.costSectionMaterials,
      );
      final subtotalLabel = styleOf(
        DocumentPriceList.subtotalKey,
        l10n.previewSubtotalLabel,
      );
      expect(subtotalLabel!.fontSize, lessThan(categoryLabel!.fontSize!));
      expect(
        styleOf(DocumentPriceList.subtotalKey, r'$1.00')!.color,
        colors.textBody,
      );
      expect(
        styleOf(DocumentPriceList.markupKey, r'$0.10')!.color,
        colors.textHeadline,
      );
    });

    testWidgets('use the storyboard sizes and weights', (tester) async {
      await tester.pumpWidget(makeTestableWidget(document(list: withMarkup)));

      TextStyle? styleOf(Key rowKey, String text) => tester
          .widget<Text>(
            find.descendant(of: find.byKey(rowKey), matching: find.text(text)),
          )
          .style;
      final categoryKey = DocumentPriceList.categoryRowKey(
        MarkupCategory.material,
      );
      final categoryLabel = styleOf(categoryKey, l10n.costSectionMaterials)!;
      final categoryAmount = styleOf(categoryKey, r'$1.00')!;
      final subtotalLabel = styleOf(
        DocumentPriceList.subtotalKey,
        l10n.previewSubtotalLabel,
      )!;
      final subtotalAmount = styleOf(DocumentPriceList.subtotalKey, r'$1.00')!;
      final markupLabel = styleOf(
        DocumentPriceList.markupKey,
        l10n.previewMarkupWithRateLabel('10'),
      )!;
      final markupAmount = styleOf(DocumentPriceList.markupKey, r'$0.10')!;
      final totalLabel = styleOf(
        DocumentPriceList.totalKey,
        l10n.estimateTotalLabel,
      )!;
      final totalAmount = styleOf(DocumentPriceList.totalKey, r'$1.10')!;

      expect(categoryLabel.fontWeight, FontWeight.w500);
      expect(subtotalLabel.fontWeight, FontWeight.w500);
      expect(markupLabel.fontWeight, FontWeight.w500);
      expect(subtotalLabel.fontSize, markupLabel.fontSize);
      expect(markupAmount.fontSize, categoryAmount.fontSize);
      expect(markupAmount.fontSize, greaterThan(subtotalAmount.fontSize!));
      expect(totalLabel.fontWeight, FontWeight.w400);
      expect(totalLabel.fontSize, subtotalLabel.fontSize);
      expect(totalAmount.fontSize, greaterThan(categoryAmount.fontSize!));
    });
  });

  group('a markup per category', () {
    testWidgets('prints "Markup · Per category" and the rate of each category', (
      tester,
    ) async {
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
              subtotalCents: 100000,
              markup: PreviewMarkupRow(
                ratePercent: null,
                amountCents: 39998,
                basis: PreviewMarkupBasis.perCategory,
                categoryRates: [
                  PreviewCategoryRate.percent(
                    category: MarkupCategory.material,
                    percent: 20,
                  ),
                  PreviewCategoryRate.amount(
                    category: MarkupCategory.labor,
                    amountCents: 19998,
                  ),
                  PreviewCategoryRate.percent(
                    category: MarkupCategory.equipment,
                    percent: 10,
                  ),
                ],
              ),
              totalCents: 139998,
            ),
          ),
        ),
      );

      expect(find.text(l10n.previewMarkupPerCategoryLabel), findsOneWidget);
      expect(
        find.text(
          '${l10n.previewMarkupCategoryPercent(l10n.costSectionMaterials, '20')}'
          '${l10n.previewMarkupCategorySeparator}'
          '${l10n.previewMarkupCategoryAmount(l10n.costSectionLabor, r'$199.98')}'
          '${l10n.previewMarkupCategorySeparator}'
          '${l10n.previewMarkupCategoryPercent(l10n.costSectionEquipment, '10')}',
        ),
        findsOneWidget,
      );
      expect(find.text(r'$399.98'), findsOneWidget);
    });

    testWidgets('a markup of one rate has no line of category rates', (
      tester,
    ) async {
      await tester.pumpWidget(
        makeTestableWidget(
          document(
            list: const PreviewPriceList(
              rows: [
                PreviewPriceRow(
                  category: MarkupCategory.material,
                  amountCents: 100,
                ),
              ],
              subtotalCents: 100,
              markup: PreviewMarkupRow(
                ratePercent: 10,
                amountCents: 10,
                basis: PreviewMarkupBasis.rate,
              ),
              totalCents: 110,
            ),
          ),
        ),
      );

      expect(find.text(l10n.previewMarkupPerCategoryLabel), findsNothing);
      expect(find.text(l10n.previewMarkupWithRateLabel('10')), findsOneWidget);
    });
  });

  group('the Quantities level', () {
    final sentAt = DateTime(2026, 4, 22, 9, 30);

    testWidgets('names the reference a scope and leaves Valid until out', (
      tester,
    ) async {
      await tester.pumpWidget(
        makeTestableWidget(
          document(
            showsValidUntil: false,
            reference: PreviewReference(
              number: 1042,
              sentAt: sentAt,
              kind: PreviewReferenceKind.scope,
            ),
            validUntil: DateTime(2026, 5, 22),
            list: null,
          ),
        ),
      );

      expect(
        find.text(l10n.previewScopeReferenceLine('1042', 'Apr 22, 2026')),
        findsOneWidget,
      );
      expect(find.text(l10n.previewValidUntilLabel), findsNothing);
      expect(find.byKey(DocumentLetterhead.validUntilKey), findsNothing);
    });

    testWidgets('an estimate reference keeps the word Estimate', (
      tester,
    ) async {
      await tester.pumpWidget(
        makeTestableWidget(
          document(
            reference: PreviewReference(
              number: 1042,
              sentAt: sentAt,
              kind: PreviewReferenceKind.estimate,
            ),
          ),
        ),
      );

      expect(
        find.text(l10n.previewReferenceLine('1042', 'Apr 22, 2026')),
        findsOneWidget,
      );
      expect(find.text(l10n.previewValidUntilLabel), findsOneWidget);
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
              markup: PreviewMarkupRow(
                ratePercent: 15,
                amountCents: 55096,
                basis: PreviewMarkupBasis.rate,
              ),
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
        markup: PreviewMarkupRow(
          ratePercent: rate,
          amountCents: 10,
          basis: PreviewMarkupBasis.rate,
        ),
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

    testWidgets('keeps every amount on one line at the largest text size', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: makeTestableWidget(
            document(
              list: const PreviewPriceList(
                rows: [
                  PreviewPriceRow(
                    category: MarkupCategory.material,
                    amountCents: 165423,
                  ),
                  PreviewPriceRow(
                    category: MarkupCategory.labor,
                    amountCents: 179060,
                  ),
                  PreviewPriceRow(
                    category: MarkupCategory.equipment,
                    amountCents: 420958,
                  ),
                ],
                subtotalCents: 420958,
                markup: PreviewMarkupRow(
                  ratePercent: 15,
                  amountCents: 63143,
                  basis: PreviewMarkupBasis.rate,
                ),
                totalCents: 484101,
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      for (final amount in [
        r'$1,654.23',
        r'$1,790.60',
        r'$4,209.58',
        r'$631.43',
        r'$4,841.01',
      ]) {
        final paragraphs = find.text(amount);
        expect(paragraphs, findsWidgets, reason: amount);
        for (final element in paragraphs.evaluate()) {
          final paragraph = element.renderObject! as RenderParagraph;
          final oneLine = TextPainter(
            text: paragraph.text,
            textDirection: TextDirection.ltr,
            textScaler: paragraph.textScaler,
          )..layout();
          expect(
            paragraph.size.height,
            oneLine.height,
            reason: '$amount broke inside itself',
          );
        }
      }
    });

    testWidgets('puts the amount under the label when both do not fit', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 3600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(3)),
          child: makeTestableWidget(
            document(
              list: const PreviewPriceList(
                rows: [
                  PreviewPriceRow(
                    category: MarkupCategory.equipment,
                    amountCents: 420958,
                  ),
                ],
                subtotalCents: null,
                markup: null,
                totalCents: 420958,
              ),
            ),
          ),
        ),
      );
      final row = find.byKey(
        DocumentPriceList.categoryRowKey(MarkupCategory.equipment),
      );

      expect(
        tester
            .getTopLeft(
              find.descendant(of: row, matching: find.text(r'$4,209.58')),
            )
            .dy,
        greaterThanOrEqualTo(
          tester
              .getBottomLeft(
                find.descendant(
                  of: row,
                  matching: find.text(l10n.costSectionEquipment),
                ),
              )
              .dy,
        ),
      );
    });

    testWidgets('keeps the label and the amount side by side when they fit', (
      tester,
    ) async {
      await tester.pumpWidget(makeTestableWidget(document()));
      final row = find.byKey(
        DocumentPriceList.categoryRowKey(MarkupCategory.equipment),
      );

      expect(
        tester
            .getTopLeft(
              find.descendant(of: row, matching: find.text(r'$764.75')),
            )
            .dy,
        tester
            .getTopLeft(
              find.descendant(
                of: row,
                matching: find.text(l10n.costSectionEquipment),
              ),
            )
            .dy,
      );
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
      markup: PreviewMarkupRow(
        ratePercent: 15,
        amountCents: 37855,
        basis: PreviewMarkupBasis.rate,
      ),
      totalCents: 290223,
    );

    Future<void> showDetailed(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(makeTestableWidget(document(list: detailedList)));
    }

    testWidgets('puts a heading on each category with lines', (tester) async {
      await showDetailed(tester);

      for (final category in MarkupCategory.values) {
        expect(
          find.byKey(DocumentPriceList.categoryBandKey(category)),
          findsOneWidget,
          reason: category.name,
        );
      }
    });

    testWidgets('has no fill on the heading and a grey category total', (
      tester,
    ) async {
      await showDetailed(tester);

      final band = find.byKey(
        DocumentPriceList.categoryBandKey(MarkupCategory.material),
      );
      expect(
        find.descendant(of: band, matching: find.byType(ColoredBox)),
        findsNothing,
      );
      final total = tester.widget<Text>(
        find.descendant(of: band, matching: find.text(r'$1,026.68')),
      );
      expect(total.style!.color, colors.textBody);
    });

    testWidgets(
      'prints a line with no divider, name and amount the same size',
      (tester) async {
        await showDetailed(tester);

        final line = find.byKey(DocumentPriceList.lineRowKey('hang'));
        expect(
          find.descendant(of: line, matching: find.byType(DecoratedBox)),
          findsNothing,
        );
        final name = tester.widget<Text>(
          find.descendant(of: line, matching: find.text('Hang & finish')),
        );
        final amount = tester.widget<Text>(
          find.descendant(of: line, matching: find.text(r'$832.00')),
        );
        expect(amount.style!.fontSize, name.style!.fontSize);
        expect(amount.style!.fontWeight, FontWeight.w600);
        expect(name.style!.fontWeight, isNot(FontWeight.w600));
      },
    );

    testWidgets('puts the lines of a category about 82 px apart', (
      tester,
    ) async {
      PreviewPriceLine line(String id) => PreviewPriceLine(
        id: id,
        name: 'Line $id',
        quantity: 4,
        quantityUnit: 'h',
        amountCents: 6000,
        unitPriceCents: 1500,
        rateUnit: 'h',
        deliveryFeeCents: null,
      );
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        makeTestableWidget(
          document(
            list: PreviewPriceList(
              rows: [
                PreviewPriceRow(
                  category: MarkupCategory.labor,
                  amountCents: 12000,
                  lines: [line('first'), line('second')],
                ),
              ],
              subtotalCents: null,
              markup: null,
              totalCents: 12000,
            ),
          ),
        ),
      );

      final pitch =
          tester
              .getTopLeft(find.byKey(DocumentPriceList.lineRowKey('second')))
              .dy -
          tester
              .getTopLeft(find.byKey(DocumentPriceList.lineRowKey('first')))
              .dy;
      expect(pitch, inInclusiveRange(80, 86));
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

    testWidgets('sets the category band and the line in the storyboard sizes', (
      tester,
    ) async {
      await showDetailed(tester);

      TextStyle? styleIn(Finder scope, String text) => tester
          .widget<Text>(find.descendant(of: scope, matching: find.text(text)))
          .style;
      final band = find.byKey(
        DocumentPriceList.categoryBandKey(MarkupCategory.material),
      );
      final line = find.byKey(DocumentPriceList.lineRowKey('flooring'));
      final bandLabel = styleIn(band, l10n.costSectionMaterials)!;
      final lineName = styleIn(line, 'Flooring — floor area')!;
      final lineAmount = styleIn(line, r'$1,026.68')!;
      final lineQuantity = styleIn(line, '410.67 ft²')!;

      expect(bandLabel.fontWeight, FontWeight.w600);
      expect(bandLabel.fontSize, lessThan(lineQuantity.fontSize!));
      expect(lineQuantity.fontSize, lessThan(lineName.fontSize!));
      expect(lineAmount.fontSize, lineName.fontSize);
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
