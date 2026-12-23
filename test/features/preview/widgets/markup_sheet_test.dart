import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/features/preview/domain/mappers/applied_markup_mapper.dart';
import 'package:construculator/features/preview/domain/repositories/kept_markup_rates_repository.dart';
import 'package:construculator/features/preview/domain/repositories/markup_lines_repository.dart';
import 'package:construculator/features/preview/presentation/bloc/markup_sheet_bloc/markup_sheet_bloc.dart';
import 'package:construculator/features/preview/presentation/widgets/markup_message_bar.dart';
import 'package:construculator/features/preview/presentation/widgets/markup_sheet.dart';
import 'package:construculator/features/preview/testing/fake_kept_markup_rates_repository.dart';
import 'package:construculator/features/preview/testing/fake_markup_lines_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/lock_status_entity.dart';
import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';
import 'package:construculator/libraries/estimation/testing/fake_cost_estimation_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../utils/screenshot/font_loader.dart';

const _lines = [
  MarkupLine(
    id: 'flooring',
    category: MarkupCategory.material,
    quantity: 410.67,
    unitPriceCents: 250,
  ),
  MarkupLine(
    id: 'paint',
    category: MarkupCategory.material,
    quantity: 3.3,
    unitPriceCents: 5200,
  ),
  MarkupLine(
    id: 'drywall',
    category: MarkupCategory.material,
    quantity: 14.575,
    unitPriceCents: 1450,
  ),
  MarkupLine(
    id: 'tape',
    category: MarkupCategory.material,
    quantity: 3,
    unitPriceCents: 900,
  ),
  MarkupLine(
    id: 'hang',
    category: MarkupCategory.labor,
    quantity: 16,
    unitPriceCents: 5200,
  ),
  MarkupLine(
    id: 'closet',
    category: MarkupCategory.labor,
    quantity: 10,
    unitPriceCents: 7250,
  ),
  MarkupLine(
    id: 'excavator',
    category: MarkupCategory.equipment,
    quantity: 4,
    unitPriceCents: 14500,
  ),
  MarkupLine(
    id: 'delivery',
    category: MarkupCategory.equipment,
    quantity: 1,
    unitPriceCents: 8500,
  ),
];

const _none = AppliedMarkup.none;
const _fifteen = AppliedMarkup(
  mode: MarkupMode.overall,
  lastOverall: PercentMarkupRate(15),
);
const _perCategory = AppliedMarkup(
  mode: MarkupMode.perCategory,
  lastOverall: PercentMarkupRate(15),
  perCategory: {
    MarkupCategory.material: PercentMarkupRate(20),
    MarkupCategory.labor: AmountMarkupRate(20000),
    MarkupCategory.equipment: PercentMarkupRate(10),
  },
);

class _TestModule extends Module {
  @override
  void binds(Injector i) {
    i.addSingleton<CostEstimationRepository>(FakeCostEstimationRepository.new);
    i.addSingleton<MarkupLinesRepository>(FakeMarkupLinesRepository.new);
    i.addSingleton<KeptMarkupRatesRepository>(
      FakeKeptMarkupRatesRepository.new,
    );
    i.add<MarkupSheetBloc>(
      () => MarkupSheetBloc(
        estimations: i(),
        lines: i(),
        keptRatesRepository: i(),
      ),
    );
  }
}

CostEstimate estimate(AppliedMarkup markup, {bool showMarkup = false}) =>
    CostEstimate(
      id: 'estimate-1',
      projectId: 'project-1',
      estimateName: 'Subfloor',
      creatorUserId: 'user-1',
      markupConfiguration: AppliedMarkupMapper.toConfiguration(markup),
      showMarkup: showMarkup,
      lockStatus: const UnlockedStatus(),
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
    );

