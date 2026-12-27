import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_content_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_price_list_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_quantity_list_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_send_status_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantities_note_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/features/preview/domain/repositories/last_detail_level_repository.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/presentation/bloc/preview_bloc/preview_bloc.dart';
import 'package:construculator/features/preview/testing/fake_preview_lines_repository.dart';
import 'package:construculator/features/preview/testing/fake_sent_estimate_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/lock_status_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';
import 'package:construculator/libraries/estimation/testing/fake_cost_estimation_repository.dart';
import 'package:construculator/libraries/storage/interfaces/device_space_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/start_test_session.dart';
import '../../preview_test_module.dart';

void main() {
  const estimateId = 'test-id';
  const line = MarkupLine(
    id: 'line-1',
    category: MarkupCategory.material,
    quantity: 10,
    unitPriceCents: 10000,
    costCents: 100000,
  );
  const tenPercent = MarkupConfiguration(
    overallType: MarkupType.overall,
    overallValue: MarkupValue(type: MarkupValueType.percentage, value: 10),
  );

  late FakeCostEstimationRepository fakeEstimates;
  late FakePreviewLinesRepository fakeLines;
  late FakeSentEstimateRepository fakeSent;
  late FakeDeviceSpaceStorageService fakeDeviceSpace;
  late FakeClockImpl fakeClock;
  late StreamController<Either<Failure, CostEstimate>> estimateStream;
  late LastDetailLevelRepository lastDetailLevel;

  CostEstimate estimate({
    EstimateDetailLevel? level,
    MarkupConfiguration markup = tenPercent,
    bool showMarkup = false,
    LockStatus lockStatus = const LockStatus.unlocked(),
  }) => CostEstimate.defaultEstimate(
    id: estimateId,
    estimateName: 'Bedroom 2',
    detailLevel: level,
    markupConfiguration: markup,
    showMarkup: showMarkup,
    lockStatus: lockStatus,
  );

  PreviewContent contentOf(CostEstimate estimate, EstimateDetailLevel level) =>
      PreviewContent(
        estimateName: estimate.estimateName,
        lines: const [line],
        quantityLines: const [],
        markupConfiguration: estimate.markupConfiguration,
        showMarkup: estimate.showMarkup,
        detailLevel: level,
      );

  PreviewBloc buildBloc() => Modular.get<PreviewBloc>();

  setUp(() {
    fakeEstimates = FakeCostEstimationRepository();
    fakeLines = FakePreviewLinesRepository()
      ..setLines(estimateId, markupLines: [line]);
    fakeSent = FakeSentEstimateRepository();
    fakeDeviceSpace = FakeDeviceSpaceStorageService();
    fakeClock = FakeClockImpl(DateTime(2026, 6, 1));
    estimateStream = StreamController<Either<Failure, CostEstimate>>();
    fakeEstimates
      ..watchEstimationStream = estimateStream.stream
      ..saveResult = Right(estimate());
    Modular.init(
      PreviewTestModule(FakeAppBootstrapFactory.create(), fakeLines),
    );
    startTestSession();
    Modular.replaceInstance<CostEstimationRepository>(fakeEstimates);
    Modular.replaceInstance<SentEstimateRepository>(fakeSent);
    Modular.replaceInstance<DeviceSpaceStorageService>(fakeDeviceSpace);
    Modular.replaceInstance<Clock>(fakeClock);
    lastDetailLevel = Modular.get<LastDetailLevelRepository>();
  });

  tearDown(() {
    unawaited(estimateStream.close());
    Modular.destroy();
    fakeDeviceSpace.reset();
  });

  group('opening', () {
    blocTest<PreviewBloc, PreviewState>(
      'shows the Summary document of a draft at the Summary level',
      build: buildBloc,
      act: (bloc) {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.add(Right(estimate()));
      },
      expect: () => [
        const PreviewLoading(),
        isA<PreviewLoaded>()
            .having((s) => s.level, 'level', EstimateDetailLevel.summary)
            .having(
              (s) => s.sendStatus,
              'status',
              const PreviewSendStatus.draft(),
            )
            .having((s) => s.document.estimateName, 'name', 'Bedroom 2')
            .having(
              (s) => s.document.priceList,
              'price list',
              const PreviewPriceList(
                rows: [
                  PreviewPriceRow(
                    category: MarkupCategory.material,
                    amountCents: 110000,
                  ),
                ],
                subtotalCents: null,
                markup: null,
                totalCents: 110000,
              ),
            ),
      ],
    );

    blocTest<PreviewBloc, PreviewState>(
      'opens at the level saved on the estimate',
      setUp: () =>
          lastDetailLevel.saveLastDetailLevel(EstimateDetailLevel.quantities),
      build: buildBloc,
      act: (bloc) {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.add(
          Right(estimate(level: EstimateDetailLevel.detailed)),
        );
      },
      verify: (bloc) => expect(
        (bloc.state as PreviewLoaded).level,
        EstimateDetailLevel.detailed,
      ),
    );

    blocTest<PreviewBloc, PreviewState>(
      'opens at the level last used on this phone when the estimate has none',
      setUp: () =>
          lastDetailLevel.saveLastDetailLevel(EstimateDetailLevel.quantities),
      build: buildBloc,
      act: (bloc) {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.add(Right(estimate()));
      },
      verify: (bloc) => expect(
        (bloc.state as PreviewLoaded).level,
        EstimateDetailLevel.quantities,
      ),
    );

    blocTest<PreviewBloc, PreviewState>(
      'fails when the cost lines cannot be read',
      setUp: () => fakeLines.failure = ServerFailure(),
      build: buildBloc,
      act: (bloc) => bloc.add(const PreviewStarted(estimateId)),
      expect: () => [const PreviewLoading(), isA<PreviewFailure>()],
    );

    blocTest<PreviewBloc, PreviewState>(
      'fails when the sent copy cannot be read',
      setUp: () => fakeSent.failure = ServerFailure(),
      build: buildBloc,
      act: (bloc) => bloc.add(const PreviewStarted(estimateId)),
      expect: () => [const PreviewLoading(), isA<PreviewFailure>()],
    );

    blocTest<PreviewBloc, PreviewState>(
      'fails when the estimate stream throws',
      build: buildBloc,
      act: (bloc) {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.addError(StateError('stream broke'));
      },
      expect: () => [const PreviewLoading(), isA<PreviewFailure>()],
    );

    blocTest<PreviewBloc, PreviewState>(
      'fails when the estimate cannot be read',
      build: buildBloc,
      act: (bloc) {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.add(Left(ServerFailure()));
      },
      expect: () => [const PreviewLoading(), isA<PreviewFailure>()],
    );
  });

  group('following the estimate', () {
    blocTest<PreviewBloc, PreviewState>(
      'keeps the chosen level when the estimate changes',
      build: buildBloc,
      act: (bloc) async {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.add(Right(estimate()));
        await bloc.stream.firstWhere((s) => s is PreviewLoaded);
        bloc.add(
          const PreviewDetailLevelSelected(EstimateDetailLevel.detailed),
        );
        await bloc.stream.firstWhere(
          (s) => s is PreviewLoaded && s.level == EstimateDetailLevel.detailed,
        );
        estimateStream.add(
          Right(
            estimate(
              markup: const MarkupConfiguration(
                overallType: MarkupType.overall,
                overallValue: MarkupValue(
                  type: MarkupValueType.percentage,
                  value: 20,
                ),
              ),
            ),
          ),
        );
      },
      verify: (bloc) {
        final state = bloc.state as PreviewLoaded;
        expect(state.level, EstimateDetailLevel.detailed);
      },
    );

    blocTest<PreviewBloc, PreviewState>(
      'keeps the chosen level when the phone could not remember it',
      setUp: () => fakeDeviceSpace.shouldThrowOnWrite = true,
      build: buildBloc,
      act: (bloc) async {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.add(Right(estimate()));
        await bloc.stream.firstWhere((s) => s is PreviewLoaded);
        bloc.add(
          const PreviewDetailLevelSelected(EstimateDetailLevel.detailed),
        );
        await bloc.stream.firstWhere(
          (s) => s is PreviewLoaded && s.levelSaveFailure != null,
        );
        estimateStream.add(Right(estimate(showMarkup: true)));
        await bloc.stream.firstWhere(
          (s) => s is PreviewLoaded && s.levelSaveFailure == null,
        );
      },
      verify: (bloc) => expect(
        (bloc.state as PreviewLoaded).level,
        EstimateDetailLevel.detailed,
      ),
    );

    blocTest<PreviewBloc, PreviewState>(
      'a new markup changes the Summary total',
      build: buildBloc,
      act: (bloc) async {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.add(Right(estimate()));
        await bloc.stream.firstWhere((s) => s is PreviewLoaded);
        estimateStream.add(
          Right(
            estimate(
              markup: const MarkupConfiguration(
                overallType: MarkupType.overall,
                overallValue: MarkupValue(
                  type: MarkupValueType.percentage,
                  value: 20,
                ),
              ),
            ),
          ),
        );
      },
      verify: (bloc) => expect(
        (bloc.state as PreviewLoaded).document.priceList!.totalCents,
        120000,
      ),
    );
  });

  group('the sent state', () {
    final sentAt = DateTime(2026, 4, 22, 9, 30);

    SentEstimateSnapshot sentWith(
      CostEstimate sentEstimate, {
      String? linkRecipientName,
    }) => SentEstimateSnapshot(
      referenceNumber: 1042,
      sentAt: sentAt,
      linkRecipientName: linkRecipientName,
      content: contentOf(sentEstimate, EstimateDetailLevel.summary),
    );

    blocTest<PreviewBloc, PreviewState>(
      'an unchanged sent estimate shows the send and no changes',
      setUp: () => fakeSent.setSnapshot(estimateId, sentWith(estimate())),
      build: buildBloc,
      act: (bloc) {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.add(Right(estimate()));
      },
      verify: (bloc) {
        final state = bloc.state as PreviewLoaded;
        expect(state.sendStatus.sentAt, sentAt);
        expect(state.sendStatus.hasChangesSinceSend, isFalse);
        expect(state.document.reference!.number, 1042);
        expect(state.document.validUntil, DateTime(2026, 5, 22));
      },
    );

    blocTest<PreviewBloc, PreviewState>(
      'a change after the send is reported, and the send keeps its numbers',
      setUp: () => fakeSent.setSnapshot(
        estimateId,
        sentWith(estimate(), linkRecipientName: 'Judy Smith'),
      ),
      build: buildBloc,
      act: (bloc) {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.add(Right(estimate(showMarkup: true)));
      },
      verify: (bloc) {
        final state = bloc.state as PreviewLoaded;
        expect(state.sendStatus.hasChangesSinceSend, isTrue);
        expect(state.sendStatus.linkRecipientFirstName, 'Judy');
        expect(state.document.reference!.number, 1042);
      },
    );

    blocTest<PreviewBloc, PreviewState>(
      'an undone change is no change',
      setUp: () => fakeSent.setSnapshot(estimateId, sentWith(estimate())),
      build: buildBloc,
      act: (bloc) async {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.add(Right(estimate(showMarkup: true)));
        await bloc.stream.firstWhere(
          (s) => s is PreviewLoaded && s.sendStatus.hasChangesSinceSend,
        );
        estimateStream.add(Right(estimate()));
      },
      verify: (bloc) => expect(
        (bloc.state as PreviewLoaded).sendStatus.hasChangesSinceSend,
        isFalse,
      ),
    );

    blocTest<PreviewBloc, PreviewState>(
      'a change of level counts as a change',
      setUp: () => fakeSent.setSnapshot(estimateId, sentWith(estimate())),
      build: buildBloc,
      act: (bloc) async {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.add(Right(estimate()));
        await bloc.stream.firstWhere((s) => s is PreviewLoaded);
        bloc.add(
          const PreviewDetailLevelSelected(EstimateDetailLevel.detailed),
        );
      },
      verify: (bloc) => expect(
        (bloc.state as PreviewLoaded).sendStatus.hasChangesSinceSend,
        isTrue,
      ),
    );
  });

  group('choosing a level', () {
    blocTest<PreviewBloc, PreviewState>(
      'shows the level, then saves it on the estimate and the phone',
      build: buildBloc,
      act: (bloc) async {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.add(Right(estimate()));
        await bloc.stream.firstWhere((s) => s is PreviewLoaded);
        bloc.add(
          const PreviewDetailLevelSelected(EstimateDetailLevel.quantities),
        );
        await bloc.stream.firstWhere(
          (s) =>
              s is PreviewLoaded && s.level == EstimateDetailLevel.quantities,
        );
      },
      verify: (bloc) async {
        expect(fakeEstimates.savedDetailLevels, [
          EstimateDetailLevel.quantities,
        ]);
        expect(
          (await lastDetailLevel.getLastDetailLevel()).getRightOrNull(),
          EstimateDetailLevel.quantities,
        );
        expect((bloc.state as PreviewLoaded).levelSaveFailure, isNull);
      },
    );

    blocTest<PreviewBloc, PreviewState>(
      'says so when the level could not be saved, and keeps the level',
      setUp: () => fakeEstimates.saveResult = Left(ServerFailure()),
      build: buildBloc,
      act: (bloc) async {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.add(Right(estimate()));
        await bloc.stream.firstWhere((s) => s is PreviewLoaded);
        bloc.add(
          const PreviewDetailLevelSelected(EstimateDetailLevel.quantities),
        );
        await bloc.stream.firstWhere(
          (s) => s is PreviewLoaded && s.levelSaveFailure != null,
        );
      },
      verify: (bloc) {
        final state = bloc.state as PreviewLoaded;
        expect(state.level, EstimateDetailLevel.quantities);
        expect(state.levelSaveFailure, isA<ServerFailure>());
      },
    );

    blocTest<PreviewBloc, PreviewState>(
      'a locked estimate still switches level without saving it',
      build: buildBloc,
      act: (bloc) async {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.add(
          Right(estimate(lockStatus: const LockStatus.locked('user-id'))),
        );
        await bloc.stream.firstWhere((s) => s is PreviewLoaded);
        bloc.add(
          const PreviewDetailLevelSelected(EstimateDetailLevel.detailed),
        );
        await bloc.stream.firstWhere(
          (s) => s is PreviewLoaded && s.level == EstimateDetailLevel.detailed,
        );
      },
      verify: (bloc) {
        expect(fakeEstimates.savedDetailLevels, isEmpty);
        expect((bloc.state as PreviewLoaded).levelSaveFailure, isNull);
      },
    );

    blocTest<PreviewBloc, PreviewState>(
      'ignores a tap before the document has loaded',
      build: buildBloc,
      act: (bloc) => bloc.add(
        const PreviewDetailLevelSelected(EstimateDetailLevel.detailed),
      ),
      expect: () => <PreviewState>[],
      verify: (_) => expect(fakeEstimates.savedDetailLevels, isEmpty),
    );
  });

  group('the Quantities level', () {
    const drywall = QuantityLine(
      id: 'drywall',
      category: MarkupCategory.material,
      name: 'Drywall sheets',
      quantity: 13.25,
      unit: QuantityUnit.sheets,
      wastePercent: 10,
    );

    Future<PreviewLoaded> openAtQuantities({
      MarkupConfiguration markup = tenPercent,
    }) async {
      fakeLines.setLines(
        estimateId,
        markupLines: [line],
        quantityLines: [drywall],
      );
      final bloc = buildBloc()..add(const PreviewStarted(estimateId));
      estimateStream.add(
        Right(estimate(level: EstimateDetailLevel.quantities, markup: markup)),
      );
      final loaded = await bloc.stream.firstWhere((s) => s is PreviewLoaded);
      await bloc.close();
      return loaded as PreviewLoaded;
    }

    test(
      'prints the quantity list with its order line and no price list',
      () async {
        final loaded = await openAtQuantities();

        expect(
          loaded.document.quantityList,
          const PreviewQuantityList(
            sections: [
              PreviewQuantitySection(
                category: MarkupCategory.material,
                rows: [
                  PreviewQuantityRow(
                    name: 'Drywall sheets',
                    quantity: 13.25,
                    unit: QuantityUnit.sheets,
                    orderQuantity: 15,
                  ),
                ],
              ),
            ],
          ),
        );
        expect(loaded.document.priceList, isNull);
        expect(loaded.document.showsValidUntil, isFalse);
        expect(loaded.document.showsTerms, isFalse);
      },
    );

    test('says the saved percentage markup is kept', () async {
      final loaded = await openAtQuantities();

      expect(loaded.quantitiesNote, const QuantitiesNotePercentMarkup(10));
    });

    test('says the saved markup of each category is kept', () async {
      final loaded = await openAtQuantities(
        markup: const MarkupConfiguration(
          overallType: MarkupType.granular,
          overallValue: MarkupValue(type: MarkupValueType.percentage, value: 0),
          materialValue: MarkupValue(
            type: MarkupValueType.percentage,
            value: 12,
          ),
        ),
      );

      expect(loaded.quantitiesNote, const QuantitiesNotePerCategoryMarkup());
    });

    test('leaves the Summary level with a price list and no note', () async {
      fakeLines.setLines(
        estimateId,
        markupLines: [line],
        quantityLines: [drywall],
      );
      final bloc = buildBloc()..add(const PreviewStarted(estimateId));
      estimateStream.add(Right(estimate(level: EstimateDetailLevel.summary)));
      final loaded =
          await bloc.stream.firstWhere((s) => s is PreviewLoaded)
              as PreviewLoaded;
      await bloc.close();

      expect(loaded.quantitiesNote, isNull);
      expect(loaded.document.quantityList, isNull);
      expect(loaded.document.priceList!.totalCents, 110000);
      expect(loaded.document.showsValidUntil, isTrue);
    });
  });

  group('the storyboard example', () {
    const storyboardLines = [
      MarkupLine(
        id: 'flooring',
        category: MarkupCategory.material,
        quantity: 410.67,
        unitPriceCents: 250,
        costCents: 102668,
      ),
      MarkupLine(
        id: 'paint',
        category: MarkupCategory.material,
        quantity: 3.3,
        unitPriceCents: 5200,
        costCents: 17160,
      ),
      MarkupLine(
        id: 'drywall',
        category: MarkupCategory.material,
        quantity: 14.575,
        unitPriceCents: 1450,
        costCents: 21134,
      ),
      MarkupLine(
        id: 'seamTape',
        category: MarkupCategory.material,
        quantity: 3,
        unitPriceCents: 900,
        costCents: 2700,
      ),
      MarkupLine(
        id: 'hangAndFinish',
        category: MarkupCategory.labor,
        quantity: 16,
        unitPriceCents: 5200,
        costCents: 83200,
      ),
      MarkupLine(
        id: 'closetShelving',
        category: MarkupCategory.labor,
        quantity: 10,
        unitPriceCents: 7250,
        costCents: 72500,
      ),
      MarkupLine(
        id: 'excavator',
        category: MarkupCategory.equipment,
        quantity: 4,
        unitPriceCents: 14500,
        costCents: 58000,
      ),
      MarkupLine(
        id: 'delivery',
        category: MarkupCategory.equipment,
        quantity: 1,
        unitPriceCents: 8500,
        costCents: 8500,
      ),
    ];
    const fifteenPercent = MarkupConfiguration(
      overallType: MarkupType.overall,
      overallValue: MarkupValue(type: MarkupValueType.percentage, value: 15),
    );

    PreviewPriceList priceListOf(PreviewBloc bloc) =>
        (bloc.state as PreviewLoaded).document.priceList!;

    blocTest<PreviewBloc, PreviewState>(
      'with the markup in the prices, prints the three charges and the total',
      setUp: () => fakeLines.setLines(estimateId, markupLines: storyboardLines),
      build: buildBloc,
      act: (bloc) {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.add(Right(estimate(markup: fifteenPercent)));
      },
      verify: (bloc) {
        final list = priceListOf(bloc);
        expect(list.rows.map((row) => row.amountCents), [
          165423,
          179060,
          76475,
        ]);
        expect(list.totalCents, 420958);
      },
    );

    blocTest<PreviewBloc, PreviewState>(
      'with the markup as its own line, prints the costs, subtotal and markup',
      setUp: () => fakeLines.setLines(estimateId, markupLines: storyboardLines),
      build: buildBloc,
      act: (bloc) {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.add(
          Right(estimate(markup: fifteenPercent, showMarkup: true)),
        );
      },
      verify: (bloc) {
        final list = priceListOf(bloc);
        expect(list.rows.map((row) => row.amountCents), [
          143662,
          155700,
          66500,
        ]);
        expect(list.subtotalCents, 365862);
        expect(list.markup!.amountCents, 55096);
        expect(list.markup!.ratePercent, 15);
        expect(list.totalCents, 420958);
      },
    );
  });

  group('saves that finish late', () {
    PreviewBloc buildWithHeldSaves() {
      fakeEstimates.holdDetailLevelSaves();
      addTearDown(
        () => fakeEstimates.releaseDetailLevelSaves(Left(ServerFailure())),
      );
      return buildBloc();
    }

    Future<void> openAt(PreviewBloc bloc, CostEstimate shown) async {
      bloc.add(const PreviewStarted(estimateId));
      estimateStream.add(Right(shown));
      await bloc.stream.firstWhere((s) => s is PreviewLoaded);
    }

    blocTest<PreviewBloc, PreviewState>(
      'keeps the failure on screen when a save finishes after the document failed',
      build: buildWithHeldSaves,
      act: (bloc) async {
        await openAt(bloc, estimate());
        bloc.add(
          const PreviewDetailLevelSelected(EstimateDetailLevel.detailed),
        );
        await bloc.stream.firstWhere(
          (s) => s is PreviewLoaded && s.level == EstimateDetailLevel.detailed,
        );
        estimateStream.add(Left(ServerFailure()));
        await bloc.stream.firstWhere((s) => s is PreviewFailure);
        await fakeEstimates.detailLevelSaveStarted(1);
        final handled = bloc.levelTapHandled;
        fakeEstimates.releaseDetailLevelSaves(Left(ServerFailure()));
        await handled;
      },
      verify: (bloc) => expect(bloc.state, isA<PreviewFailure>()),
    );

    blocTest<PreviewBloc, PreviewState>(
      'shows the newest estimate when a save fails after the estimate changed',
      build: buildWithHeldSaves,
      act: (bloc) async {
        await openAt(bloc, estimate());
        bloc.add(
          const PreviewDetailLevelSelected(EstimateDetailLevel.detailed),
        );
        await bloc.stream.firstWhere(
          (s) => s is PreviewLoaded && s.level == EstimateDetailLevel.detailed,
        );
        estimateStream.add(
          Right(estimate().copyWith(estimateName: 'Bedroom 3')),
        );
        await bloc.stream.firstWhere(
          (s) => s is PreviewLoaded && s.document.estimateName == 'Bedroom 3',
        );
        await fakeEstimates.detailLevelSaveStarted(1);
        fakeEstimates.completeDetailLevelSave(1, Left(ServerFailure()));
        await bloc.stream.firstWhere(
          (s) => s is PreviewLoaded && s.levelSaveFailure != null,
        );
      },
      verify: (bloc) {
        final state = bloc.state as PreviewLoaded;
        expect(state.document.estimateName, 'Bedroom 3');
        expect(state.level, EstimateDetailLevel.detailed);
      },
    );

    blocTest<PreviewBloc, PreviewState>(
      'saves taps one after the other, in the order they were made',
      build: buildWithHeldSaves,
      act: (bloc) async {
        await openAt(bloc, estimate());
        bloc.add(
          const PreviewDetailLevelSelected(EstimateDetailLevel.detailed),
        );
        await bloc.stream.firstWhere(
          (s) => s is PreviewLoaded && s.level == EstimateDetailLevel.detailed,
        );
        bloc.add(
          const PreviewDetailLevelSelected(EstimateDetailLevel.quantities),
        );
        await fakeEstimates.detailLevelSaveStarted(1);
        fakeEstimates.completeDetailLevelSave(1, Right(estimate()));
        await bloc.stream.firstWhere(
          (s) =>
              s is PreviewLoaded && s.level == EstimateDetailLevel.quantities,
        );
        await fakeEstimates.detailLevelSaveStarted(2);
        fakeEstimates.completeDetailLevelSave(2, Right(estimate()));
      },
      verify: (bloc) => expect(fakeEstimates.detailLevelSaveLog.take(3), [
        'start:detailed',
        'end:detailed',
        'start:quantities',
      ]),
    );
  });

  group('a tap while the opening level is read', () {
    late Completer<void> releaseRead;

    blocTest<PreviewBloc, PreviewState>(
      'is ignored and saves nothing',
      build: () {
        releaseRead = Completer<void>();
        fakeDeviceSpace
          ..readStarted = Completer<void>()
          ..holdReadsUntil = releaseRead.future;
        addTearDown(() {
          if (!releaseRead.isCompleted) releaseRead.complete();
        });
        return buildBloc();
      },
      act: (bloc) async {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.add(Right(estimate()));
        await fakeDeviceSpace.readStarted.future;
        final handled = bloc.levelTapHandled;
        bloc.add(
          const PreviewDetailLevelSelected(EstimateDetailLevel.detailed),
        );
        await handled;
        releaseRead.complete();
        await bloc.stream.firstWhere((s) => s is PreviewLoaded);
      },
      verify: (bloc) {
        expect(
          (bloc.state as PreviewLoaded).level,
          EstimateDetailLevel.summary,
        );
        expect(fakeEstimates.savedDetailLevels, isEmpty);
      },
    );
  });

  group('retrying after a failure', () {
    blocTest<PreviewBloc, PreviewState>(
      'replaces the first watch instead of adding a second one',
      build: buildBloc,
      act: (bloc) async {
        final firstListen = Completer<void>();
        final secondListen = Completer<void>();
        var listens = 0;
        final watched =
            StreamController<Either<Failure, CostEstimate>>.broadcast(
              onListen: () {
                listens++;
                (listens == 1 ? firstListen : secondListen).complete();
              },
            );
        addTearDown(watched.close);
        fakeEstimates.watchEstimationStream = watched.stream;

        bloc.add(const PreviewStarted(estimateId));
        await firstListen.future;
        watched.add(Left(ServerFailure()));
        await bloc.stream.firstWhere((s) => s is PreviewFailure);

        bloc.add(const PreviewStarted(estimateId));
        await secondListen.future;
        watched.add(Right(estimate()));
        await bloc.stream.firstWhere((s) => s is PreviewLoaded);
      },
      expect: () => [
        const PreviewLoading(),
        isA<PreviewFailure>(),
        const PreviewLoading(),
        isA<PreviewLoaded>(),
      ],
    );

    blocTest<PreviewBloc, PreviewState>(
      'ignores a level tap when an open document was started again and failed',
      build: buildBloc,
      act: (bloc) async {
        bloc.add(const PreviewStarted(estimateId));
        estimateStream.add(Right(estimate()));
        await bloc.stream.firstWhere((s) => s is PreviewLoaded);

        fakeLines.failure = ServerFailure();
        bloc.add(const PreviewStarted(estimateId));
        await bloc.stream.firstWhere((s) => s is PreviewFailure);

        final handled = bloc.levelTapHandled;
        bloc.add(
          const PreviewDetailLevelSelected(EstimateDetailLevel.detailed),
        );
        await handled;
      },
      expect: () => [
        const PreviewLoading(),
        isA<PreviewLoaded>(),
        const PreviewLoading(),
        PreviewFailure(ServerFailure()),
      ],
    );
  });

  group('events', () {
    test('two taps on the same level are equal, other levels are not', () {
      for (final level in EstimateDetailLevel.values) {
        final others = EstimateDetailLevel.values.where((it) => it != level);

        expect(
          PreviewDetailLevelSelected(level),
          PreviewDetailLevelSelected(level),
        );
        for (final other in others) {
          expect(
            PreviewDetailLevelSelected(level),
            isNot(PreviewDetailLevelSelected(other)),
          );
        }
      }
    });

    test('two starts are equal only for the same estimate', () {
      final first = 'first-estimate';
      final second = 'second-estimate';

      expect(PreviewStarted(first), PreviewStarted(first));
      expect(PreviewStarted(first), isNot(PreviewStarted(second)));
    });
  });
}
