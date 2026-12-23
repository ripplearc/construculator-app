import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/libraries/estimation/data/data_source/interfaces/powersync_cost_estimation_data_source.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:construculator/libraries/estimation/estimation_library_module.dart';
import 'package:construculator/libraries/estimation/testing/fake_cost_estimates_database.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../helpers/estimation_test_data_map_factory.dart';

class _TestModule extends Module {
  final AppBootstrap appBootstrap;

  _TestModule(this.appBootstrap);

  @override
  List<Module> get imports => [EstimationLibraryModule(appBootstrap)];
}

void main() {
  group('PowerSyncCostEstimationDataSource estimate settings', () {
    const estimateId = estimateIdDefault;

    late FakeCostEstimatesDatabase fakePhone;
    late PowerSyncCostEstimationDataSource dataSource;

    setUpAll(() {
      fakePhone = FakeCostEstimatesDatabase();
    });

    setUp(() {
      Modular.init(_TestModule(FakeAppBootstrapFactory.create()));
      Modular.replaceInstance<PowerSyncDatabaseWrapper>(fakePhone);
      dataSource = Modular.get<PowerSyncCostEstimationDataSource>();
      fakePhone.seedRows([
        EstimationTestDataMapFactory.createFakeEstimationData(),
      ]);
    });

    tearDown(() {
      Modular.destroy();
      fakePhone.reset();
    });

    tearDownAll(() {
      fakePhone.dispose();
    });

    const granular = MarkupConfiguration(
      overallType: MarkupType.granular,
      overallValue: MarkupValue(type: MarkupValueType.amount, value: 500),
      materialValue: MarkupValue(type: MarkupValueType.percentage, value: 20),
      laborValue: MarkupValue(type: MarkupValueType.amount, value: 200),
      equipmentValue: MarkupValue(type: MarkupValueType.percentage, value: 10),
    );

    group('updateEstimationMarkupById', () {
      test('writes every markup column in one update', () async {
        final updated = await dataSource.updateEstimationMarkupById(
          id: estimateId,
          markup: granular,
        );

        final call = fakePhone.executeCalls.single;
        expect(
          call.sql,
          'UPDATE cost_estimates SET markup_type = ?, '
          'overall_markup_value_type = ?, overall_markup_value = ?, '
          'material_markup_value_type = ?, material_markup_value = ?, '
          'labor_markup_value_type = ?, labor_markup_value = ?, '
          'equipment_markup_value_type = ?, equipment_markup_value = ? '
          'WHERE id = ? AND is_locked = 0',
        );
        expect(call.parameters, [
          'granular',
          'amount',
          500.0,
          'percentage',
          20.0,
          'amount',
          200.0,
          'percentage',
          10.0,
          estimateId,
        ]);
        expect(fakePhone.writeTransactionCallCount, 1);
        expect(updated!.markupType, 'granular');
        expect(updated.laborMarkupValueType, 'amount');
        expect(updated.laborMarkupValue, 200);
      });

      test('clears a granular part the markup leaves out', () async {
        const overallOnly = MarkupConfiguration(
          overallType: MarkupType.overall,
          overallValue: MarkupValue(
            type: MarkupValueType.percentage,
            value: 15,
          ),
        );

        final updated = await dataSource.updateEstimationMarkupById(
          id: estimateId,
          markup: overallOnly,
        );

        expect(updated!.markupType, 'overall');
        expect(updated.overallMarkupValue, 15);
        expect(updated.materialMarkupValueType, isNull);
        expect(updated.materialMarkupValue, isNull);
        expect(updated.laborMarkupValue, isNull);
        expect(updated.equipmentMarkupValue, isNull);
      });

      test(
        'leaves the name, the lock and the last edited date alone',
        () async {
          final before = (await dataSource.loadEstimationById(estimateId))!;

          final updated = await dataSource.updateEstimationMarkupById(
            id: estimateId,
            markup: granular,
          );

          expect(updated!.estimateName, before.estimateName);
          expect(updated.isLocked, before.isLocked);
          expect(updated.updatedAt, before.updatedAt);
          expect(updated.showMarkup, before.showMarkup);
        },
      );

      test('keeps the markup of a locked row and shows it is locked', () async {
        fakePhone.replaceRow(
          EstimationTestDataMapFactory.createFakeEstimationData(
            isLocked: true,
            lockedByUserId: userIdDefault,
            lockedAt: timestampDefault,
          ),
        );

        final updated = await dataSource.updateEstimationMarkupById(
          id: estimateId,
          markup: granular,
        );

        expect(updated!.isLocked, isTrue);
        expect(updated.markupType, markupTypeOverall);
        expect(
          fakePhone.executeCalls.single.sql,
          endsWith('AND is_locked = 0'),
        );
      });

      test('returns null when the phone lacks the row', () async {
        final updated = await dataSource.updateEstimationMarkupById(
          id: 'missing',
          markup: granular,
        );

        expect(updated, isNull);
      });

      test('rethrows a write error', () async {
        final error = Exception('disk full');
        fakePhone.executeError = error;

        await expectLater(
          dataSource.updateEstimationMarkupById(
            id: estimateId,
            markup: granular,
          ),
          throwsA(same(error)),
        );
      });
    });

    group('updateEstimationDetailLevelById', () {
      test('writes only detail_level, spelled as the server does', () async {
        for (final level in EstimateDetailLevel.values) {
          await dataSource.updateEstimationDetailLevelById(
            id: estimateId,
            detailLevel: level,
          );
        }

        expect(fakePhone.executeCalls.map((call) => call.sql).toSet(), {
          'UPDATE cost_estimates SET detail_level = ? WHERE id = ?',
        });
        expect(fakePhone.executeCalls.map((call) => call.parameters.first), [
          'detailed',
          'summary',
          'quantities',
        ]);
      });

      test('returns the row with the new level', () async {
        final updated = await dataSource.updateEstimationDetailLevelById(
          id: estimateId,
          detailLevel: EstimateDetailLevel.quantities,
        );

        expect(updated!.detailLevel, 'quantities');
      });

      test('returns null when the phone lacks the row', () async {
        final updated = await dataSource.updateEstimationDetailLevelById(
          id: 'missing',
          detailLevel: EstimateDetailLevel.summary,
        );

        expect(updated, isNull);
      });
    });

    test('a locked row still takes a level and a switch', () async {
      fakePhone.replaceRow(
        EstimationTestDataMapFactory.createFakeEstimationData(
          isLocked: true,
          lockedByUserId: userIdDefault,
          lockedAt: timestampDefault,
        ),
      );

      await dataSource.updateEstimationDetailLevelById(
        id: estimateId,
        detailLevel: EstimateDetailLevel.quantities,
      );
      final updated = await dataSource.updateEstimationShowMarkupById(
        id: estimateId,
        showMarkup: true,
      );

      expect(updated!.detailLevel, 'quantities');
      expect(updated.showMarkup, isTrue);
    });

    group('updateEstimationPreparedForNameById', () {
      test('writes only the name and returns the row with it', () async {
        final updated = await dataSource.updateEstimationPreparedForNameById(
          id: estimateId,
          name: 'Judy Smith',
        );

        expect(
          fakePhone.executeCalls.single.sql,
          'UPDATE cost_estimates SET prepared_for_name = ? WHERE id = ?',
        );
        expect(updated!.preparedForName, 'Judy Smith');
      });

      test('a null name removes the saved one', () async {
        await dataSource.updateEstimationPreparedForNameById(
          id: estimateId,
          name: 'Judy Smith',
        );

        final updated = await dataSource.updateEstimationPreparedForNameById(
          id: estimateId,
          name: null,
        );

        expect(updated!.preparedForName, isNull);
      });

      test('returns null when the phone lacks the row', () async {
        final updated = await dataSource.updateEstimationPreparedForNameById(
          id: 'missing',
          name: 'Judy Smith',
        );

        expect(updated, isNull);
      });
    });

    group('updateEstimationShowMarkupById', () {
      test('writes show_markup as 1 and 0', () async {
        await dataSource.updateEstimationShowMarkupById(
          id: estimateId,
          showMarkup: true,
        );
        await dataSource.updateEstimationShowMarkupById(
          id: estimateId,
          showMarkup: false,
        );

        expect(fakePhone.executeCalls.map((call) => call.sql).toSet(), {
          'UPDATE cost_estimates SET show_markup = ? WHERE id = ?',
        });
        expect(fakePhone.executeCalls.map((call) => call.parameters), [
          [1, estimateId],
          [0, estimateId],
        ]);
      });

      test('writes a value the row already has again', () async {
        await dataSource.updateEstimationShowMarkupById(
          id: estimateId,
          showMarkup: true,
        );
        await dataSource.updateEstimationShowMarkupById(
          id: estimateId,
          showMarkup: true,
        );

        expect(fakePhone.executeCalls.map((call) => call.parameters), [
          [1, estimateId],
          [1, estimateId],
        ]);
      });

      test('returns the row with the new switch', () async {
        final updated = await dataSource.updateEstimationShowMarkupById(
          id: estimateId,
          showMarkup: true,
        );

        expect(updated!.showMarkup, isTrue);
      });

      test('returns null when the phone lacks the row', () async {
        final updated = await dataSource.updateEstimationShowMarkupById(
          id: 'missing',
          showMarkup: true,
        );

        expect(updated, isNull);
      });
    });

    test('quick taps reach the phone in the order they were made', () async {
      const fifteenPercent = MarkupConfiguration(
        overallType: MarkupType.overall,
        overallValue: MarkupValue(type: MarkupValueType.percentage, value: 15),
      );

      final first = dataSource.updateEstimationMarkupById(
        id: estimateId,
        markup: granular,
      );
      final second = dataSource.updateEstimationMarkupById(
        id: estimateId,
        markup: fifteenPercent,
      );
      await Future.wait([first, second]);

      expect(fakePhone.executeCalls.map((call) => call.parameters[0]), [
        'granular',
        'overall',
      ]);
      final stored = (await dataSource.loadEstimationById(estimateId))!;
      expect(stored.markupType, 'overall');
      expect(stored.overallMarkupValue, 15);
    });
  });
}
