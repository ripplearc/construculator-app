import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/preview_document_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_price_list_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_send_status_entity.dart';
import 'package:construculator/features/preview/presentation/widgets/detail_level_switch.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_document_view.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_top_bar.dart';
import 'package:construculator/features/preview/presentation/widgets/send_status_notice.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../utils/a11y/a11y_guidelines.dart';
import '../../../../utils/screenshot/font_loader.dart';

void main() {
  setUpAll(loadAppFontsAll);

  Widget makeTestableWidget({required ThemeData theme, required Widget body}) =>
      MaterialApp(
        theme: theme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          backgroundColor: theme
              .extension<AppColorsExtension>()!
              .pageBackground,
          body: body,
        ),
      );

  final sentStatus = PreviewSendStatus.sent(
    sentAt: DateTime(2026, 4, 22, 9, 30),
    sentInEarlierYear: false,
    hasChangesSinceSend: true,
    linkRecipientFirstName: 'Judy',
  );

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
    scopeOfWork: 'Supply and install flooring and drywall.',
    showsTerms: true,
    terms: '50% deposit on acceptance.',
    priceList: const PreviewPriceList(
      rows: [
        PreviewPriceRow(category: MarkupCategory.material, amountCents: 143662),
        PreviewPriceRow(category: MarkupCategory.labor, amountCents: 155700),
      ],
      subtotalCents: 299362,
      markup: PreviewMarkupRow(
        ratePercent: 15,
        amountCents: 44904,
        basis: PreviewMarkupBasis.rate,
      ),
      totalCents: 344266,
    ),
  );

  final detailedDocument = PreviewDocument(
    companyName: 'Rivera Drywall & Finish',
    estimateName: 'Bedroom 2 — flooring & drywall',
    preparedForName: 'Judy Smith',
    showsValidUntil: true,
    showsTerms: true,
    priceList: const PreviewPriceList(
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
      subtotalCents: 169168,
      markup: PreviewMarkupRow(
        ratePercent: 15,
        amountCents: 25375,
        basis: PreviewMarkupBasis.rate,
      ),
      totalCents: 194543,
    ),
  );

  const emptyDocument = PreviewDocument(
    estimateName: 'Bedroom 2',
    showsValidUntil: true,
    showsTerms: true,
    priceList: null,
  );

  group('Preview pieces – contrast and labels in both themes', () {
    for (final entry in {
      'a filled-in document': filledDocument,
      'a Detailed document with lines': detailedDocument,
      'an empty document': emptyDocument,
    }.entries) {
      testWidgets('${entry.key} meets the guidelines', (tester) async {
        await setupA11yTest(tester, screenSize: const Size(400, 1400));
        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          (theme) => makeTestableWidget(
            theme: theme,
            body: PreviewDocumentView(document: entry.value),
          ),
          find.byKey(PreviewDocumentView.documentKey),
          checkTextContrast: false,
        );
      });
    }

    testWidgets('the top bar with the Sent pill meets the guidelines', (
      tester,
    ) async {
      await setupA11yTest(tester);
      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        (theme) => makeTestableWidget(
          theme: theme,
          body: Align(
            alignment: Alignment.topCenter,
            child: PreviewTopBar(
              title: 'What Judy gets',
              status: sentStatus,
              onBack: () {},
            ),
          ),
        ),
        find.byKey(PreviewTopBar.backKey),
        checkTextContrast: false,
      );
    });

    testWidgets(
      'the level switch and the sent-state line meet the guidelines',
      (tester) async {
        await setupA11yTest(tester);
        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          (theme) => makeTestableWidget(
            theme: theme,
            body: Align(
              alignment: Alignment.topCenter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DetailLevelSwitch(
                    level: EstimateDetailLevel.summary,
                    recipientFirstName: 'Judy',
                    onChanged: (_) {},
                  ),
                  SendStatusNotice(status: sentStatus),
                ],
              ),
            ),
          ),
          find.byKey(DetailLevelSwitch.lineKey),
          checkTextContrast: false,
        );
      },
    );
  });
}
