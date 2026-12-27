import 'package:construculator/features/preview/domain/entities/preview_send_status_entity.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_status_pill.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_top_bar.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/screenshot/font_loader.dart';

void main() {
  setUpAll(loadAppFontsAll);

  Widget makeTestableWidget(
    String title, {
    PreviewSendStatus status = const PreviewSendStatus.draft(),
  }) => MaterialApp(
    theme: createTestTheme(),
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SizedBox(
        width: 360,
        child: PreviewTopBar(
          title: title,
          status: status,
          onBack: () {},
        ),
      ),
    ),
  );

  testWidgets('a long title wraps and makes the bar taller, with no ellipsis', (
    tester,
  ) async {
    const longTitle =
        'What Alexandria-Montgomery gets for the whole renovation of the '
        'second floor';
    await tester.pumpWidget(makeTestableWidget('What Judy gets'));
    final shortHeight = tester.getSize(find.byType(PreviewTopBar)).height;

    await tester.pumpWidget(makeTestableWidget(longTitle));

    expect(find.text(longTitle), findsOneWidget);
    expect(
      tester.getSize(find.byType(PreviewTopBar)).height,
      greaterThan(shortHeight),
    );
    final title = tester.widget<Text>(find.byKey(PreviewTopBar.titleKey));
    expect(title.overflow, isNull);
    expect(title.maxLines, isNull);
  });

  final sentStatus = PreviewSendStatus.sent(
    sentAt: DateTime(2026, 4, 22),
    sentInEarlierYear: false,
    hasChangesSinceSend: false,
  );

  group('the status pill', () {
    testWidgets('a Draft pill is 16 dp from the right edge of the bar', (
      tester,
    ) async {
      await tester.pumpWidget(makeTestableWidget('What Judy gets'));

      expect(
        tester.getTopRight(find.byType(PreviewTopBar)).dx -
            tester.getTopRight(find.byKey(PreviewStatusPill.draftKey)).dx,
        CoreSpacing.space4,
      );
    });

    testWidgets('a Sent pill is 16 dp from the right edge of the bar', (
      tester,
    ) async {
      await tester.pumpWidget(
        makeTestableWidget('What Judy gets', status: sentStatus),
      );

      expect(
        tester.getTopRight(find.byType(PreviewTopBar)).dx -
            tester.getTopRight(find.byKey(PreviewStatusPill.sentKey)).dx,
        CoreSpacing.space4,
      );
    });

    testWidgets('the Sent pill is as tall as the Draft pill', (tester) async {
      await tester.pumpWidget(makeTestableWidget('What Judy gets'));
      final draftHeight = tester
          .getSize(find.byKey(PreviewStatusPill.draftKey))
          .height;

      await tester.pumpWidget(
        makeTestableWidget('What Judy gets', status: sentStatus),
      );

      expect(
        tester.getSize(find.byKey(PreviewStatusPill.sentKey)).height,
        draftHeight,
      );
    });

    testWidgets('the Sent pill has the 6 dp corner of the Draft pill', (
      tester,
    ) async {
      await tester.pumpWidget(
        makeTestableWidget('What Judy gets', status: sentStatus),
      );

      final box = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byKey(PreviewStatusPill.sentKey),
          matching: find.byType(DecoratedBox),
        ),
      );
      expect(
        (box.decoration as BoxDecoration).borderRadius,
        BorderRadius.circular(CoreRadius.radius6),
      );
    });
  });
}
