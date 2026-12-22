import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/preview_document_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_price_list_entity.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_document_view.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/screenshot/font_loader.dart';

void main() {
  const size = Size(390, 840);
  const ratio = 1.0;

  setUpAll(loadAppFontsAll);

  final filledDocument = PreviewDocument(
    companyName: 'Rivera Drywall & Finish',
    estimateName: 'Bedroom 2 — flooring & drywall',
    preparedForName: 'Judy Smith',
    reference: PreviewReference(
      number: 1042,
      sentAt: DateTime(2026, 4, 22, 9, 30),
      kind: PreviewReferenceKind.estimate,
    ),
    showsValidUntil: true,
    validUntil: DateTime(2026, 5, 22),
    scopeOfWork:
        'Supply and install engineered flooring and finish the drywall in '
        'the second bedroom.',
    showsTerms: true,
    terms: '50% deposit on acceptance. The balance is due on completion.',
    priceList: const PreviewPriceList(
      rows: [
        PreviewPriceRow(category: MarkupCategory.material, amountCents: 102668),
        PreviewPriceRow(category: MarkupCategory.labor, amountCents: 83200),
        PreviewPriceRow(category: MarkupCategory.equipment, amountCents: 58000),
      ],
      subtotalCents: 243868,
      markup: PreviewMarkupRow(
        ratePercent: 15,
        amountCents: 36580,
        basis: PreviewMarkupBasis.rate,
      ),
      totalCents: 280448,
    ),
  );

  screenshotThemeGroups('PreviewDocumentView Screenshot Tests', (
    theme,
    suffix,
  ) {
    testWidgets('a filled-in document with the markup as its own line', (
      tester,
    ) async {
      const testName = 'preview_document_filled_in';
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: PreviewDocumentView(document: filledDocument)),
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/$testName/${size.width}x${size.height}/$testName$suffix.png',
        ),
      );
    });
  });
}
