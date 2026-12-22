import 'package:construculator/libraries/project/domain/repositories/project_contact_repository.dart';
import 'package:construculator/libraries/project/project_library_module.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/fake_app_bootstrap_factory.dart';

class _TestModule extends Module {
  @override
  List<Module> get imports => [
    ProjectLibraryModule(
      FakeAppBootstrapFactory.create(
        supabaseWrapper: FakeSupabaseWrapper(clock: FakeClockImpl()),
      ),
    ),
  ];
}

void main() {
  test('the project library module provides the contact repository', () {
    Modular.init(_TestModule());
    addTearDown(Modular.destroy);

    expect(Modular.tryGet<ProjectContactRepository>(), isNotNull);
  });
}