void main() {
  final l10n = AppLocalizationsEn();
  late FakeCostEstimationRepository estimations;
  late StreamController<Either<Failure, CostEstimate>> row;
  late MarkupSheetBloc bloc;

  setUpAll(loadAppFontsAll);

  setUp(() {
    Modular.init(_TestModule());
    estimations =
        Modular.get<CostEstimationRepository>() as FakeCostEstimationRepository;
    (Modular.get<MarkupLinesRepository>() as FakeMarkupLinesRepository).lines =
        _lines;
    estimations.saveResult = Right(estimate(_none));
  });

  tearDown(() {
    unawaited(bloc.close());
    unawaited(row.close());
    Modular.destroy();
  });

  Future<void> openSheet(
    WidgetTester tester,
    AppliedMarkup markup, {
    bool showMarkup = false,
    String? clientName,
  }) async {
    row = StreamController<Either<Failure, CostEstimate>>();
    estimations.watchEstimationStream = row.stream;
    bloc = Modular.get<MarkupSheetBloc>();
    await tester.binding.setSurfaceSize(const Size(412, 917));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: createTestTheme(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BlocProvider.value(
          value: bloc,
          child: Scaffold(
            body: Column(
              children: [
                BlocBuilder<MarkupSheetBloc, MarkupSheetState>(
                  builder: (context, state) =>
                      state is MarkupSheetLoaded && state.message != null
                      ? MarkupMessageBar(message: state.message!)
                      : const SizedBox.shrink(),
                ),
                const Spacer(),
                MarkupSheet(clientName: clientName),
              ],
            ),
          ),
        ),
      ),
    );
    bloc.add(const MarkupSheetStarted('estimate-1'));
    row.add(Right(estimate(markup, showMarkup: showMarkup)));
    await tester.pump();
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
  }

  testWidgets('a new estimate opens expanded with six chips and 0% on', (
    tester,
  ) async {
    await openSheet(tester, _none);

    expect(find.text(l10n.markupNone), findsOneWidget);
    expect(find.byKey(MarkupSheet.tabsKey), findsOneWidget);
    expect(find.byKey(MarkupSheet.percentChipKey(0)), findsOneWidget);
    expect(find.byKey(MarkupSheet.percentChipKey(10)), findsOneWidget);
    expect(find.byKey(MarkupSheet.percentChipKey(15)), findsOneWidget);
    expect(find.byKey(MarkupSheet.percentChipKey(20)), findsOneWidget);
    expect(find.byKey(MarkupSheet.amountChipKey), findsOneWidget);
    expect(find.byKey(MarkupSheet.otherPercentChipKey), findsOneWidget);
    expect(find.text(l10n.markupSwitchLabel), findsOneWidget);
    expect(
      find.text(l10n.markupSentenceNoneNoName('\$3,658.62')),
      findsOneWidget,
    );
  });

  testWidgets('the sentence names the client when the document has a name', (
    tester,
  ) async {
    await openSheet(tester, _none, clientName: 'Judy');

    expect(
      find.text(l10n.markupSentenceNone('Judy', '\$3,658.62')),
      findsOneWidget,
    );
  });

  testWidgets('an estimate with a markup opens collapsed with its header', (
    tester,
  ) async {
    await openSheet(tester, _fifteen);

    expect(find.text('15% · \$550.96 in prices'), findsOneWidget);
    expect(find.byKey(MarkupSheet.tabsKey), findsNothing);
    expect(find.byKey(MarkupSheet.percentChipKey(15)), findsNothing);
  });

  testWidgets('a tap on the header switches the height both ways', (
    tester,
  ) async {
    await openSheet(tester, _fifteen);

    await tester.tap(find.byKey(MarkupSheet.headerKey));
    await tester.pump();
    expect(find.byKey(MarkupSheet.tabsKey), findsOneWidget);
    expect(find.byKey(MarkupSheet.percentChipKey(15)), findsOneWidget);

    await tester.tap(find.byKey(MarkupSheet.headerKey));
    await tester.pump();
    expect(find.byKey(MarkupSheet.tabsKey), findsNothing);
  });

  testWidgets('a drag up expands and a drag down collapses', (tester) async {
    await openSheet(tester, _fifteen);

    await tester.drag(find.byKey(MarkupSheet.headerKey), const Offset(0, -80));
    await tester.pump();
    expect(find.byKey(MarkupSheet.tabsKey), findsOneWidget);

    await tester.drag(find.byKey(MarkupSheet.headerKey), const Offset(0, 80));
    await tester.pump();
    expect(find.byKey(MarkupSheet.tabsKey), findsNothing);
  });

  testWidgets('a tiny drag does not change the height', (tester) async {
    await openSheet(tester, _none);

    await tester.drag(find.byKey(MarkupSheet.headerKey), const Offset(0, 30));
    await tester.pump();

    expect(find.byKey(MarkupSheet.tabsKey), findsOneWidget);
  });

  testWidgets('a rate chip saves the rate and shows the blue message', (
    tester,
  ) async {
    await openSheet(tester, _none);

    await tester.tap(find.byKey(MarkupSheet.percentChipKey(15)));
    await settle(tester);

    expect(estimations.savedMarkups, hasLength(1));
    expect(find.text(l10n.markupMessageRateAdded('15%')), findsOneWidget);
    expect(find.text(l10n.markupLinkBackTo('no markup')), findsOneWidget);
  });

  testWidgets('the link of the message puts the old setting back', (
    tester,
  ) async {
    await openSheet(tester, _none);
    await tester.tap(find.byKey(MarkupSheet.percentChipKey(15)));
    await settle(tester);
    row.add(Right(estimate(_fifteen)));
    await settle(tester);

    await tester.tap(find.text(l10n.markupLinkBackTo('no markup')));
    await settle(tester);

    expect(estimations.savedMarkups, hasLength(2));
    expect(find.text(l10n.markupMessageRemoved), findsOneWidget);
  });

  testWidgets('the Other % chip asks for the form on the Overall tab', (
    tester,
  ) async {
    await openSheet(tester, _none);

    await tester.tap(find.byKey(MarkupSheet.otherPercentChipKey));
    await tester.pump();

    final state = bloc.state as MarkupSheetLoaded;
    expect(state.formRequest?.mode, MarkupMode.overall);
  });

  testWidgets('Per category shows one chip per category with its rate', (
    tester,
  ) async {
    await openSheet(tester, _perCategory);
    await tester.tap(find.byKey(MarkupSheet.headerKey));
    await tester.pump();

    expect(find.bySemanticsLabel(RegExp('Materials 20%')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'Labor \$200')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Equipment 10%')), findsOneWidget);
    expect(find.byKey(MarkupSheet.percentChipKey(10)), findsNothing);
  });

  testWidgets('a category chip asks for the form at that category', (
    tester,
  ) async {
    await openSheet(tester, _perCategory);
    await tester.tap(find.byKey(MarkupSheet.headerKey));
    await tester.pump();

    await tester.tap(find.byKey(MarkupSheet.categoryChipKey('labor')));
    await tester.pump();

    final state = bloc.state as MarkupSheetLoaded;
    expect(state.formRequest?.focusCategory, MarkupCategory.labor);
  });

  testWidgets('at 0% a tap on the switch saves nothing', (tester) async {
    await openSheet(tester, _none);

    await tester.tap(find.byKey(MarkupSheet.switchKey), warnIfMissed: false);
    await tester.pump();

    expect(estimations.savedShowMarkups, isEmpty);
  });

  testWidgets('the disabled switch is still announced with its label', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await openSheet(tester, _none);

    final node = tester.getSemantics(find.byKey(MarkupSheet.switchKey));
    expect(node.label, contains(l10n.markupSwitchLabel));
    expect(node.flagsCollection.isEnabled, Tristate.isFalse);
    handle.dispose();
  });

  testWidgets('with a markup the switch announces its label and state', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await openSheet(tester, _fifteen);
    await tester.tap(find.byKey(MarkupSheet.headerKey));
    await tester.pump();

    final node = tester.getSemantics(find.byKey(MarkupSheet.switchKey));
    expect(node.label, contains(l10n.markupSwitchLabel));
    expect(node.flagsCollection.isEnabled, Tristate.isTrue);
    handle.dispose();
  });

  testWidgets('with a markup a tap on the switch saves it', (tester) async {
    await openSheet(tester, _fifteen);
    await tester.tap(find.byKey(MarkupSheet.headerKey));
    await tester.pump();

    await tester.tap(find.byKey(MarkupSheet.switchKey));
    await settle(tester);

    expect(estimations.savedShowMarkups, [true]);
  });

  testWidgets('the close X of the message removes it', (tester) async {
    await openSheet(tester, _none);
    await tester.tap(find.byKey(MarkupSheet.percentChipKey(15)));
    await settle(tester);
    expect(find.byKey(MarkupMessageBar.barKey), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(l10n.closeLabel));
    await settle(tester);

    expect(find.byKey(MarkupMessageBar.barKey), findsNothing);
  });

  testWidgets('a failed save shows the error message with Try again', (
    tester,
  ) async {
    await openSheet(tester, _none);
    estimations.saveResult = Left(ServerFailure());

    await tester.tap(find.byKey(MarkupSheet.percentChipKey(15)));
    await settle(tester);

    expect(find.text(l10n.markupMessageSaveFailed), findsOneWidget);
    expect(find.text(l10n.markupLinkTryAgain), findsOneWidget);
  });

  group('the look of the sheet', () {
    final colors = createTestTheme().extension<AppColorsExtension>()!;

    testWidgets('has round top corners and the page background', (
      tester,
    ) async {
      await openSheet(tester, _none);

      final box = tester.widget<DecoratedBox>(find.byKey(MarkupSheet.sheetKey));
      final decoration = box.decoration as BoxDecoration;
      expect(
        decoration.borderRadius,
        const BorderRadius.vertical(top: Radius.circular(28)),
      );
      expect(decoration.color, colors.pageBackground);
    });

    testWidgets('shows the header value in the link colour with an arrow', (
      tester,
    ) async {
      await openSheet(tester, _none);

      expect(
        tester
            .widget<Text>(find.byKey(MarkupSheet.headerValueKey))
            .style
            ?.color,
        colors.textLink,
      );
      expect(
        tester
            .widget<CoreIconWidget>(find.byKey(MarkupSheet.headerArrowKey))
            .icon,
        CoreMaterialIcons.arrowDown,
      );
    });

    testWidgets('points the arrow up when the sheet is collapsed', (
      tester,
    ) async {
      await openSheet(tester, _fifteen);

      expect(
        tester
            .widget<CoreIconWidget>(find.byKey(MarkupSheet.headerArrowKey))
            .icon,
        CoreMaterialIcons.arrowUp,
      );
    });

    testWidgets('greys the switch label at 0% and darkens it otherwise', (
      tester,
    ) async {
      await openSheet(tester, _none);
      expect(
        tester
            .widget<Text>(find.byKey(MarkupSheet.switchLabelKey))
            .style
            ?.color,
        colors.textDisable,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await openSheet(tester, _fifteen);
      await tester.tap(find.byKey(MarkupSheet.headerValueKey));
      await settle(tester);

      expect(
        tester
            .widget<Text>(find.byKey(MarkupSheet.switchLabelKey))
            .style
            ?.color,
        colors.textDark,
      );
    });

    testWidgets('prints the help line in the dark text colour', (tester) async {
      await openSheet(tester, _none);

      expect(
        tester.widget<Text>(find.byKey(MarkupSheet.sentenceKey)).style?.color,
        colors.textDark,
      );
    });
  });
}
