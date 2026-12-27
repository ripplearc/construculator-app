import 'dart:async';

import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:construculator/libraries/estimation/domain/enums/estimation_sort_option.dart';
import 'package:construculator/libraries/estimation/testing/fake_cost_estimation_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeCostEstimationRepository repository;

  setUp(() {
    repository = FakeCostEstimationRepository();
  });

  group('FakeCostEstimationRepository', () {
    test('watchEstimations returns stream and updates variables', () {
      final stream = repository.watchEstimations(
        'project1',
        sortBy: EstimationSortOption.createdAt,
        ascending: true,
        limit: 10,
      );

      expect(stream, equals(repository.streamToReturn));
      expect(repository.lastProjectId, equals('project1'));
      expect(repository.lastSortBy, equals(EstimationSortOption.createdAt));
      expect(repository.lastAscending, isTrue);
      expect(repository.lastLimit, equals(10));
    });

    group('held detail level saves', () {
      const estimationId = 'est-1';
      final estimate = CostEstimate.defaultEstimate(createdAt: DateTime.now());

      Future<Either<Failure, CostEstimate>> save(EstimateDetailLevel level) =>
          repository.updateDetailLevel(
            estimationId: estimationId,
            detailLevel: level,
            projectId: 'p1',
          );

      test('without a hold the save answers with saveResult at once', () async {
        repository.saveResult = Right(estimate);

        final result = await save(EstimateDetailLevel.detailed);

        expect(result.getRightOrNull(), estimate);
        expect(repository.detailLevelSaveLog, isEmpty);
        expect(repository.savedDetailLevels, [EstimateDetailLevel.detailed]);
      });

      test('a held save waits until the test completes it', () async {
        repository.holdDetailLevelSaves();
        Either<Failure, CostEstimate>? answer;
        final pending = save(
          EstimateDetailLevel.detailed,
        ).then((r) => answer = r);

        await repository.detailLevelSaveStarted(1);
        expect(answer, isNull);
        expect(repository.detailLevelSaveLog, ['start:detailed']);

        repository.completeDetailLevelSave(1, Right(estimate));
        await pending;

        expect(answer!.getRightOrNull(), estimate);
        expect(repository.detailLevelSaveLog, [
          'start:detailed',
          'end:detailed',
        ]);
      });

      test('detailLevelSaveStarted waits for the count it is given', () async {
        repository.holdDetailLevelSaves();
        var secondStarted = false;
        unawaited(
          repository
              .detailLevelSaveStarted(2)
              .then((_) => secondStarted = true),
        );
        unawaited(save(EstimateDetailLevel.detailed));
        await repository.detailLevelSaveStarted(1);
        expect(secondStarted, isFalse);

        unawaited(save(EstimateDetailLevel.quantities));
        await repository.detailLevelSaveStarted(2);

        expect(secondStarted, isTrue);
      });

      test('a finished save can fail', () async {
        repository.holdDetailLevelSaves();
        final pending = save(EstimateDetailLevel.detailed);
        await repository.detailLevelSaveStarted(1);

        repository.completeDetailLevelSave(1, Left(ServerFailure()));

        expect((await pending).getLeftOrNull(), isA<ServerFailure>());
      });

      test('release finishes only the saves that are still waiting', () async {
        repository.holdDetailLevelSaves();
        final first = save(EstimateDetailLevel.detailed);
        final second = save(EstimateDetailLevel.quantities);
        await repository.detailLevelSaveStarted(2);
        repository.completeDetailLevelSave(1, Right(estimate));

        repository.releaseDetailLevelSaves(Left(ServerFailure()));

        expect((await first).isRight(), isTrue);
        expect((await second).isLeft(), isTrue);
      });
    });

    test('getEstimation returns the set result and records the ID', () async {
      final estimate = CostEstimate.defaultEstimate(createdAt: DateTime.now());
      repository.getEstimationResult = Right(estimate);

      final result = await repository.getEstimation('est-1');

      expect(result.getRightOrNull(), equals(estimate));
      expect(repository.lastGetEstimationId, equals('est-1'));
    });

    test('getEstimation throws UnimplementedError when no result is set', () {
      expect(() => repository.getEstimation('est-1'), throwsUnimplementedError);
    });

    test('watchEstimation returns the set stream and records the ID', () async {
      final estimate = CostEstimate.defaultEstimate(createdAt: DateTime.now());
      repository.watchEstimationStream = Stream.value(Right(estimate));

      final result = await repository.watchEstimation('est-1').single;

      expect(result.getRightOrNull(), equals(estimate));
      expect(repository.lastWatchEstimationId, equals('est-1'));
    });

    test('watchEstimation throws UnimplementedError when no stream is set', () {
      expect(
        () => repository.watchEstimation('est-1'),
        throwsUnimplementedError,
      );
    });

    test('changeLockStatus throws UnimplementedError', () {
      expect(
        () => repository.changeLockStatus(
          estimationId: '1',
          isLocked: true,
          projectId: 'p1',
        ),
        throwsUnimplementedError,
      );
    });

    test('createEstimation throws UnimplementedError', () {
      final estimation = CostEstimate.defaultEstimate(
        createdAt: DateTime.now(),
      );
      expect(
        () => repository.createEstimation(estimation),
        throwsUnimplementedError,
      );
    });

    test('deleteEstimation throws UnimplementedError', () {
      expect(
        () => repository.deleteEstimation('1', 'p1'),
        throwsUnimplementedError,
      );
    });

    test(
      'the save methods return saveResult and record what was saved',
      () async {
        final saved = CostEstimate.defaultEstimate();
        repository.saveResult = Right(saved);
        const markup = MarkupConfiguration(
          overallType: MarkupType.overall,
          overallValue: MarkupValue(type: MarkupValueType.amount, value: 500),
        );

        final markupResult = await repository.updateMarkupConfiguration(
          estimationId: 'e1',
          markupConfiguration: markup,
          projectId: 'p1',
        );
        final levelResult = await repository.updateDetailLevel(
          estimationId: 'e1',
          detailLevel: EstimateDetailLevel.quantities,
          projectId: 'p1',
        );
        final switchResult = await repository.updateShowMarkup(
          estimationId: 'e1',
          showMarkup: true,
          projectId: 'p1',
        );

        final nameResult = await repository.updatePreparedForName(
          estimationId: 'e1',
          name: 'Judy Smith',
          projectId: 'p1',
        );

        expect(nameResult.getRightOrNull(), saved);
        expect(repository.savedPreparedForNames, ['Judy Smith']);
        expect(repository.lastPreparedForEstimationId, 'e1');
        expect(repository.lastPreparedForProjectId, 'p1');
        expect(markupResult.getRightOrNull(), saved);
        expect(levelResult.getRightOrNull(), saved);
        expect(switchResult.getRightOrNull(), saved);
        expect(repository.savedMarkups, [markup]);
        expect(repository.savedDetailLevels, [EstimateDetailLevel.quantities]);
        expect(repository.savedShowMarkups, [true]);
      },
    );

    test(
      'the save methods throw UnimplementedError when no result is set',
      () async {
        const markup = MarkupConfiguration(
          overallType: MarkupType.overall,
          overallValue: MarkupValue(type: MarkupValueType.amount, value: 500),
        );

        await expectLater(
          repository.updateMarkupConfiguration(
            estimationId: 'e1',
            markupConfiguration: markup,
            projectId: 'p1',
          ),
          throwsUnimplementedError,
        );
        await expectLater(
          repository.updateDetailLevel(
            estimationId: 'e1',
            detailLevel: EstimateDetailLevel.summary,
            projectId: 'p1',
          ),
          throwsUnimplementedError,
        );
        await expectLater(
          repository.updateShowMarkup(
            estimationId: 'e1',
            showMarkup: false,
            projectId: 'p1',
          ),
          throwsUnimplementedError,
        );
        await expectLater(
          repository.updatePreparedForName(
            estimationId: 'e1',
            name: null,
            projectId: 'p1',
          ),
          throwsUnimplementedError,
        );
      },
    );

    test('dispose does not throw', () {
      expect(() => repository.dispose(), returnsNormally);
    });

    test('fetchInitialEstimations throws UnimplementedError', () {
      expect(
        () => repository.fetchInitialEstimations('p1'),
        throwsUnimplementedError,
      );
    });

    test('hasMoreEstimations throws UnimplementedError', () {
      expect(
        () => repository.hasMoreEstimations('p1'),
        throwsUnimplementedError,
      );
    });

    test('loadMoreEstimations throws UnimplementedError', () {
      expect(
        () => repository.loadMoreEstimations('p1'),
        throwsUnimplementedError,
      );
    });

    test('renameEstimation throws UnimplementedError', () {
      expect(
        () => repository.renameEstimation(
          estimationId: '1',
          newName: 'New Name',
          projectId: 'p1',
        ),
        throwsUnimplementedError,
      );
    });
  });
}
