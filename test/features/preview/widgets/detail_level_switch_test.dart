import 'package:construculator/features/preview/presentation/widgets/detail_level_switch.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/screenshot/font_loader.dart';

void main() {
  final l10n = AppLocalizationsEn();

  setUpAll(loadAppFontsAll);

  Widget makeTestableWidget({
    required EstimateDetailLevel level,
    String? recipientFirstName,
    ValueChanged<EstimateDetailLevel>? onChanged,
  }) => MaterialApp(
    theme: createTestTheme(),
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: DetailLevelSwitch(
        level: level,
        recipientFirstName: recipientFirstName,
        onChanged: onChanged ?? (_) {},
      ),
    ),
  );

  Future<void> expectLine(
    WidgetTester tester,
    EstimateDetailLevel level,
    String? name,
    String line,
  ) async {
    await tester.pumpWidget(
      makeTestableWidget(level: level, recipientFirstName: name),
    );
    expect(find.text(line), findsOneWidget);
  }

  testWidgets('a named client gets the lines that name them', (tester) async {
    await expectLine(
      tester,
      EstimateDetailLevel.detailed,
      'Judy',
      l10n.previewLevelLineDetailedNamed('Judy'),
    );
    await expectLine(
      tester,
      EstimateDetailLevel.summary,
      'Judy',
      l10n.previewLevelLineSummaryNamed('Judy'),
    );
    await expectLine(
      tester,
      EstimateDetailLevel.quantities,
      'Judy',
      l10n.previewLevelLineQuantitiesNamed('Judy'),
    );
  });

  testWidgets('with no name the lines name nobody', (tester) async {
    await expectLine(
      tester,
      EstimateDetailLevel.detailed,
      null,
      l10n.previewLevelLineDetailedUnnamed,
    );
    await expectLine(
      tester,
      EstimateDetailLevel.summary,
      null,
      l10n.previewLevelLineSummaryUnnamed,
    );
    await expectLine(
      tester,
      EstimateDetailLevel.quantities,
      null,
      l10n.previewLevelLineQuantitiesUnnamed,
    );
  });

  testWidgets('a tap on each button reports its level', (tester) async {
    final tapped = <EstimateDetailLevel>[];
    await tester.pumpWidget(
      makeTestableWidget(
        level: EstimateDetailLevel.summary,
        onChanged: tapped.add,
      ),
    );

    await tester.tap(
      find.byKey(DetailLevelSwitch.segmentKey(EstimateDetailLevel.detailed)),
    );
    await tester.tap(
      find.byKey(DetailLevelSwitch.segmentKey(EstimateDetailLevel.quantities)),
    );

    expect(tapped, [
      EstimateDetailLevel.detailed,
      EstimateDetailLevel.quantities,
    ]);
  });

  testWidgets('a tap on the chosen button reports nothing', (tester) async {
    final tapped = <EstimateDetailLevel>[];
    await tester.pumpWidget(
      makeTestableWidget(
        level: EstimateDetailLevel.summary,
        onChanged: tapped.add,
      ),
    );

    await tester.tap(
      find.byKey(DetailLevelSwitch.segmentKey(EstimateDetailLevel.summary)),
    );

    expect(tapped, isEmpty);
  });
}
