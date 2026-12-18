import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/interfaces/blocked_recovery.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// An input to [CheckGateBloc].
sealed class CheckGateEvent {
  const CheckGateEvent();
}

/// The gate is on screen and should follow the check-finished state.
final class CheckGateStarted extends CheckGateEvent {
  /// Starts following the state.
  const CheckGateStarted();
}

/// Retry was pressed on the retry screen.
final class CheckGateRetryPressed extends CheckGateEvent {
  /// A press of Retry.
  const CheckGateRetryPressed();
}

/// Sign out was pressed on the retry screen.
final class CheckGateSignOutPressed extends CheckGateEvent {
  /// A press of Sign out.
  const CheckGateSignOutPressed();
}

/// The user confirmed "Erase all data on this phone".
final class CheckGateErasePressed extends CheckGateEvent {
  /// A confirmed erase.
  const CheckGateErasePressed();
}

final class _CheckGateEraseOfferRequested extends CheckGateEvent {
  const _CheckGateEraseOfferRequested(this.userId);

  final String? userId;
}

/// What the gate shows.
sealed class CheckGateState extends Equatable {
  const CheckGateState();

  @override
  List<Object?> get props => const [];
}

/// The check has not finished, so a loading screen covers every screen.
final class CheckGateHolding extends CheckGateState {
  /// A gate that covers the screens.
  const CheckGateHolding();
}

/// A delete or a check failed or timed out, so the retry screen covers every
/// screen.
final class CheckGateBlocked extends CheckGateState {
  /// Whether the screen offers "Erase all data on this phone".
  final bool canErase;

  /// Whether Retry, Sign out or Erase is running.
  final bool isWorking;

  /// Whether the last Sign out failed and the user is still signed in.
  final bool hasSignOutError;

  /// A blocked gate.
  const CheckGateBlocked({
    required this.canErase,
    this.isWorking = false,
    this.hasSignOutError = false,
  });

  @override
  List<Object?> get props => [canErase, isWorking, hasSignOutError];
}

/// The app must restart before anything reads data, so a restart screen
/// covers every screen.
final class CheckGateRestartRequired extends CheckGateState {
  /// A gate that asks for a restart.
  const CheckGateRestartRequired();
}

/// The check finished, so the screens show.
final class CheckGateReleased extends CheckGateState {
  /// A gate that lets the screens show.
  const CheckGateReleased();
}

/// Tells the app shell whether the sign-in check has finished, and runs what
/// the retry screen offers while the check is blocked.
///
/// A blocked gate is shown at once and the Erase offer is refined afterwards,
/// so a slow answer never holds back the gate.
class CheckGateBloc extends Bloc<CheckGateEvent, CheckGateState> {
  final CheckFinishedState _checkFinishedState;
  final BlockedRecovery _blockedRecovery;
  final _logger = AppLogger().tag('CheckGateBloc');
  int _eraseOfferRequest = 0;

  /// A gate that follows [checkFinishedState], starting from its value, and
  /// acts on a blocked check through [blockedRecovery].
  CheckGateBloc({
    required CheckFinishedState checkFinishedState,
    required this._blockedRecovery,
  }) : _checkFinishedState = checkFinishedState,
       super(_gateFor(checkFinishedState.value, canErase: false)) {
    on<CheckGateStarted>(
      (event, emit) => emit.forEach<CheckState>(
        _checkFinishedState.changes,
        onData: _gateFollowing,
      ),
    );
    on<_CheckGateEraseOfferRequested>(_onEraseOfferRequested);
    on<CheckGateRetryPressed>(_onRetryPressed);
    on<CheckGateSignOutPressed>(_onSignOutPressed);
    on<CheckGateErasePressed>(_onErasePressed);
  }

  CheckGateState _gateFollowing(CheckState checkState) {
    final current = state;
    if (checkState is Blocked) {
      add(_CheckGateEraseOfferRequested(checkState.userId));
    }
    final gate = _gateFor(
      checkState,
      canErase: current is CheckGateBlocked && current.canErase,
    );
    final isBusy = current is CheckGateBlocked && current.isWorking;
    return gate is CheckGateBlocked && isBusy ? current : gate;
  }

  Future<void> _onEraseOfferRequested(
    _CheckGateEraseOfferRequested event,
    Emitter<CheckGateState> emit,
  ) async {
    final request = ++_eraseOfferRequest;
    final canErase = await _attempt(
      'Could not tell whether to offer Erase',
      false,
      _blockedRecovery.shouldOfferErase,
    );
    if (request != _eraseOfferRequest) return;
    final current = state;
    final latest = _checkFinishedState.value;
    if (current is! CheckGateBlocked ||
        latest is! Blocked ||
        latest.userId != event.userId) {
      return;
    }
    emit(
      CheckGateBlocked(
        canErase: canErase,
        isWorking: current.isWorking,
        hasSignOutError: current.hasSignOutError,
      ),
    );
  }

  Future<T> _attempt<T>(
    String failure,
    T fallback,
    Future<T> Function() action,
  ) async {
    try {
      return await action();
    } on Object catch (error, stackTrace) {
      _logger.warning(failure, error.runtimeType, stackTrace);
      return fallback;
    }
  }

  Future<void> _onErasePressed(
    CheckGateErasePressed event,
    Emitter<CheckGateState> emit,
  ) async {
    final current = state;
    if (current is! CheckGateBlocked ||
        current.isWorking ||
        !current.canErase) {
      return;
    }
    emit(CheckGateBlocked(canErase: current.canErase, isWorking: true));
    await _attempt('Erase failed', null, _blockedRecovery.erase);
    _showButtonsAgain(emit, hasSignOutError: false);
  }

  Future<void> _onRetryPressed(
    CheckGateRetryPressed event,
    Emitter<CheckGateState> emit,
  ) async {
    final current = state;
    if (current is! CheckGateBlocked || current.isWorking) return;
    emit(CheckGateBlocked(canErase: current.canErase, isWorking: true));
    await _attempt('Retry failed', null, _blockedRecovery.retry);
    _showButtonsAgain(emit, hasSignOutError: false);
  }

  Future<void> _onSignOutPressed(
    CheckGateSignOutPressed event,
    Emitter<CheckGateState> emit,
  ) async {
    final current = state;
    if (current is! CheckGateBlocked || current.isWorking) return;
    emit(CheckGateBlocked(canErase: current.canErase, isWorking: true));
    final signedOut = await _attempt(
      'Sign out failed',
      false,
      _blockedRecovery.signOut,
    );
    _showButtonsAgain(emit, hasSignOutError: !signedOut);
  }

  void _showButtonsAgain(
    Emitter<CheckGateState> emit, {
    required bool hasSignOutError,
  }) {
    final latest = _checkFinishedState.value;
    final shown = state;
    if (latest is! Blocked || shown is! CheckGateBlocked) return;
    emit(
      CheckGateBlocked(
        canErase: shown.canErase,
        hasSignOutError: hasSignOutError,
      ),
    );
    add(_CheckGateEraseOfferRequested(latest.userId));
  }

  static CheckGateState _gateFor(
    CheckState checkState, {
    required bool canErase,
  }) => switch (checkState) {
    RestartRequired() => const CheckGateRestartRequired(),
    Blocked() => CheckGateBlocked(canErase: canErase),
    _ when checkState.isFinished => const CheckGateReleased(),
    _ => const CheckGateHolding(),
  };
}
