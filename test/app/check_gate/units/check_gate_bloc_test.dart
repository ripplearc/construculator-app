import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/app/check_gate/check_gate_bloc.dart';
import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/testing/fake_blocked_recovery.dart';
import 'package:construculator/libraries/auth/check/testing/fake_check_finished_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeCheckFinishedState checkState;
  late FakeBlockedRecovery recovery;

  setUp(() {
    checkState = FakeCheckFinishedState();
    recovery = FakeBlockedRecovery();
  });
  tearDown(() => checkState.dispose());

  CheckGateBloc buildBloc() =>
      // ignore: no_direct_instantiation, reason: the bloc under test is built from its fake
      CheckGateBloc(checkFinishedState: checkState, blockedRecovery: recovery);

  group('CheckGateBloc', () {
    test('starts holding while the check runs', () {
      expect(buildBloc().state, const CheckGateHolding());
    });

    test('starts on the retry screen without Erase when already blocked', () {
      recovery.offersErase = true;
      checkState.emit(const Blocked('user-a'));

      expect(buildBloc().state, const CheckGateBlocked(canErase: false));
    });

    test('a blocked gate with a sign-out error differs from one without', () {
      expect(
        const CheckGateBlocked(canErase: false, hasSignOutError: true),
        isNot(const CheckGateBlocked(canErase: false)),
      );
    });

    blocTest<CheckGateBloc, CheckGateState>(
      'does not ask recovery about Erase when the check is not blocked',
      build: buildBloc,
      act: (bloc) async {
        var askedAboutErase = false;
        recovery.onShouldOfferErase = () => askedAboutErase = true;
        bloc.add(const CheckGateStarted());
        await bloc.stream.first;
        checkState.emit(const FinishedNobodySignedIn());
        await bloc.stream.first;
        expect(askedAboutErase, isFalse);
      },
      expect: () => [const CheckGateHolding(), const CheckGateReleased()],
    );

    test('starts released when the check already finished', () {
      checkState.emit(const FinishedFor('user-a'));

      expect(buildBloc().state, const CheckGateReleased());
    });

    blocTest<CheckGateBloc, CheckGateState>(
      'releases when the check finishes for a user',
      build: buildBloc,
      act: (bloc) async {
        bloc.add(const CheckGateStarted());
        await bloc.stream.first;
        checkState.emit(const FinishedFor('user-a'));
      },
      expect: () => [const CheckGateHolding(), const CheckGateReleased()],
    );

    blocTest<CheckGateBloc, CheckGateState>(
      'releases when the check finishes with nobody signed in',
      build: buildBloc,
      act: (bloc) async {
        bloc.add(const CheckGateStarted());
        await bloc.stream.first;
        checkState.emit(const FinishedNobodySignedIn());
      },
      expect: () => [const CheckGateHolding(), const CheckGateReleased()],
    );

    blocTest<CheckGateBloc, CheckGateState>(
      'holds again when a different user arrives',
      setUp: () => checkState.emit(const FinishedFor('user-a')),
      build: buildBloc,
      act: (bloc) async {
        bloc.add(const CheckGateStarted());
        await bloc.stream.first;
        checkState.emit(const Checking());
      },
      expect: () => [const CheckGateReleased(), const CheckGateHolding()],
    );

    blocTest<CheckGateBloc, CheckGateState>(
      'shows the retry screen without Erase when blocked',
      setUp: () => checkState.emit(const FinishedFor('user-a')),
      build: buildBloc,
      act: (bloc) async {
        bloc.add(const CheckGateStarted());
        await bloc.stream.first;
        checkState.emit(const Blocked('user-a'));
      },
      expect: () => [
        const CheckGateReleased(),
        const CheckGateBlocked(canErase: false),
      ],
    );

    blocTest<CheckGateBloc, CheckGateState>(
      'offers Erase on the retry screen when recovery says so',
      setUp: () {
        recovery.offersErase = true;
        checkState.emit(const Blocked('user-a'));
      },
      build: buildBloc,
      act: (bloc) => bloc.add(const CheckGateStarted()),
      expect: () => [
        const CheckGateBlocked(canErase: false),
        const CheckGateBlocked(canErase: true),
      ],
    );

    blocTest<CheckGateBloc, CheckGateState>(
      'shows the retry screen at once and keeps following the check while the '
      'answer about Erase is pending',
      setUp: () {
        recovery.offerEraseGate = Completer<void>();
        checkState.emit(const Blocked('user-a'));
      },
      build: buildBloc,
      act: (bloc) async {
        bloc.add(const CheckGateStarted());
        await bloc.stream.first;
        checkState.emit(const RestartRequired());
      },
      expect: () => [
        const CheckGateBlocked(canErase: false),
        const CheckGateRestartRequired(),
      ],
    );

    blocTest<CheckGateBloc, CheckGateState>(
      'ignores an old answer about Erase that arrives after a newer one',
      setUp: () => checkState.emit(const Blocked('user-a')),
      build: buildBloc,
      act: (bloc) async {
        final firstAnswer = Completer<void>();
        final secondAnswer = Completer<void>();
        recovery.offersErase = false;
        recovery.offerEraseGate = firstAnswer;
        bloc.add(const CheckGateStarted());
        await bloc.stream.first;
        recovery.offersErase = true;
        recovery.offerEraseGate = secondAnswer;
        bloc.add(const CheckGateRetryPressed());
        await bloc.stream.firstWhere(
          (s) => s is CheckGateBlocked && s.isWorking,
        );
        secondAnswer.complete();
        await bloc.stream.firstWhere(
          (s) => s is CheckGateBlocked && s.canErase,
        );
        firstAnswer.complete();
      },
      expect: () => [
        const CheckGateBlocked(canErase: false),
        const CheckGateBlocked(canErase: false, isWorking: true),
        const CheckGateBlocked(canErase: false),
        const CheckGateBlocked(canErase: true),
      ],
    );

    blocTest<CheckGateBloc, CheckGateState>(
      'asks for a restart when one is required, from a blocked state too',
      setUp: () => checkState.emit(const Blocked('user-a')),
      build: buildBloc,
      act: (bloc) async {
        bloc.add(const CheckGateStarted());
        await bloc.stream.first;
        checkState.emit(const RestartRequired());
      },
      expect: () => [
        const CheckGateBlocked(canErase: false),
        const CheckGateRestartRequired(),
      ],
    );

    test('starts on the restart screen when a restart is already required', () {
      checkState.emit(const RestartRequired());

      expect(buildBloc().state, const CheckGateRestartRequired());
    });

    group('on the retry screen', () {
      setUp(() => checkState.emit(const Blocked('user-a')));

      blocTest<CheckGateBloc, CheckGateState>(
        'works while Retry runs and offers Erase once the retry failed',
        build: buildBloc,
        act: (bloc) async {
          recovery.afterRetry = () => recovery.offersErase = true;
          bloc.add(const CheckGateRetryPressed());
        },
        seed: () => const CheckGateBlocked(canErase: false),
        expect: () => [
          const CheckGateBlocked(canErase: false, isWorking: true),
          const CheckGateBlocked(canErase: false),
          const CheckGateBlocked(canErase: true),
        ],
        verify: (_) => expect(recovery.retryCallCount, 1),
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'keeps Erase offered while Retry runs and after it failed',
        build: buildBloc,
        act: (bloc) {
          recovery.offersErase = true;
          bloc.add(const CheckGateRetryPressed());
        },
        seed: () => const CheckGateBlocked(canErase: true),
        expect: () => [
          const CheckGateBlocked(canErase: true, isWorking: true),
          const CheckGateBlocked(canErase: true),
        ],
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'keeps Erase offered while Sign out runs and after it failed',
        setUp: () => recovery.offersErase = true,
        build: buildBloc,
        seed: () => const CheckGateBlocked(canErase: true),
        act: (bloc) {
          recovery.signOutSucceeds = false;
          bloc.add(const CheckGateSignOutPressed());
        },
        expect: () => [
          const CheckGateBlocked(canErase: true, isWorking: true),
          const CheckGateBlocked(canErase: true, hasSignOutError: true),
        ],
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'shows the screen again when the retry finished the check',
        build: buildBloc,
        seed: () => const CheckGateBlocked(canErase: false),
        act: (bloc) async {
          recovery.afterRetry = () =>
              checkState.emit(const FinishedFor('user-a'));
          bloc.add(const CheckGateStarted());
          bloc.add(const CheckGateRetryPressed());
        },
        expect: () => [
          const CheckGateBlocked(canErase: false, isWorking: true),
          const CheckGateReleased(),
        ],
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'shows an error and stays blocked when Sign out fails',
        build: buildBloc,
        seed: () => const CheckGateBlocked(canErase: false),
        act: (bloc) {
          recovery.signOutSucceeds = false;
          bloc.add(const CheckGateSignOutPressed());
        },
        expect: () => [
          const CheckGateBlocked(canErase: false, isWorking: true),
          const CheckGateBlocked(canErase: false, hasSignOutError: true),
        ],
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'goes back to the buttons when Sign out succeeded but the check is '
        'still blocked',
        build: buildBloc,
        seed: () => const CheckGateBlocked(canErase: false),
        act: (bloc) => bloc.add(const CheckGateSignOutPressed()),
        expect: () => [
          const CheckGateBlocked(canErase: false, isWorking: true),
          const CheckGateBlocked(canErase: false),
        ],
        verify: (_) => expect(recovery.signOutCallCount, 1),
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'leaves the screen to the state when Sign out finished the check',
        build: buildBloc,
        seed: () => const CheckGateBlocked(canErase: false),
        act: (bloc) async {
          bloc.add(const CheckGateStarted());
          recovery.afterSignOut = () =>
              checkState.emit(const FinishedNobodySignedIn());
          bloc.add(const CheckGateSignOutPressed());
        },
        expect: () => [
          const CheckGateBlocked(canErase: false, isWorking: true),
          const CheckGateReleased(),
        ],
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'works while Erase runs, and goes back to the buttons if the erase '
        'did not end the check',
        setUp: () => recovery.offersErase = true,
        build: buildBloc,
        seed: () => const CheckGateBlocked(canErase: true),
        act: (bloc) => bloc.add(const CheckGateErasePressed()),
        expect: () => [
          const CheckGateBlocked(canErase: true, isWorking: true),
          const CheckGateBlocked(canErase: true),
        ],
        verify: (_) => expect(recovery.eraseCallCount, 1),
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'does not put the retry screen back over the restart screen after '
        'Erase',
        build: buildBloc,
        seed: () => const CheckGateBlocked(canErase: true),
        act: (bloc) async {
          recovery.eraseGate = Completer<void>();
          bloc.add(const CheckGateStarted());
          bloc.add(const CheckGateErasePressed());
          await bloc.stream.first;
          checkState.emit(const RestartRequired());
          recovery.eraseGate!.complete();
        },
        expect: () => [
          const CheckGateBlocked(canErase: true, isWorking: true),
          const CheckGateRestartRequired(),
        ],
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'ignores Erase until the screen offers it',
        build: buildBloc,
        seed: () => const CheckGateBlocked(canErase: false),
        act: (bloc) => bloc.add(const CheckGateErasePressed()),
        expect: () => <CheckGateState>[],
        verify: (_) => expect(recovery.eraseCallCount, 0),
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'ignores Erase while another action runs',
        build: buildBloc,
        seed: () => const CheckGateBlocked(canErase: true, isWorking: true),
        act: (bloc) => bloc.add(const CheckGateErasePressed()),
        expect: () => <CheckGateState>[],
        verify: (_) => expect(recovery.eraseCallCount, 0),
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'ignores Retry and Sign out while another action runs',
        build: buildBloc,
        seed: () => const CheckGateBlocked(canErase: false, isWorking: true),
        act: (bloc) {
          bloc.add(const CheckGateRetryPressed());
          bloc.add(const CheckGateSignOutPressed());
        },
        expect: () => <CheckGateState>[],
        verify: (_) {
          expect(recovery.retryCallCount, 0);
          expect(recovery.signOutCallCount, 0);
        },
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'does not offer Erase over the restart screen when the check asks for '
        'a restart while the answer is on its way',
        build: buildBloc,
        seed: () => const CheckGateBlocked(canErase: false),
        act: (bloc) {
          recovery.offersErase = true;
          recovery.onShouldOfferErase = () =>
              checkState.emit(const RestartRequired());
          bloc.add(const CheckGateRetryPressed());
        },
        expect: () => [
          const CheckGateBlocked(canErase: false, isWorking: true),
          const CheckGateBlocked(canErase: false),
        ],
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'goes back to the buttons when Retry fails unexpectedly',
        setUp: () => recovery.shouldThrowOnActions = true,
        build: buildBloc,
        seed: () => const CheckGateBlocked(canErase: false),
        act: (bloc) => bloc.add(const CheckGateRetryPressed()),
        expect: () => [
          const CheckGateBlocked(canErase: false, isWorking: true),
          const CheckGateBlocked(canErase: false),
        ],
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'shows the sign-out error when Sign out fails unexpectedly',
        setUp: () => recovery.shouldThrowOnActions = true,
        build: buildBloc,
        seed: () => const CheckGateBlocked(canErase: false),
        act: (bloc) => bloc.add(const CheckGateSignOutPressed()),
        expect: () => [
          const CheckGateBlocked(canErase: false, isWorking: true),
          const CheckGateBlocked(canErase: false, hasSignOutError: true),
        ],
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'goes back to the buttons when Erase fails unexpectedly',
        setUp: () {
          recovery.shouldThrowOnActions = true;
          recovery.offersErase = true;
        },
        build: buildBloc,
        seed: () => const CheckGateBlocked(canErase: true),
        act: (bloc) => bloc.add(const CheckGateErasePressed()),
        expect: () => [
          const CheckGateBlocked(canErase: true, isWorking: true),
          const CheckGateBlocked(canErase: true),
        ],
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'keeps the Erase offer when the check blocks again for another user',
        setUp: () => recovery.offersErase = true,
        build: buildBloc,
        act: (bloc) async {
          bloc.add(const CheckGateStarted());
          await bloc.stream.firstWhere(
            (gate) => gate is CheckGateBlocked && gate.canErase,
          );
          checkState.emit(const Blocked('user-b'));
          checkState.emit(const RestartRequired());
        },
        expect: () => [
          const CheckGateBlocked(canErase: false),
          const CheckGateBlocked(canErase: true),
          const CheckGateRestartRequired(),
        ],
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'clears the sign-out error when the check follows a blocked state '
        'again',
        setUp: () => recovery.offersErase = true,
        build: buildBloc,
        seed: () =>
            const CheckGateBlocked(canErase: true, hasSignOutError: true),
        act: (bloc) => bloc.add(const CheckGateStarted()),
        expect: () => [const CheckGateBlocked(canErase: true)],
      );

      test('keeps the busy view when the check blocks again for another user '
          'while an action runs', () async {
        recovery.offersErase = true;
        recovery.retryGate = Completer<void>();
        final bloc = buildBloc();
        addTearDown(bloc.close);
        bloc.add(const CheckGateStarted());
        await bloc.stream.firstWhere(
          (gate) => gate is CheckGateBlocked && gate.canErase,
        );
        final working = bloc.stream.firstWhere(
          (gate) => gate is CheckGateBlocked && gate.isWorking,
        );
        bloc.add(const CheckGateRetryPressed());
        await working;
        final askedAbout = Completer<CheckGateState>();
        recovery.onShouldOfferErase = () {
          if (!askedAbout.isCompleted) askedAbout.complete(bloc.state);
        };

        checkState.emit(const Blocked('user-b'));
        final shownWhenAsked = await askedAbout.future;
        recovery.retryGate!.complete();

        expect(
          shownWhenAsked,
          const CheckGateBlocked(canErase: true, isWorking: true),
        );
      });

      blocTest<CheckGateBloc, CheckGateState>(
        'keeps the busy view when the Erase answer arrives while Retry runs',
        setUp: () {
          recovery.offersErase = true;
          recovery.offerEraseGate = Completer<void>();
          recovery.retryGate = Completer<void>();
        },
        build: buildBloc,
        seed: () => const CheckGateBlocked(canErase: false),
        act: (bloc) async {
          bloc.add(const CheckGateStarted());
          final working = bloc.stream.first;
          bloc.add(const CheckGateRetryPressed());
          await working;
          final answered = bloc.stream.first;
          recovery.offerEraseGate!.complete();
          await answered;
          final finished = bloc.stream.first;
          recovery.retryGate!.complete();
          await finished;
        },
        expect: () => [
          const CheckGateBlocked(canErase: false, isWorking: true),
          const CheckGateBlocked(canErase: true, isWorking: true),
          const CheckGateBlocked(canErase: true),
        ],
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'keeps the sign-out error when the Erase answer arrives after it',
        setUp: () {
          recovery.offersErase = true;
          recovery.offerEraseGate = Completer<void>();
          recovery.signOutSucceeds = false;
        },
        build: buildBloc,
        seed: () => const CheckGateBlocked(canErase: false),
        act: (bloc) async {
          bloc.add(const CheckGateStarted());
          final working = bloc.stream.first;
          bloc.add(const CheckGateSignOutPressed());
          await working;
          final failed = bloc.stream.first;
          await failed;
          final answered = bloc.stream.first;
          recovery.offerEraseGate!.complete();
          await answered;
        },
        expect: () => [
          const CheckGateBlocked(canErase: false, isWorking: true),
          const CheckGateBlocked(canErase: false, hasSignOutError: true),
          const CheckGateBlocked(canErase: true, hasSignOutError: true),
        ],
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'uses the newest Erase answer when Sign out fails after it arrived',
        setUp: () {
          recovery.offersErase = true;
          recovery.offerEraseGate = Completer<void>();
          recovery.signOutGate = Completer<void>();
          recovery.signOutSucceeds = false;
        },
        build: buildBloc,
        seed: () => const CheckGateBlocked(canErase: false),
        act: (bloc) async {
          bloc.add(const CheckGateStarted());
          final working = bloc.stream.first;
          bloc.add(const CheckGateSignOutPressed());
          await working;
          final answered = bloc.stream.first;
          recovery.offerEraseGate!.complete();
          await answered;
          final failed = bloc.stream.first;
          recovery.signOutGate!.complete();
          await failed;
        },
        expect: () => [
          const CheckGateBlocked(canErase: false, isWorking: true),
          const CheckGateBlocked(canErase: true, isWorking: true),
          const CheckGateBlocked(canErase: true, hasSignOutError: true),
        ],
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'drops an Erase answer for a user who is no longer the blocked one',
        setUp: () {
          recovery.offersErase = true;
          recovery.offerEraseGate = Completer<void>();
          checkState.emit(const Blocked('user-a'));
        },
        build: buildBloc,
        act: (bloc) async {
          bloc.add(const CheckGateStarted());
          final asked = Completer<void>();
          recovery.onShouldOfferErase = asked.complete;
          await asked.future;
          recovery.offersErase = false;
          final askedAgain = Completer<void>();
          recovery.onShouldOfferErase = askedAgain.complete;
          checkState.emit(const Blocked('user-b'));
          await askedAgain.future;
          recovery.offerEraseGate!.complete();
        },
        expect: () => [const CheckGateBlocked(canErase: false)],
      );

      blocTest<CheckGateBloc, CheckGateState>(
        'offers no Erase when recovery cannot say whether to offer it',
        setUp: () => recovery.shouldThrowOnOfferErase = true,
        build: buildBloc,
        seed: () => const CheckGateBlocked(canErase: true),
        act: (bloc) => bloc.add(const CheckGateStarted()),
        expect: () => [const CheckGateBlocked(canErase: false)],
      );
    });

    group('when the check is not blocked', () {
      setUp(() => checkState.emit(const FinishedFor('user-a')));

      blocTest<CheckGateBloc, CheckGateState>(
        'ignores Retry, Sign out and Erase',
        build: buildBloc,
        act: (bloc) {
          bloc.add(const CheckGateRetryPressed());
          bloc.add(const CheckGateSignOutPressed());
          bloc.add(const CheckGateErasePressed());
        },
        expect: () => <CheckGateState>[],
        verify: (_) {
          expect(recovery.retryCallCount, 0);
          expect(recovery.signOutCallCount, 0);
          expect(recovery.eraseCallCount, 0);
        },
      );
    });
  });
}
