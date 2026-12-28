import 'dart:async';

import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/kept_markup_rates_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_message_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/features/preview/domain/mappers/applied_markup_mapper.dart';
import 'package:construculator/features/preview/domain/repositories/kept_markup_rates_repository.dart';
import 'package:construculator/features/preview/domain/repositories/markup_lines_repository.dart';
import 'package:construculator/features/preview/presentation/bloc/markup_sheet_bloc/markup_sheet_bloc.dart';
import 'package:construculator/features/preview/testing/fake_markup_lines_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/lock_status_entity.dart';
import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';
import 'package:construculator/libraries/estimation/testing/fake_cost_estimation_repository.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_kept_rates_account.dart';

const _estimationId = 'estimate-1';
const _projectId = 'project-1';

const _storyboardLines = [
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

const _none = AppliedMarkup(
  mode: MarkupMode.overall,
  lastOverall: PercentMarkupRate.zero,
);

const _fifteenPercent = AppliedMarkup(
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

CostEstimate estimate(AppliedMarkup markup, {bool showMarkup = false}) =>
    CostEstimate(
      id: _estimationId,
      projectId: _projectId,
      estimateName: 'Subfloor',
      creatorUserId: 'user-1',
      markupConfiguration: AppliedMarkupMapper.toConfiguration(markup),
      showMarkup: showMarkup,
      lockStatus: const UnlockedStatus(),
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
    );

bool says(MarkupSheetLoaded state, MarkupMessageKind kind) =>
    state.message?.kind == kind;

bool namesRate(MarkupSheetLoaded state, MarkupRate rate) =>
    state.message?.rate == rate;

class _TestModule extends Module {
  _TestModule(this._account);

  final FakeKeptRatesAccount _account;

  @override
  void binds(Injector i) {
    i.addSingleton<CostEstimationRepository>(FakeCostEstimationRepository.new);
    i.addSingleton<MarkupLinesRepository>(FakeMarkupLinesRepository.new);
    _account.bindIn(i);
    i.add<MarkupSheetBloc>(
      () => MarkupSheetBloc(
        estimations: i(),
        lines: i(),
        keptRatesRepository: i(),
      ),
    );
  }
}

void main() {
  late FakeKeptRatesAccount account;
  late FakeCostEstimationRepository estimations;
  late FakeMarkupLinesRepository lines;
  late StreamController<Either<Failure, CostEstimate>> row;
  late MarkupSheetBloc bloc;

  Future<MarkupSheetLoaded> started(
    AppliedMarkup markup, {
    bool showMarkup = false,
  }) async {
    final loaded = bloc.stream.firstWhere((s) => s is MarkupSheetLoaded);
    bloc.add(const MarkupSheetStarted(_estimationId));
    row.add(Right(estimate(markup, showMarkup: showMarkup)));
    return await loaded as MarkupSheetLoaded;
  }

  Future<MarkupSheetLoaded> after(
    void Function() act,
    bool Function(MarkupSheetLoaded state) done,
  ) async {
    final next = bloc.stream.firstWhere(
      (s) => s is MarkupSheetLoaded && done(s),
    );
    act();
    return await next as MarkupSheetLoaded;
  }

  setUp(() {
    account = FakeKeptRatesAccount();
    Modular.init(_TestModule(account));
    estimations =
        Modular.get<CostEstimationRepository>() as FakeCostEstimationRepository;
    lines = Modular.get<MarkupLinesRepository>() as FakeMarkupLinesRepository
      ..lines = _storyboardLines;
    row = StreamController<Either<Failure, CostEstimate>>();
    estimations.watchEstimationStream = row.stream;
    estimations.saveResult = Right(estimate(AppliedMarkup.none));
    bloc = Modular.get<MarkupSheetBloc>();
  });

  tearDown(() async {
    await bloc.close();
    unawaited(row.close());
    Modular.destroy();
    account.dispose();
  });

  group('opening', () {
    test(
      'a new estimate opens expanded at 0% with the cost as the charge',
      () async {
        final state = await started(AppliedMarkup.none);

        expect(state.height, MarkupSheetHeight.expanded);
        expect(state.charge.costCents, 365862);
        expect(state.charge.markupCents, 0);
        expect(state.isSwitchEnabled, isFalse);
        expect(state.categories, MarkupCategory.values);
      },
    );

    test('an estimate with a markup opens collapsed', () async {
      final state = await started(_fifteenPercent);

      expect(state.height, MarkupSheetHeight.collapsed);
      expect(state.charge.markupCents, 55096);
      expect(state.charge.chargeCents, 420958);
      expect(state.isSwitchEnabled, isTrue);
    });

    test('an empty category has no chip', () async {
      lines.lines = _storyboardLines
          .where((line) => line.category != MarkupCategory.equipment)
          .toList();

      final state = await started(AppliedMarkup.none);

      expect(state.categories, [MarkupCategory.material, MarkupCategory.labor]);
    });

    test('lines that cannot be read fail the sheet', () async {
      lines.failure = ServerFailure();
      final failed = bloc.stream.firstWhere((s) => s is MarkupSheetFailure);

      bloc.add(const MarkupSheetStarted(_estimationId));

      expect(await failed, MarkupSheetFailure(ServerFailure()));
    });

    test('an estimate that cannot be read fails the sheet', () async {
      final failed = bloc.stream.firstWhere((s) => s is MarkupSheetFailure);

      bloc.add(const MarkupSheetStarted(_estimationId));
      row.add(Left(ServerFailure()));

      expect(await failed, MarkupSheetFailure(ServerFailure()));
    });
  });

  group('height', () {
    test('a tap on the header switches the height both ways', () async {
      await started(AppliedMarkup.none);

      final collapsed = await after(
        () => bloc.add(const MarkupSheetHeightToggled()),
        (s) => s.height == MarkupSheetHeight.collapsed,
      );
      final expanded = await after(
        () => bloc.add(const MarkupSheetHeightToggled()),
        (s) => s.height == MarkupSheetHeight.expanded,
      );

      expect(collapsed.height, MarkupSheetHeight.collapsed);
      expect(expanded.height, MarkupSheetHeight.expanded);
    });

    test('a drag sets the height it snapped to', () async {
      await started(AppliedMarkup.none);

      final state = await after(
        () => bloc.add(const MarkupSheetHeightSet(MarkupSheetHeight.collapsed)),
        (s) => s.height == MarkupSheetHeight.collapsed,
      );

      expect(state.height, MarkupSheetHeight.collapsed);
    });

    test('a chip tap does not collapse the sheet', () async {
      await started(AppliedMarkup.none);

      final state = await after(
        () => bloc.add(const MarkupPercentChipTapped(15)),
        (s) => s.message != null,
      );

      expect(state.height, MarkupSheetHeight.expanded);
    });
  });

  group('percent chips', () {
    test(
      'a tap saves the rate and says it was added, with the way back',
      () async {
        await started(AppliedMarkup.none);

        final state = await after(
          () => bloc.add(const MarkupPercentChipTapped(15)),
          (s) => s.message != null,
        );

        expect(
          AppliedMarkupMapper.fromConfiguration(
            estimations.savedMarkups.single,
          ),
          _fifteenPercent,
        );
        expect(
          state.message,
          const MarkupMessage(
            kind: MarkupMessageKind.rateAdded,
            rate: PercentMarkupRate(15),
            undoTo: _none,
          ),
        );
      },
    );

    test(
      'a tap on 0% says the markup was removed and offers the old rate',
      () async {
        await started(_fifteenPercent);

        final state = await after(
          () => bloc.add(const MarkupPercentChipTapped(0)),
          (s) => s.message != null,
        );

        expect(
          state.message,
          isA<MarkupMessage>()
              .having((m) => m.kind, 'kind', MarkupMessageKind.removed)
              .having((m) => m.undoTo, 'undoTo', _fifteenPercent),
        );
      },
    );

    test('a tap on the rate already applied saves nothing', () async {
      await started(_fifteenPercent);

      bloc.add(const MarkupPercentChipTapped(15));
      await after(
        () => bloc.add(const MarkupSheetHeightToggled()),
        (s) => s.height == MarkupSheetHeight.expanded,
      );

      expect(estimations.savedMarkups, isEmpty);
    });

    test(
      'the link puts the old setting back and offers the way forward',
      () async {
        await started(AppliedMarkup.none);
        await after(
          () => bloc.add(const MarkupPercentChipTapped(15)),
          (s) => s.message != null,
        );
        row.add(Right(estimate(_fifteenPercent)));
        await bloc.stream.firstWhere(
          (s) => s is MarkupSheetLoaded && s.markup == _fifteenPercent,
        );

        final state = await after(
          () => bloc.add(const MarkupMessageLinkTapped()),
          (s) => says(s, MarkupMessageKind.removed),
        );

        expect(
          AppliedMarkupMapper.fromConfiguration(estimations.savedMarkups.last),
          const AppliedMarkup(
            mode: MarkupMode.overall,
            lastOverall: PercentMarkupRate(15),
          ).copyWith(lastOverall: PercentMarkupRate.zero),
        );
        expect(
          state.message,
          isA<MarkupMessage>().having(
            (m) => m.undoTo,
            'undoTo',
            _fifteenPercent,
          ),
        );
      },
    );

    test(
      'a save that fails shows an error with the setting to try again',
      () async {
        await started(AppliedMarkup.none);
        estimations.saveResult = Left(ServerFailure());

        final state = await after(
          () => bloc.add(const MarkupPercentChipTapped(15)),
          (s) => s.message != null,
        );

        expect(
          state.message,
          isA<MarkupMessage>()
              .having((m) => m.kind, 'kind', MarkupMessageKind.saveFailed)
              .having((m) => m.pending, 'pending', _fifteenPercent),
        );
      },
    );
  });

  group('forms', () {
    test('the amount chip opens the form on dollars', () async {
      await started(AppliedMarkup.none);

      final state = await after(
        () => bloc.add(const MarkupAmountChipTapped()),
        (s) => s.formRequest != null,
      );

      expect(
        state.formRequest,
        isA<MarkupFormRequest>()
            .having((r) => r.mode, 'mode', MarkupMode.overall)
            .having((r) => r.fieldKind.name, 'fieldKind', 'amount'),
      );
    });

    test('the Other % chip opens the form on %', () async {
      await started(AppliedMarkup.none);

      final state = await after(
        () => bloc.add(const MarkupOtherPercentChipTapped()),
        (s) => s.formRequest != null,
      );

      expect(
        state.formRequest,
        isA<MarkupFormRequest>().having(
          (r) => r.fieldKind.name,
          'fieldKind',
          'percent',
        ),
      );
    });

    test('a category chip opens the form at that category', () async {
      await started(_perCategory);

      final state = await after(
        () => bloc.add(const MarkupCategoryChipTapped(MarkupCategory.labor)),
        (s) => s.formRequest != null,
      );

      expect(
        state.formRequest,
        isA<MarkupFormRequest>()
            .having((r) => r.mode, 'mode', MarkupMode.perCategory)
            .having(
              (r) => r.focusCategory,
              'focusCategory',
              MarkupCategory.labor,
            ),
      );
    });

    test('opening a form closes the message', () async {
      await started(AppliedMarkup.none);
      await after(
        () => bloc.add(const MarkupPercentChipTapped(15)),
        (s) => s.message != null,
      );

      final state = await after(
        () => bloc.add(const MarkupOtherPercentChipTapped()),
        (s) => s.formRequest != null,
      );

      expect(state.message, isNull);
    });

    test('Apply saves, closes the form and says the rate was added', () async {
      await started(AppliedMarkup.none);
      await after(
        () => bloc.add(const MarkupOtherPercentChipTapped()),
        (s) => s.formRequest != null,
      );

      final state = await after(
        () => bloc.add(
          const MarkupFormApplied(
            AppliedMarkup(
              mode: MarkupMode.overall,
              lastOverall: PercentMarkupRate(18),
            ),
          ),
        ),
        (s) => s.message != null,
      );

      expect(state.formRequest, isNull);
      expect(
        state.message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.rateAdded)
            .having((m) => m.rate, 'rate', const PercentMarkupRate(18)),
      );
    });

    test('the first Per category Apply shows no message', () async {
      await started(_fifteenPercent);
      await after(
        () => bloc.add(const MarkupPerCategoryTabTapped()),
        (s) => s.formRequest != null,
      );

      estimations.saveResult = Right(estimate(_perCategory));

      final state = await after(
        () => bloc.add(const MarkupFormApplied(_perCategory)),
        (s) => s.markup.mode == MarkupMode.perCategory,
      );

      expect(state.message, isNull);
      expect(estimations.savedMarkups, hasLength(1));
    });

    test(
      'closing with one typed category row offers Apply in a message',
      () async {
        await started(_fifteenPercent);

        final state = await after(
          () => bloc.add(
            MarkupFormDismissed(
              unapplied: _fifteenPercent.copyWith(
                mode: MarkupMode.perCategory,
                perCategory: const {
                  MarkupCategory.material: PercentMarkupRate(20),
                },
              ),
            ),
          ),
          (s) => s.message != null,
        );

        expect(
          state.message,
          isA<MarkupMessage>()
              .having(
                (m) => m.kind,
                'kind',
                MarkupMessageKind.categoryNotApplied,
              )
              .having((m) => m.category, 'category', MarkupCategory.material),
        );
        expect(estimations.savedMarkups, isEmpty);
      },
    );

    test('closing with no change shows no message', () async {
      await started(_fifteenPercent);
      await after(
        () => bloc.add(const MarkupOtherPercentChipTapped()),
        (s) => s.formRequest != null,
      );

      final state = await after(
        () => bloc.add(const MarkupFormDismissed()),
        (s) => s.formRequest == null,
      );

      expect(state.message, isNull);
    });

    test('Apply in the not applied message applies and says so', () async {
      await started(_fifteenPercent);
      final unapplied = _fifteenPercent.copyWith(
        mode: MarkupMode.perCategory,
        perCategory: const {MarkupCategory.material: PercentMarkupRate(20)},
      );
      await after(
        () => bloc.add(MarkupFormDismissed(unapplied: unapplied)),
        (s) => s.message != null,
      );

      final state = await after(
        () => bloc.add(const MarkupMessageLinkTapped()),
        (s) => says(s, MarkupMessageKind.categoryApplied),
      );

      expect(
        state.message,
        isA<MarkupMessage>()
            .having((m) => m.category, 'category', MarkupCategory.material)
            .having((m) => m.undoTo, 'undoTo', _fifteenPercent),
      );
    });
  });

  group('tabs', () {
    test(
      'Per category with no saved rates opens the form and saves nothing',
      () async {
        await started(_fifteenPercent);

        final state = await after(
          () => bloc.add(const MarkupPerCategoryTabTapped()),
          (s) => s.formRequest != null,
        );

        expect(
          state.formRequest,
          isA<MarkupFormRequest>().having(
            (r) => r.mode,
            'mode',
            MarkupMode.perCategory,
          ),
        );
        expect(estimations.savedMarkups, isEmpty);
      },
    );

    test(
      'Per category with saved rates changes in place with a way back',
      () async {
        const held = AppliedMarkup(
          mode: MarkupMode.overall,
          lastOverall: PercentMarkupRate(15),
          perCategory: {MarkupCategory.material: PercentMarkupRate(20)},
        );
        await started(held);

        final state = await after(
          () => bloc.add(const MarkupPerCategoryTabTapped()),
          (s) => s.message != null,
        );

        expect(
          state.message,
          isA<MarkupMessage>()
              .having((m) => m.kind, 'kind', MarkupMessageKind.perCategoryOn)
              .having((m) => m.undoTo, 'undoTo', held),
        );
        expect(
          estimations.savedMarkups.single.overallType,
          MarkupType.granular,
        );
      },
    );

    test('Overall brings back the last Overall rate with a way back', () async {
      await started(_perCategory);

      final state = await after(
        () => bloc.add(const MarkupOverallTabTapped()),
        (s) => s.message != null,
      );

      expect(
        state.message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.overallOn)
            .having((m) => m.rate, 'rate', const PercentMarkupRate(15))
            .having((m) => m.undoTo, 'undoTo', _perCategory),
      );
    });

    test('Overall after an old Overall rate of 0% switches in place and names '
        '0%', () async {
      const held = AppliedMarkup(
        mode: MarkupMode.perCategory,
        lastOverall: PercentMarkupRate.zero,
        perCategory: {MarkupCategory.material: PercentMarkupRate(20)},
      );
      await started(held);

      final state = await after(
        () => bloc.add(const MarkupOverallTabTapped()),
        (s) => s.message != null,
      );

      expect(state.formRequest, isNull);
      expect(
        state.message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.overallOn)
            .having((m) => m.rate, 'rate', PercentMarkupRate.zero)
            .having((m) => m.undoTo, 'undoTo', held),
      );
    });

    test('a tap on the tab that is already on does nothing', () async {
      await started(_perCategory);

      bloc.add(const MarkupPerCategoryTabTapped());
      await after(
        () => bloc.add(const MarkupSheetHeightToggled()),
        (s) => s.height == MarkupSheetHeight.expanded,
      );

      expect(estimations.savedMarkups, isEmpty);
    });
  });

  group('switch', () {
    test('at 0% a tap does nothing', () async {
      await started(AppliedMarkup.none);

      bloc.add(const MarkupSwitchTapped(true));
      await after(
        () => bloc.add(const MarkupSheetHeightToggled()),
        (s) => s.height == MarkupSheetHeight.collapsed,
      );

      expect(estimations.savedShowMarkups, isEmpty);
    });

    test('on a % rate a tap saves the switch and shows no message', () async {
      await started(_fifteenPercent);

      bloc.add(const MarkupSwitchTapped(true));
      final state = await after(
        () => bloc.add(const MarkupSheetHeightToggled()),
        (s) => s.height == MarkupSheetHeight.expanded,
      );

      expect(estimations.savedShowMarkups, [true]);
      expect(state.message, isNull);
    });

    test('a tap closes the message that was showing', () async {
      await started(_fifteenPercent);
      estimations.saveResult = Right(
        estimate(
          const AppliedMarkup(
            mode: MarkupMode.overall,
            lastOverall: PercentMarkupRate(20),
          ),
        ),
      );
      await after(
        () => bloc.add(const MarkupPercentChipTapped(20)),
        (s) => s.message != null,
      );

      final state = await after(
        () => bloc.add(const MarkupSwitchTapped(true)),
        (s) => s.message == null,
      );

      expect(state.message, isNull);
    });

    test('on a dollar amount a tap says where the markup went', () async {
      const dollars = AppliedMarkup(
        mode: MarkupMode.overall,
        lastOverall: AmountMarkupRate(50000),
      );
      await started(dollars);

      final state = await after(
        () => bloc.add(const MarkupSwitchTapped(true)),
        (s) => s.message != null,
      );

      expect(
        state.message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.rateAddedOwnLine)
            .having((m) => m.rate, 'rate', const AmountMarkupRate(50000)),
      );
    });
  });

  group('edge cases', () {
    test(
      'a percentage chip applied from Per category switches to Overall',
      () async {
        await started(_perCategory);

        await after(
          () => bloc.add(const MarkupPercentChipTapped(20)),
          (s) => s.message != null,
        );

        expect(estimations.savedMarkups.single.overallType.name, 'overall');
      },
    );

    test('a switch save that fails shows the error message', () async {
      await started(_fifteenPercent);
      estimations.saveResult = Left(ServerFailure());

      final state = await after(
        () => bloc.add(const MarkupSwitchTapped(true)),
        (s) => s.message != null,
      );

      expect(
        state.message,
        isA<MarkupMessage>().having(
          (m) => m.kind,
          'kind',
          MarkupMessageKind.saveFailed,
        ),
      );
    });

    test('two quick taps save both', () async {
      await started(AppliedMarkup.none);
      estimations.saveResult = Right(estimate(_fifteenPercent));

      final state = await after(() {
        bloc
          ..add(const MarkupPercentChipTapped(15))
          ..add(const MarkupPercentChipTapped(0));
      }, (s) => says(s, MarkupMessageKind.removed));

      expect(
        estimations.savedMarkups.map((saved) => saved.overallValue.value),
        [15, 0],
      );
      expect(
        state.message,
        isA<MarkupMessage>().having(
          (m) => m.undoTo,
          'undoTo',
          isA<AppliedMarkup>().having(
            (a) => a.lastOverall,
            'lastOverall',
            const PercentMarkupRate(15),
          ),
        ),
      );
    });

    test('the charge after a save still uses the cost lines', () async {
      await started(AppliedMarkup.none);
      estimations.saveResult = Right(estimate(_fifteenPercent));

      final state = await after(
        () => bloc.add(const MarkupPercentChipTapped(15)),
        (s) => s.message != null,
      );

      expect(state.charge.costCents, 365862);
      expect(state.charge.markupCents, 55096);
    });

    test('a quick second tap says Back to the first rate', () async {
      await started(AppliedMarkup.none);
      estimations.saveResult = Right(estimate(_fifteenPercent));

      final state = await after(() {
        bloc
          ..add(const MarkupPercentChipTapped(15))
          ..add(const MarkupPercentChipTapped(20));
      }, (s) => namesRate(s, const PercentMarkupRate(20)));

      expect(
        state.message,
        isA<MarkupMessage>().having(
          (m) => m.undoTo,
          'undoTo',
          isA<AppliedMarkup>().having(
            (a) => a.lastOverall,
            'lastOverall',
            const PercentMarkupRate(15),
          ),
        ),
      );
    });

    test(
      'Retry after a failed message Apply shows the applied message',
      () async {
        await started(_fifteenPercent);
        final unapplied = _fifteenPercent.copyWith(
          mode: MarkupMode.perCategory,
          perCategory: const {MarkupCategory.material: PercentMarkupRate(20)},
        );
        await after(
          () => bloc.add(MarkupFormDismissed(unapplied: unapplied)),
          (s) => says(s, MarkupMessageKind.categoryNotApplied),
        );
        estimations.saveResult = Left(ServerFailure());
        await after(
          () => bloc.add(const MarkupMessageLinkTapped()),
          (s) => says(s, MarkupMessageKind.saveFailed),
        );
        estimations.saveResult = Right(estimate(unapplied));

        final state = await after(
          () => bloc.add(const MarkupMessageLinkTapped()),
          (s) => says(s, MarkupMessageKind.categoryApplied),
        );

        expect(
          state.message,
          isA<MarkupMessage>()
              .having((m) => m.category, 'category', MarkupCategory.material)
              .having((m) => m.rate, 'rate', const PercentMarkupRate(20)),
        );
      },
    );

    test('Try again after a failed form Apply names the changed row', () async {
      await started(_perCategory);
      final edited = _perCategory.copyWith(
        perCategory: {
          ..._perCategory.perCategory,
          MarkupCategory.material: const PercentMarkupRate(25),
        },
      );
      estimations.saveResult = Left(ServerFailure());
      await after(
        () => bloc.add(MarkupFormApplied(edited)),
        (s) => says(s, MarkupMessageKind.saveFailed),
      );
      estimations.saveResult = Right(estimate(edited));

      final state = await after(
        () => bloc.add(const MarkupMessageLinkTapped()),
        (s) => says(s, MarkupMessageKind.categoryApplied),
      );

      expect(
        state.message,
        isA<MarkupMessage>().having(
          (m) => m.category,
          'category',
          MarkupCategory.material,
        ),
      );
    });

    test(
      'closing the form with two typed rows offers no Apply message',
      () async {
        await started(_fifteenPercent);
        await after(
          () => bloc.add(const MarkupOtherPercentChipTapped()),
          (s) => s.formRequest != null,
        );

        final state = await after(
          () => bloc.add(
            MarkupFormDismissed(
              unapplied: _fifteenPercent.copyWith(
                mode: MarkupMode.perCategory,
                perCategory: const {
                  MarkupCategory.material: PercentMarkupRate(20),
                  MarkupCategory.labor: PercentMarkupRate(5),
                },
              ),
            ),
          ),
          (s) => s.formRequest == null,
        );

        expect(state.message, isNull);
      },
    );
  });

  group('message', () {
    test(
      'a close removes the message and the link does nothing then',
      () async {
        await started(AppliedMarkup.none);
        final shown = await after(
          () => bloc.add(const MarkupPercentChipTapped(15)),
          (s) => s.message != null,
        );

        final state = await after(
          () => bloc.add(MarkupMessageClosed(shown.message!)),
          (s) => s.message == null,
        );
        bloc.add(const MarkupMessageLinkTapped());
        await after(
          () => bloc.add(const MarkupSheetHeightToggled()),
          (s) => s.height == MarkupSheetHeight.collapsed,
        );

        expect(state.message, isNull);
        expect(estimations.savedMarkups, hasLength(1));
      },
    );

    test('closing an older message keeps the newer one', () async {
      await started(AppliedMarkup.none);
      final older = await after(
        () => bloc.add(const MarkupPercentChipTapped(15)),
        (s) => s.message != null,
      );
      final newer = await after(
        () => bloc.add(const MarkupPercentChipTapped(20)),
        (s) => s.message != older.message,
      );

      bloc.add(MarkupMessageClosed(older.message!));
      await after(
        () => bloc.add(const MarkupSheetHeightToggled()),
        (s) => s.height == MarkupSheetHeight.collapsed,
      );

      expect((bloc.state as MarkupSheetLoaded).message, newer.message);
    });
  });

  group('equality', () {
    final events = <String, (MarkupSheetEvent Function(int), int, int)>{
      'start': ((i) => MarkupSheetStarted('estimate-$i'), 1, 2),
      'height': (
        (i) => MarkupSheetHeightSet(MarkupSheetHeight.values[i]),
        0,
        1,
      ),
      'percent chip': ((i) => MarkupPercentChipTapped(i.toDouble()), 10, 15),
      'category chip': (
        (i) => MarkupCategoryChipTapped(MarkupCategory.values[i]),
        0,
        1,
      ),
      'switch': ((i) => MarkupSwitchTapped(i == 1), 0, 1),
      'closed message': (
        (i) => MarkupMessageClosed(
          MarkupMessage(kind: MarkupMessageKind.values[i]),
        ),
        0,
        1,
      ),
      'applied form': (
        (i) => MarkupFormApplied(i == 0 ? _fifteenPercent : _perCategory),
        0,
        1,
      ),
      'dismissed form': (
        (i) => MarkupFormDismissed(unapplied: i == 0 ? null : _perCategory),
        0,
        1,
      ),
    };

    events.forEach((name, event) {
      final (build, one, other) = event;

      test('the $name event is told apart by what it carries', () {
        expect(build(one), build(one));
        expect(build(one), isNot(build(other)));
      });
    });

    test('an event that carries nothing has nothing to compare', () {
      expect(const MarkupSheetHeightToggled().props, isEmpty);
      expect(const MarkupSheetInitial().props, isEmpty);
    });

    test('a form request is told apart by the row it focuses', () {
      MarkupFormRequest request(MarkupCategory category) => MarkupFormRequest(
        mode: MarkupMode.perCategory,
        focusCategory: category,
      );

      expect(request(MarkupCategory.labor), request(MarkupCategory.labor));
      expect(
        request(MarkupCategory.labor),
        isNot(request(MarkupCategory.material)),
      );
    });
  });

  group('rates the account keeps', () {
    const kept = KeptMarkupRates(
      overall: PercentMarkupRate(18),
      perCategory: {MarkupCategory.material: PercentMarkupRate(20)},
    );
    const nothing = KeptMarkupRates();

    Future<MarkupSheetLoaded> tapped(double percent) {
      estimations.saveResult = Right(
        estimate(
          AppliedMarkup(
            mode: MarkupMode.overall,
            lastOverall: PercentMarkupRate(percent),
          ),
        ),
      );
      return after(
        () => bloc.add(MarkupPercentChipTapped(percent)),
        (s) => s.markup.overallRateInUse == PercentMarkupRate(percent),
      );
    }

    const fifteen = KeptMarkupRates(overall: PercentMarkupRate(15));

    KeptMarkupRatesRepository repository() =>
        Modular.get<KeptMarkupRatesRepository>();

    Future<void> leaveAndSave() async {
      final saved = account.server.profileUpdates.first;
      bloc.add(const MarkupSheetLeft());
      await saved;
    }

    Future<void> leaveWithNoChange() async {
      final handled = bloc.leftHandled;
      bloc.add(const MarkupSheetLeft());
      await handled;
    }

    List<double?> offeredPercents() => [
      for (final chip in (bloc.state as MarkupSheetLoaded).overallChips)
        chip.percent,
    ];

    test('are offered on a new estimate and not applied', () async {
      account.keep(kept);

      final state = await started(AppliedMarkup.none);

      expect(state.markup, _none);
      expect(state.overallChips[3].percent, 18);
      expect(estimations.savedMarkups, isEmpty);
    });

    test('not yet on the account are sent when the sheet opens', () async {
      account.server.returnNullUserProfile = true;
      await repository().holdVisit(_estimationId, nothing);
      await repository().keepVisit(_estimationId, fifteen);
      expect(account.rates, nothing);
      account.server.returnNullUserProfile = false;

      final saved = account.server.profileUpdates.first;
      await started(AppliedMarkup.none);
      await saved;

      expect(account.rates, fifteen);
    });

    test('name the one row changed from them when Apply follows', () async {
      account.keep(kept);
      await started(AppliedMarkup.none);
      const changed = AppliedMarkup(
        mode: MarkupMode.perCategory,
        perCategory: {
          MarkupCategory.material: PercentMarkupRate(20),
          MarkupCategory.labor: PercentMarkupRate(25),
        },
      );
      await after(
        () => bloc.add(const MarkupFormDismissed(unapplied: changed)),
        (s) => switch (s.message) {
          final message? =>
            message.kind == MarkupMessageKind.categoryNotApplied,
          null => false,
        },
      );
      estimations.saveResult = Right(estimate(changed));

      final state = await after(
        () => bloc.add(const MarkupMessageLinkTapped()),
        (s) => switch (s.message) {
          final message? =>
            message.kind != MarkupMessageKind.categoryNotApplied,
          null => true,
        },
      );

      expect(
        state.message,
        isA<MarkupMessage>()
            .having((m) => m.kind, 'kind', MarkupMessageKind.categoryApplied)
            .having((m) => m.category, 'category', MarkupCategory.labor),
      );
    });

    test('that cannot be read leave the sheet open with none', () async {
      account
        ..keep(kept)
        ..phone.getAllError = StateError('closed');

      final state = await started(AppliedMarkup.none);

      expect(state.keptRates, nothing);
    });

    test('start the per-category form', () async {
      account.keep(kept);
      await started(AppliedMarkup.none);

      final state = await after(
        () => bloc.add(const MarkupPerCategoryTabTapped()),
        (s) => s.formRequest != null,
      );

      expect(
        state.formRequest,
        isA<MarkupFormRequest>().having(
          (r) => r.keptPerCategory,
          'keptPerCategory',
          kept.perCategory,
        ),
      );
    });

    test('closing the form filled from them offers no rate', () async {
      account.keep(kept);
      await started(AppliedMarkup.none);
      await after(
        () => bloc.add(const MarkupPerCategoryTabTapped()),
        (s) => s.formRequest != null,
      );

      final state = await after(
        () => bloc.add(
          MarkupFormDismissed(
            unapplied: AppliedMarkup(
              mode: MarkupMode.perCategory,
              perCategory: kept.perCategory,
            ),
          ),
        ),
        (s) => s.formRequest == null,
      );

      expect(state.message, isNull);
    });

    test('take the applied rate only when the user leaves', () async {
      await started(AppliedMarkup.none);
      await tapped(15);
      expect(account.rates, nothing);

      await leaveAndSave();

      expect(account.rates, fifteen);
    });

    test('are offered at once when the user comes back', () async {
      await started(AppliedMarkup.none);
      await tapped(18);
      await leaveAndSave();

      await tapped(10);

      expect(offeredPercents().take(4), [0, 10, 15, 18]);
    });

    test('do not hold up the next tap while the send waits', () async {
      final answer = Completer<void>();
      account.server.updateUserProfileGate = answer;
      await started(AppliedMarkup.none);
      await tapped(15);
      final saved = account.server.profileUpdates.first;
      bloc.add(const MarkupSheetLeft());

      final state = await tapped(20);

      expect(state.markup.overallRateInUse, const PercentMarkupRate(20));
      expect(account.rates, nothing);
      answer.complete();
      await saved;
      expect(account.rates, fifteen);
    });

    test('take nothing after a tap and Back to', () async {
      account.keep(kept);
      await started(AppliedMarkup.none);
      await tapped(15);
      estimations.saveResult = Right(estimate(_none));
      await after(
        () => bloc.add(const MarkupMessageLinkTapped()),
        (s) => s.markup.isNone,
      );

      await leaveWithNoChange();

      expect(account.rates, kept);
      expect((bloc.state as MarkupSheetLoaded).keptRates, kept);
    });

    test('take nothing when the user only looks', () async {
      account.keep(kept);
      await started(_fifteenPercent);

      await leaveWithNoChange();

      expect(account.rates, kept);
      expect((bloc.state as MarkupSheetLoaded).keptRates, kept);
    });

    test('compare each visit with the rate from before that visit', () async {
      await started(AppliedMarkup.none);
      await tapped(15);
      await leaveAndSave();
      await tapped(18);
      await tapped(15);

      await leaveWithNoChange();

      expect(account.rates, fifteen);
      expect((bloc.state as MarkupSheetLoaded).keptRates, fifteen);
      expect(account.server.mergePreferenceCalls, hasLength(1));
    });

    test('take nothing when the user goes back to the first rate', () async {
      account.keep(kept);
      await started(_fifteenPercent);
      await tapped(20);
      await tapped(15);

      await leaveWithNoChange();

      expect(account.rates, kept);
      expect((bloc.state as MarkupSheetLoaded).keptRates, kept);
    });

    test(
      'take the first rate again when a later visit goes back to it',
      () async {
        await started(_fifteenPercent);
        await tapped(20);
        await leaveAndSave();
        await tapped(15);

        await leaveAndSave();

        expect(account.rates, fifteen);
        expect((bloc.state as MarkupSheetLoaded).keptRates, fifteen);
      },
    );

    test('take a rate applied before the app was killed', () async {
      await repository().holdVisit(_estimationId, nothing);
      await started(_fifteenPercent);

      await leaveAndSave();

      expect(account.rates, fifteen);
    });

    test('take nothing when the sheet closes without leaving', () async {
      await started(AppliedMarkup.none);
      await tapped(15);

      await bloc.close();
      await repository().sendUnsentRates();
      expect(account.rates, nothing);

      await repository().keepVisit(_estimationId, fifteen);
      expect(account.rates, fifteen);
    });

    test('leaving before the sheet loaded does nothing', () async {
      await repository().holdVisit(_estimationId, nothing);

      await leaveWithNoChange();
      expect(account.rates, nothing);

      await repository().keepVisit(_estimationId, fifteen);
      expect(account.rates, fifteen);
    });
  });
}
