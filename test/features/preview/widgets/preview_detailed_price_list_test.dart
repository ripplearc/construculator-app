import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/preview_document_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_price_list_entity.dart';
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

  Widget makeTestableWidget(PreviewDocument document) => MaterialApp(
    theme: createTestTheme(),
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: PreviewDocumentView(document: document)),
  );

  PreviewDocument document({required PreviewPriceList list}) => PreviewDocument(
    companyName: null,
    estimateName: 'Bedroom 2 — flooring & drywall',
    preparedForName: null,
    reference: null,
    showsValidUntil: true,
    validUntil: null,
    scopeOfWork: null,
    showsTerms: true,
    terms: null,
    priceList: list,
  );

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

    testWidgets('keeps the amounts of a category and its lines whole at the '
        'largest text size', (tester) async {
      tester.view.physicalSize = const Size(390, 4800);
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
                    category: MarkupCategory.material,
                    amountCents: 256975306,
                    lines: [
                      PreviewPriceLine(
                        id: 'paint',
                        name: 'Paint',
                        quantity: 3,
                        quantityUnit: 'gal',
                        amountCents: 143662,
                        unitPriceCents: null,
                        rateUnit: '',
                        deliveryFeeCents: null,
                      ),
                    ],
                  ),
                ],
                subtotalCents: null,
                markup: null,
                totalCents: 100,
              ),
            ),
          ),
        ),
      );

      for (final amount in [r'$2,569,753.06', r'$1,436.62']) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text(amount),
        );
        expect(
          paragraph.size.width,
          greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity)),
          reason: '$amount is cut or broken',
        );
      }
      expect(tester.takeException(), isNull);
    });

    for (final (width, categoryCents, lineCents, category, line) in [
      (320.0, 1026681, 1026681, r'$10,266.81', r'$10,266.81'),
      (320.0, 12345678, 12345679, r'$123,456.78', r'$123,456.79'),
      (320.0, 66500, 66500, r'$665.00', r'$665.00'),
      (390.0, 66500, 66500, r'$665.00', r'$665.00'),
    ]) {
      testWidgets('breaks no word and no amount at $width dp and the largest '
          'text size, with $line', (tester) async {
        tester.view.physicalSize = Size(width, 4800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(3)),
            child: makeTestableWidget(
              document(
                list: PreviewPriceList(
                  rows: [
                    PreviewPriceRow(
                      category: MarkupCategory.equipment,
                      amountCents: categoryCents,
                      lines: [
                        PreviewPriceLine(
                          id: 'lift',
                          name: 'Mini lift rental',
                          quantity: 4,
                          quantityUnit: 'days',
                          amountCents: lineCents,
                          unitPriceCents: null,
                          rateUnit: '',
                          deliveryFeeCents: null,
                        ),
                      ],
                    ),
                  ],
                  subtotalCents: null,
                  markup: null,
                  totalCents: 100,
                ),
              ),
            ),
          ),
        );

        final band = find.byKey(
          DocumentPriceList.categoryBandKey(MarkupCategory.equipment),
        );
        final row = find.byKey(DocumentPriceList.lineRowKey('lift'));
        for (final (scope, name, amount) in [
          (band, l10n.costSectionEquipment, category),
          (row, 'Mini lift rental', line),
        ]) {
          Finder inScope(String text) =>
              find.descendant(of: scope, matching: find.text(text));
          final amountText = tester.renderObject<RenderParagraph>(
            inScope(amount),
          );
          final nameText = tester.renderObject<RenderParagraph>(inScope(name));
          expect(
            amountText.size.width,
            greaterThanOrEqualTo(
              amountText.getMaxIntrinsicWidth(double.infinity),
            ),
            reason: '$amount is cut or broken',
          );
          expect(
            nameText.size.width,
            greaterThanOrEqualTo(
              nameText.getMinIntrinsicWidth(double.infinity),
            ),
            reason: '$name is broken inside a word',
          );
          final drawn = tester.getRect(inScope(amount));
          final bounds = tester.getRect(scope);
          expect(
            drawn.left,
            greaterThanOrEqualTo(bounds.left + CoreSpacing.space5),
          );
          expect(drawn.right, closeTo(bounds.right - CoreSpacing.space5, 0.01));
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('puts an amount that needs more than half of the width under '
        'its name, also when the name is short', (tester) async {
      tester.view.physicalSize = const Size(390, 4800);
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
                    category: MarkupCategory.material,
                    amountCents: 143662,
                    lines: [
                      PreviewPriceLine(
                        id: 'nail',
                        name: 'Nail',
                        quantity: 3,
                        quantityUnit: 'lb',
                        amountCents: 143662,
                        unitPriceCents: null,
                        rateUnit: '',
                        deliveryFeeCents: null,
                      ),
                    ],
                  ),
                ],
                subtotalCents: null,
                markup: null,
                totalCents: 100,
              ),
            ),
          ),
        ),
      );

      final line = find.byKey(DocumentPriceList.lineRowKey('nail'));
      Finder inLine(String text) =>
          find.descendant(of: line, matching: find.text(text));
      final row = tester.getRect(line).deflate(CoreSpacing.space5);
      final name = tester.renderObject<RenderParagraph>(inLine('Nail'));
      final amount = tester.renderObject<RenderParagraph>(inLine(r'$1,436.62'));
      expect(
        name.getMaxIntrinsicWidth(double.infinity) +
            CoreSpacing.space4 +
            amount.size.width,
        lessThan(row.width),
        reason: 'both would fit in one row',
      );
      expect(
        tester.getTopLeft(inLine(r'$1,436.62')).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(inLine('Nail')).dy),
      );
    });

    testWidgets('keeps a name and its amount side by side at the normal size', (
      tester,
    ) async {
      await showDetailed(tester);

      final line = find.byKey(DocumentPriceList.lineRowKey('hang'));
      final name = find.descendant(
        of: line,
        matching: find.text('Hang & finish'),
      );
      final amount = find.descendant(of: line, matching: find.text(r'$832.00'));
      expect(tester.getTopLeft(amount).dy, tester.getTopLeft(name).dy);
    });

    testWidgets('puts 20 dp above each heading and 8 dp under it', (
      tester,
    ) async {
      await showDetailed(tester);

      for (final category in MarkupCategory.values) {
        final band = find.byKey(DocumentPriceList.categoryBandKey(category));
        final label = find.descendant(
          of: band,
          matching: find.byType(RichText),
        );
        final bounds = tester.getRect(band);
        for (final element in label.evaluate()) {
          final text = tester.getRect(find.byWidget(element.widget));
          expect(text.top - bounds.top, CoreSpacing.space5);
          expect(bounds.bottom - text.bottom, CoreSpacing.space2);
        }
      }
    });

    testWidgets('prints the second line of a row in the body grey', (
      tester,
    ) async {
      await showDetailed(tester);

      final detail = tester.widget<Text>(find.text(r'16 h at $52.00/h'));
      expect(detail.style!.color, colors.textBody);
    });

    for (final (level, list, width) in [
      ('Detailed', detailedList, 1.0),
      (
        'Summary',
        const PreviewPriceList(
          rows: [
            PreviewPriceRow(category: MarkupCategory.labor, amountCents: 100),
          ],
          subtotalCents: 100,
          markup: null,
          totalCents: 100,
        ),
        2.0,
      ),
    ]) {
      testWidgets('draws the line above the Subtotal $width dp on $level', (
        tester,
      ) async {
        await tester.pumpWidget(makeTestableWidget(document(list: list)));

        final row = tester.widget<DecoratedBox>(
          find.descendant(
            of: find.byKey(DocumentPriceList.subtotalKey, skipOffstage: false),
            matching: find.byType(DecoratedBox, skipOffstage: false),
          ),
        );
        final border = (row.decoration as BoxDecoration).border! as Border;
        expect(border.top.width, width);
      });
    }

    testWidgets('puts the lines of a category about 60 dp apart', (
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
      expect(pitch, inInclusiveRange(58, 64));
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
