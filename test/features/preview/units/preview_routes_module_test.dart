import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/preview/domain/entities/preview_lines_entity.dart';
import 'package:construculator/features/preview/domain/repositories/markup_lines_repository.dart';
import 'package:construculator/features/preview/domain/repositories/preview_lines_repository.dart';
import 'package:construculator/features/preview/presentation/bloc/preview_bloc/preview_bloc.dart';
import 'package:construculator/features/preview/preview_routes_module.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/fake_cost_items_database.dart';

void main() {
  tearDown(Modular.destroy);

  group('PreviewRoutesModule', () {
    final bootstrap = FakeAppBootstrapFactory.create();

    setUp(() {
      Modular.init(PreviewRoutesModule(bootstrap));
      Modular.bindModule(EstimationModule(bootstrap));
      Modular.replaceInstance<PowerSyncDatabaseWrapper>(
        FakeCostItemsDatabase(),
      );
    });

    test('gives the route a PreviewBloc the app can build', () {
      expect(Modular.get<PreviewBloc>(), isA<PreviewBloc>());
    });

    test('reads the cost lines of an estimate that has none', () async {
      final markup = await Modular.get<MarkupLinesRepository>().getMarkupLines(
        'estimate-1',
      );
      final lines = await Modular.get<PreviewLinesRepository>().getPreviewLines(
        'estimate-1',
      );

      expect(markup.getRightOrNull(), isEmpty);
      expect(
        lines.getRightOrNull(),
        isA<PreviewLines>().having(
          (lines) => lines.quantityLines,
          'quantityLines',
          isEmpty,
        ),
      );
    });
  });
}
