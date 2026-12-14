import 'package:construculator/features/preview/domain/entities/preview_send_status_entity.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_top_bar.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/screenshot/font_loader.dart';

void main() {
  setUpAll(loadAppFontsAll);

  Widget makeTestableWidget(String title) => MaterialApp(
    theme: createTestTheme(),
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SizedBox(
        width: 360,
        child: PreviewTopBar(
          title: title,
          status: const PreviewSendStatus.draft(),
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
}
