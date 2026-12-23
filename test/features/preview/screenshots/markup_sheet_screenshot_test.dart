import 'dart:async';

import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/kept_markup_rates_entity.dart';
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
  const size = Size(412, 917);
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
    estimations.saveResult = Right(estimate(_fifteen));
  });

  tearDown(() {
    unawaited(bloc.close());
    unawaited(row.close());
    Modular.destroy();
  });

  Future<void> openSheet(
    WidgetTester tester,
    ThemeData theme,
    AppliedMarkup markup,
  ) async {
    row = StreamController<Either<Failure, CostEstimate>>();
    estimations.watchEstimationStream = row.stream;
    bloc = Modular.get<MarkupSheetBloc>();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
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
                const MarkupSheet(clientName: 'Judy'),
              ],
            ),
          ),
        ),
      ),
    );
    bloc.add(const MarkupSheetStarted('estimate-1'));
    row.add(Right(estimate(markup)));
    await tester.pump();
    await tester.pump();
  }

  Future<void> matchesGolden(WidgetTester tester, String name, String suffix) =>
      expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/$name/${size.width}x${size.height}/$name$suffix.png',
        ),
      );

  screenshotThemeGroups('MarkupSheet Screenshot Tests', (theme, suffix) {
    testWidgets('the sheet expanded at 0%', (tester) async {
      await openSheet(tester, theme, _none);

      await matchesGolden(tester, 'markup_sheet_expanded_none', suffix);
    });

    testWidgets('the sheet with a rate the account keeps', (tester) async {
      (Modular.get<KeptMarkupRatesRepository>()
              as FakeKeptMarkupRatesRepository)
          .rates = const KeptMarkupRates(
        overall: PercentMarkupRate(12),
      );
      await openSheet(tester, theme, _none);
      expect(find.byKey(MarkupSheet.percentChipKey(12)), findsOneWidget);

      await matchesGolden(tester, 'markup_sheet_kept_rate', suffix);
    });

    testWidgets('the Per category sheet', (tester) async {
      await openSheet(tester, theme, _perCategory);
      await tester.tap(find.byKey(MarkupSheet.headerValueKey));
      await tester.pump();
      await tester.pump();

      await matchesGolden(tester, 'markup_sheet_per_category', suffix);
    });

    testWidgets('the blue message after a tap on 15%', (tester) async {
      await openSheet(tester, theme, _none);
      await tester.tap(find.byKey(MarkupSheet.percentChipKey(15)));
      await tester.pump();
      await tester.pump();

      await matchesGolden(tester, 'markup_sheet_message_15', suffix);
    });
  });
}
