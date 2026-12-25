import 'package:async/async.dart';
import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/libraries/estimation/data/repositories/cost_estimation_repository_impl.dart';
import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';
import 'package:construculator/libraries/estimation/estimation_library_module.dart';
import 'package:construculator/libraries/estimation/testing/fake_cost_estimates_database.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../helpers/estimation_test_data_map_factory.dart';

void main() {
  const projectId = 'project-123';
  const estimateId = 'estimate-1';
  late CostEstimationRepository repository;
  late FakeCostEstimatesDatabase phone;

  setUpAll(() => phone = FakeCostEstimatesDatabase());

  setUp(() {
    Modular.init(_TestModule(FakeAppBootstrapFactory.create()));
    Modular.replaceInstance<PowerSyncDatabaseWrapper>(phone);
    repository = Modular.get<CostEstimationRepository>();
    (repository as CostEstimationRepositoryImpl).dispose();
    phone.reset();
    phone.seedRows([
      EstimationTestDataMapFactory.createFakeEstimationData(
        id: estimateId,
        projectId: projectId,
      ),
    ]);
  });

  tearDown(Modular.destroy);
  tearDownAll(() => phone.dispose());

  test('the name under Prepared for is saved and then removed, and the watched '
      'list shows each', () async {
    // ignore: no_direct_instantiation, reason: StreamQueue is a test utility from package:async
    final queue = StreamQueue(repository.watchEstimations(projectId));
    await queue.next;

    for (final name in ['Judy Smith', null]) {
      final result = await repository.updatePreparedForName(
        estimationId: estimateId,
        name: name,
        projectId: projectId,
      );

      expect(
        result.fold((_) => 'failed', (saved) => saved.preparedForName),
        name,
      );
      expect(
        (await queue.next).fold(
          (_) => 'failed',
          (estimates) => estimates.single.preparedForName,
        ),
        name,
      );
    }
    await queue.cancel();
  });
}

class _TestModule extends Module {
  final AppBootstrap appBootstrap;

  _TestModule(this.appBootstrap);

  @override
  List<Module> get imports => [EstimationLibraryModule(appBootstrap)];
}
