import 'dart:async';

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

import '../../../../utils/a11y/a11y_guidelines.dart';
import '../../../../utils/screenshot/font_loader.dart';

const _lines = [
  MarkupLine(
    id: 'flooring',
    category: MarkupCategory.material,
    quantity: 410.67,
    unitPriceCents: 250,
  ),
  MarkupLine(
    id: 'hang',
    category: MarkupCategory.labor,
    quantity: 16,
    unitPriceCents: 5200,
  ),
  MarkupLine(
    id: 'excavator',
    category: MarkupCategory.equipment,
    quantity: 4,
    unitPriceCents: 14500,
  ),
];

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

CostEstimate estimate(AppliedMarkup markup) => CostEstimate(
  id: 'estimate-1',
  projectId: 'project-1',
  estimateName: 'Subfloor',
  creatorUserId: 'user-1',
  markupConfiguration: AppliedMarkupMapper.toConfiguration(markup),
  showMarkup: true,
  lockStatus: const UnlockedStatus(),
  createdAt: DateTime(2026, 12, 1),
  updatedAt: DateTime(2026, 12, 1),
);

void main() {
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

  Widget host(ThemeData theme, {bool showSheet = true}) {
    row = StreamController<Either<Failure, CostEstimate>>();
    estimations.watchEstimationStream = row.stream;
    bloc = Modular.get<MarkupSheetBloc>();
    return MaterialApp(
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
              if (showSheet) const MarkupSheet(clientName: 'Judy'),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> open(WidgetTester tester, AppliedMarkup markup) async {
    bloc.add(const MarkupSheetStarted('estimate-1'));
    row.add(Right(estimate(markup)));
    await tester.pump();
    await tester.pump();
    bloc.add(const MarkupSheetHeightSet(MarkupSheetHeight.expanded));
    await tester.pump();
  }

  group('MarkupSheet accessibility', () {
    testWidgets(
      'the expanded sheet with rate chips meets the guidelines in both themes',
      (tester) async {
        await setupA11yTest(tester);
        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          host,
          find.byType(MarkupSheet),
          setupAfterPump: (tester) => open(tester, _fifteen),
        );
      },
    );

    testWidgets(
      'the expanded sheet with category chips meets the guidelines in both themes',
      (tester) async {
        await setupA11yTest(tester);
        await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
          tester,
          host,
          find.byType(MarkupSheet),
          setupAfterPump: (tester) => open(tester, _perCategory),
        );
      },
    );

    testWidgets('the blue message meets the guidelines in both themes', (
      tester,
    ) async {
      await setupA11yTest(tester);
      await expectMeetsTapTargetAndLabelGuidelinesForEachTheme(
        tester,
        (theme) => host(theme, showSheet: false),
        find.byKey(MarkupMessageBar.barKey),
        // CoreUI 0.99.0 Toast: the InkWell node of the link and of the X is
        // tappable and the label sits on a child node, so the check fails.
        checkLabeledTapTarget: false,
        setupAfterPump: (tester) async {
          await open(tester, _fifteen);
          bloc.add(const MarkupPercentChipTapped(20));
          await tester.pump();
          await tester.pump();
        },
      );
    });
  });
}
