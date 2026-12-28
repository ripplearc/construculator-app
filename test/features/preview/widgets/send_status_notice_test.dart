import 'package:construculator/features/preview/domain/entities/preview_send_status_entity.dart';
import 'package:construculator/features/preview/presentation/widgets/send_status_notice.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/screenshot/font_loader.dart';

void main() {
  final l10n = AppLocalizationsEn();

  setUpAll(loadAppFontsAll);

  Widget makeTestableWidget(PreviewSendStatus status) => MaterialApp(
    theme: createTestTheme(),
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: SendStatusNotice(status: status)),
  );

  testWidgets('a draft has no line', (tester) async {
    await tester.pumpWidget(
      makeTestableWidget(const PreviewSendStatus.draft()),
    );

    expect(find.byKey(SendStatusNotice.noticeKey), findsNothing);
  });

  testWidgets('an unchanged estimate names the day it was sent', (
    tester,
  ) async {
    await tester.pumpWidget(
      makeTestableWidget(
        PreviewSendStatus.sent(
          sentAt: DateTime(2026, 4, 22),
          sentInEarlierYear: false,
          hasChangesSinceSend: false,
        ),
      ),
    );

    expect(find.text(l10n.previewNoChangesSinceSend('Apr 22')), findsOneWidget);
  });

  testWidgets('a send in an earlier year adds the year', (tester) async {
    await tester.pumpWidget(
      makeTestableWidget(
        PreviewSendStatus.sent(
          sentAt: DateTime(2025, 4, 22),
          sentInEarlierYear: true,
          hasChangesSinceSend: false,
        ),
      ),
    );

    expect(
      find.text(l10n.previewNoChangesSinceSend('Apr 22, 2025')),
      findsOneWidget,
    );
  });

  testWidgets('a changed estimate names the one person who has the link', (
    tester,
  ) async {
    await tester.pumpWidget(
      makeTestableWidget(
        PreviewSendStatus.sent(
          sentAt: DateTime(2026, 4, 22),
          sentInEarlierYear: false,
          hasChangesSinceSend: true,
          linkRecipientFirstName: 'Judy',
        ),
      ),
    );

    expect(
      find.text(l10n.previewChangedAfterSendNamed('Judy')),
      findsOneWidget,
    );
  });

  testWidgets('a changed estimate with no one person to name says no one', (
    tester,
  ) async {
    await tester.pumpWidget(
      makeTestableWidget(
        PreviewSendStatus.sent(
          sentAt: DateTime(2026, 4, 22),
          sentInEarlierYear: false,
          hasChangesSinceSend: true,
        ),
      ),
    );

    expect(find.text(l10n.previewChangedAfterSendNoOne), findsOneWidget);
  });

  testWidgets('a screen reader announces the line when it changes', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      makeTestableWidget(
        PreviewSendStatus.sent(
          sentAt: DateTime(2026, 4, 22),
          sentInEarlierYear: false,
          hasChangesSinceSend: true,
        ),
      ),
    );

    expect(
      tester.getSemantics(find.byKey(SendStatusNotice.noticeKey)),
      isSemantics(label: l10n.previewChangedAfterSendNoOne, isLiveRegion: true),
    );
    semantics.dispose();
  });
}
