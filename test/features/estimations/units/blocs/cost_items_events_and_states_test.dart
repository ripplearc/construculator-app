import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/entities/unfinished_cost_line_entity.dart';
import 'package:construculator/features/estimation/presentation/bloc/cost_items_bloc/cost_items_bloc.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/cost_line_test_items.dart';

void main() {
  group('CostItems events and states', () {
    const estimateId = 'estimate-1';

    CostItemsLoaded loadedWith(
      List<CostItem> items, [
      UnfinishedCostLine? unfinishedLine,
    ]) => CostItemsLoaded(
      items: items,
      materialsSubtotal: 0,
      laborSubtotal: 0,
      equipmentSubtotal: 0,
      unfinishedLine: unfinishedLine,
    );

    test('loaded state splits its lines by section, oldest first', () {
      final state = CostItemsLoaded(
        items: [
          equipmentLine(id: 'q1'),
          materialLine(id: 'm1'),
          materialLine(id: 'm2'),
        ],
        materialsSubtotal: 0,
        laborSubtotal: 0,
        equipmentSubtotal: 0,
      );

      expect(state.materialLines.map((line) => line.id), ['m1', 'm2']);
      expect(state.laborLines, isEmpty);
      expect(state.equipmentLines.map((line) => line.id), ['q1']);
    });

    test('loaded state holds no cost only with no line and no unfinished '
        'line', () {
      final unfinished = unfinishedLine(estimateId: estimateId);

      expect(loadedWith(const []).holdsNoCost, isTrue);
      expect(loadedWith(const [], unfinished).holdsNoCost, isFalse);
      expect(loadedWith([materialLine(id: 'm1')]).holdsNoCost, isFalse);
      expect(
        loadedWith([materialLine(id: 'm1')], unfinished).holdsNoCost,
        isFalse,
      );
    });

    test('loaded state puts the unfinished line only in the section of its '
        'form', () {
      final state = loadedWith(
        const [],
        unfinishedLine(estimateId: estimateId),
      );

      expect(
        state.unfinishedLineIn(CostItemType.material),
        unfinishedLine(estimateId: estimateId),
      );
      expect(state.unfinishedLineIn(CostItemType.labor), isNull);
      expect(state.unfinishedLineIn(CostItemType.equipment), isNull);
    });

    test('a section that holds only the unfinished line holds a line', () {
      final state = loadedWith([
        laborLine(),
      ], unfinishedLine(estimateId: estimateId));

      expect(state.holdsNoLineIn(CostItemType.material), isFalse);
      expect(state.holdsNoLineIn(CostItemType.labor), isFalse);
      expect(state.holdsNoLineIn(CostItemType.equipment), isTrue);
    });

    test('loaded states with different unfinished lines are not equal', () {
      expect(
        loadedWith(const [], unfinishedLine(estimateId: estimateId)),
        isNot(loadedWith(const [])),
      );
      expect(
        loadedWith(
          const [],
        ).withUnfinishedLine(unfinishedLine(estimateId: estimateId)),
        loadedWith(const [], unfinishedLine(estimateId: estimateId)),
      );
    });

    test('requests for the same estimate are equal', () {
      expect(
        const CostItemsRequested('estimate-1'),
        const CostItemsRequested('estimate-1'),
      );
    });

    test('requests for different estimates are not equal', () {
      expect(
        const CostItemsRequested('estimate-1'),
        isNot(const CostItemsRequested('estimate-2')),
      );
    });

    test('unfinished line refreshes are equal', () {
      expect(
        const CostItemsUnfinishedLineRefreshed(),
        const CostItemsUnfinishedLineRefreshed(),
      );
    });

    test('refreshes are equal', () {
      final first = CostItemsRefreshed();
      final second = CostItemsRefreshed();

      expect(first, second);
    });

    test('initial and loading states are each equal to themselves', () {
      final initial = CostItemsInitial();
      final loading = CostItemsLoading();

      expect(initial, CostItemsInitial());
      expect(loading, CostItemsLoading());
      expect(initial, isNot(loading));
    });

    test('loaded state can be previewed only when it has a line', () {
      const empty = CostItemsLoaded(
        items: [],
        materialsSubtotal: 0,
        laborSubtotal: 0,
        equipmentSubtotal: 0,
      );
      final withLine = CostItemsLoaded(
        items: [materialLine(id: 'm1')],
        materialsSubtotal: 0,
        laborSubtotal: 0,
        equipmentSubtotal: 0,
      );

      expect([empty.canPreview, withLine.canPreview], [false, true]);
    });

    test('loaded states with the same subtotals are equal', () {
      const loaded = CostItemsLoaded(
        items: [],
        materialsSubtotal: 1,
        laborSubtotal: 2,
        equipmentSubtotal: 3,
      );

      expect(
        loaded,
        const CostItemsLoaded(
          items: [],
          materialsSubtotal: 1,
          laborSubtotal: 2,
          equipmentSubtotal: 3,
        ),
      );
      expect(
        loaded,
        isNot(
          const CostItemsLoaded(
            items: [],
            materialsSubtotal: 1,
            laborSubtotal: 2,
            equipmentSubtotal: 4,
          ),
        ),
      );
    });

    test('failure states are equal when they hold the same failure', () {
      const failure = EstimationFailure(
        errorType: EstimationErrorType.timeoutError,
      );

      expect(const CostItemsFailure(failure), const CostItemsFailure(failure));
      expect(
        const CostItemsFailure(failure),
        isNot(const CostItemsFailure(failure, failedLoads: 2)),
      );
      expect(
        const CostItemsFailure(failure),
        isNot(
          const CostItemsFailure(
            EstimationFailure(errorType: EstimationErrorType.connectionError),
          ),
        ),
      );
    });
  });
}
