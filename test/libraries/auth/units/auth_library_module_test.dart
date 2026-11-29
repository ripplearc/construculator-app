import 'dart:async';

import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/libraries/auth/auth_library_module.dart';
import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/data/models/auth_state.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/interfaces/auth_notifier.dart';
import 'package:construculator/libraries/auth/interfaces/auth_notifier_controller.dart';
import 'package:construculator/libraries/session/testing/fake_session_service.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/fake_app_bootstrap_factory.dart';

class _TestModule extends Module {
  final AppBootstrap bootstrap;
  _TestModule(this.bootstrap);

  @override
  List<Module> get imports => [AuthLibraryModule(bootstrap)];
}

void main() {
  late FakeSessionService sessionService;
  late FakeSupabaseWrapper supabase;

  setUp(() {
    sessionService = FakeSessionService();
    final bootstrap = FakeAppBootstrapFactory.create(
      sessionService: sessionService,
    );
    supabase = bootstrap.supabaseWrapper as FakeSupabaseWrapper;
    Modular.init(_TestModule(bootstrap));
  });

  tearDown(Modular.destroy);

  test(
    'disposing the AuthManager binding stops it reacting to auth events',
    () async {
      Modular.get<AuthManager>();
      final state = Modular.get<CheckFinishedState>();
      final statuses = <AuthStatus>[];
      final firstAuthenticated = Completer<void>();
      final marker = Completer<void>();
      final subscription = Modular.get<AuthNotifier>().onAuthStateChanged
          .listen((authState) {
            statuses.add(authState.status);
            if (authState.status == AuthStatus.connectionError) {
              marker.complete();
            }
            if (authState.status == AuthStatus.authenticated &&
                !firstAuthenticated.isCompleted) {
              firstAuthenticated.complete();
            }
          });
      addTearDown(subscription.cancel);
      FakeUser user(String id) =>
          FakeUser(id: id, email: '$id@example.com', createdAt: '2026-11-01');

      supabase.setCurrentUser(user('first'));
      state.settle(result: const FinishedFor('first'), isNewestEvent: true);
      await firstAuthenticated.future;
      final authenticatedBefore = statuses
          .where((status) => status == AuthStatus.authenticated)
          .length;

      Modular.dispose<AuthManager>();
      supabase.setCurrentUser(user('second'));
      state.settle(result: const FinishedFor('second'), isNewestEvent: true);
      await state.whenFinishedFor('second');
      Modular.get<AuthNotifierController>().emitAuthStateChanged(
        const AuthState(status: AuthStatus.connectionError),
      );
      await marker.future;

      expect(
        statuses.where((status) => status == AuthStatus.authenticated),
        hasLength(authenticatedBefore),
        reason: 'an auth event reached the manager after dispose',
      );
    },
  );
}
