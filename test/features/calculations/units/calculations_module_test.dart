import 'package:construculator/features/calculations/calculations_module.dart';
import 'package:construculator/features/calculations/presentation/bloc/calculation_sessions_bloc/calculation_sessions_bloc.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../libraries/calculation/helpers/fake_calculation_sessions_database.dart';
import '../../../utils/fake_app_bootstrap_factory.dart';

void main() {
  group('CalculationsModule', () {
    test('registers a single root route', () {
      // ignore: no_direct_instantiation
      final routeManager = RouteManager();
      CalculationsModule(FakeAppBootstrapFactory.create()).routes(routeManager);

      expect(routeManager.allRoutes, hasLength(1));
      expect(routeManager.allRoutes.single, isA<ChildRoute>());
      expect(routeManager.allRoutes.single.name, equals('/'));
    });

    group('bindings', () {
      final database = FakeCalculationSessionsDatabase();

      setUp(() {
        Modular.init(
          CalculationsModule(
            FakeAppBootstrapFactory.create(
              supabaseWrapper: FakeSupabaseWrapper(clock: FakeClockImpl())
                ..setInternalUserId('user-1'),
              powerSyncDatabase: database,
            ),
          ),
        );
      });

      tearDown(() {
        Modular.destroy();
      });

      tearDownAll(() async {
        await database.closeChanges();
      });

      test('binds a fresh sessions bloc over the library\'s repository', () {
        final bloc = Modular.get<CalculationSessionsBloc>();
        expect(bloc, isNot(same(Modular.get<CalculationSessionsBloc>())));
        expect(bloc.state, const CalculationSessionsLoading());
      });
    });
  });
}
