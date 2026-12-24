import 'dart:async';

import 'package:construculator/libraries/calculation/data/data_source/interfaces/local_calculation_session_data_source.dart';
import 'package:construculator/libraries/calculation/data/models/calculation_session_dto.dart';
import 'package:construculator/libraries/calculation/data/models/calculation_tape_dto.dart';
import 'package:construculator/libraries/calculation/data/models/tape_chip_codec.dart';
import 'package:construculator/libraries/calculation/domain/entities/calculation_session.dart';
import 'package:construculator/libraries/calculation/domain/repositories/calculation_session_repository.dart';
import 'package:construculator/libraries/calculator_engine/models/calculator_preferences.dart';
import 'package:construculator/libraries/calculator_engine/models/chip.dart';
import 'package:construculator/libraries/calculator_engine/quantity_formatter.dart';
import 'package:construculator/libraries/calculator_engine/tape.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:powersync/powersync.dart';
import 'package:rxdart/rxdart.dart';

/// [CalculationSessionRepository] over the local store: names the
/// signed-in user from [SupabaseWrapper], stamps writes in UTC from
/// [Clock], writes the tape through `TapeChipCodec`, and turns what the
/// data source throws into a [CalculatorFailure].
///
/// A banked session keeps what its history card shows: the last chip's
/// value and text when the tape ends on a result, nothing when it does not
/// ("Not finished", term 2.19), and beside every chip in the tape JSON its
/// text under the settings the tape was banked with; every session handed
/// out carries its tape as typed, read back from those texts with one tape
/// query per list. A read, a rename, a restore or a delete by id is the
/// signed-in user's: nobody signed in is
/// `notSignedIn`, and a session another user banked is `notFound`, as one
/// that is gone. A tape whose JSON this build cannot read — one written by
/// a later build, or a damaged row — is a `notFound` failure, logged as a
/// warning and never half-read.
///
/// A watch follows [SupabaseWrapper.onAuthStateChange]: on each event it
/// reads the signed-in user again and switches to that user's sessions,
/// or to an empty list while nobody is signed in; an error on the auth
/// stream is logged as a warning and the watch keeps its user. An error
/// the store raises reaches the caller as a [CalculatorFailure] of type
/// `storageError`. [dispose] ends every watch handed out and disposes the
/// data source, as the recents repository does.
class CalculationSessionRepositoryImpl implements CalculationSessionRepository {
  static final _logger = AppLogger().tag('CalculationSessionRepositoryImpl');

  final LocalCalculationSessionDataSource _dataSource;
  final SupabaseWrapper _supabaseWrapper;
  final Clock _clock;
  final _disposed = Completer<void>();

  /// Creates a repository over a local data source, naming the user from
  /// [SupabaseWrapper] and stamping writes from [Clock].
  CalculationSessionRepositoryImpl({
    required this._dataSource,
    required this._supabaseWrapper,
    required this._clock,
  });

  @override
  Stream<List<CalculationSession>> watchSessions() => Rx.defer(
    () => _supabaseWrapper.onAuthStateChange
        .handleError(_keepTheUserThroughAnAuthError)
        .map((_) => _supabaseWrapper.getInternalUserId())
        .startWith(_supabaseWrapper.getInternalUserId())
        .distinct()
        .switchMap(_sessionsOf)
        .transform(
          StreamTransformer<
            List<CalculationSession>,
            List<CalculationSession>
          >.fromHandlers(
            handleError: (error, stackTrace, sink) {
              _logger.error('Error watching the sessions', error, stackTrace);
              sink.addError(
                const CalculatorFailure(
                  errorType: CalculatorErrorType.storageError,
                ),
                stackTrace,
              );
            },
          ),
        )
        .takeUntil(_disposed.future.asStream()),
    reusable: true,
  );

  @override
  Future<Either<Failure, CalculationSession>> bankSession(
    Tape tape, {
    String? title,
  }) => _guard(() async {
    final userId = _signedInUserId();
    final now = _clock.now().toUtc();
    final formatter = tape.formatter;
    final answer = switch (tape.chips.lastOrNull) {
      final ResultChip answer => answer,
      _ => null,
    };
    final session = CalculationSessionDto(
      id: uuid.v4(),
      creatorUserId: userId,
      title: title,
      resultText: answer == null
          ? null
          : formatter.format(answer.value, typed: answer.typed),
      result: answer?.value,
      createdAt: now,
      updatedAt: now,
      lastCalculationAt: now,
    );
    final computation = TapeChipCodec.encode(
      tape.chips,
      text: (chip) => _textOf(chip, formatter),
    );
    await _dataSource.insertSession(
      session,
      CalculationTapeDto(
        id: uuid.v4(),
        sessionId: session.id,
        computation: computation,
        schemaVersion: TapeChipCodec.schemaVersion,
        createdAt: now,
      ),
    );
    return session.toEntity(typedTape: TapeChipCodec.typedText(computation));
  }, 'banking a session');

  @override
  Future<Either<Failure, CalculationSession>> getSession(String id) => _guard(
    () async => (await _withTypedTapes([await _ownedSession(id)])).single,
    'reading a session',
  );

  @override
  Future<Either<Failure, Tape>> restoreTape(
    String id, {
    required CalculatorPreferences preferences,
  }) => _guard(() async {
    await _ownedSession(id);
    final tape = await _dataSource.fetchTapeBySessionId(id);
    if (tape == null) throw const _NotFound();
    try {
      return Tape(
        chips: TapeChipCodec.decode(tape.computation),
        preferences: preferences,
      ).withTooLargeResultsMarked;
    } on FormatException catch (error) {
      _logger.warning(
        'The tape of session $id cannot be read by this build '
        '(schema_version ${tape.schemaVersion}): ${error.message}',
      );
      throw const _NotFound();
    }
  }, 'restoring a tape');

  @override
  Future<Either<Failure, void>> renameSession(String id, String title) =>
      _guard(() async {
        final renamed = await _dataSource.renameSession(
          _signedInUserId(),
          id,
          title,
          _clock.now().toUtc(),
        );
        if (!renamed) throw const _NotFound();
      }, 'renaming a session');

  @override
  Future<Either<Failure, void>> deleteSession(String id) => _guard(() async {
    if (!await _dataSource.deleteSession(_signedInUserId(), id)) {
      throw const _NotFound();
    }
  }, 'deleting a session');

  @override
  Future<Either<Failure, List<CalculationSession>>> search(String query) =>
      _guard(() async {
        final rows = await _dataSource.searchSessions(_signedInUserId(), query);
        return _withTypedTapes(rows);
      }, 'searching the sessions');

  @override
  void dispose() {
    unawaited(
      _dataSource.dispose().catchError((Object error, StackTrace stackTrace) {
        _logger.warning(
          'Failed to dispose the session data source',
          error,
          stackTrace,
        );
      }),
    );
    if (!_disposed.isCompleted) _disposed.complete();
  }

  Stream<List<CalculationSession>> _sessionsOf(String? userId) => userId == null
      ? Stream.value(const [])
      : _dataSource.watchSessions(userId).asyncMap(_withTypedTapes);

  Future<List<CalculationSession>> _withTypedTapes(
    List<CalculationSessionDto> rows,
  ) async {
    final tapes = await _dataSource.fetchTapesBySessionIds([
      for (final row in rows) row.id,
    ]);
    final typed = {
      for (final tape in tapes)
        tape.sessionId: TapeChipCodec.typedText(tape.computation),
    };
    return [
      for (final row in rows) row.toEntity(typedTape: typed[row.id] ?? ''),
    ];
  }

  void _keepTheUserThroughAnAuthError(Object error, StackTrace stackTrace) =>
      _logger.warning(
        'The auth state stream errored; the sessions watch keeps its user',
        error,
        stackTrace,
      );

  Future<CalculationSessionDto> _ownedSession(String id) async =>
      await _dataSource.fetchSessionById(_signedInUserId(), id) ??
      (throw const _NotFound());

  static String _textOf(TapeChip chip, QuantityFormatter formatter) =>
      switch (chip) {
        ValueChip(:final operator, :final entry) =>
          '${operator?.symbol ?? ''}${entry.text}',
        ResultChip(:final operator, :final value, :final typed) =>
          '${operator?.symbol ?? ''}${formatter.format(value, typed: typed)}',
        BracketChip() => chip.expression,
        ErrorChip(:final error) => error.name,
      };

  String _signedInUserId() =>
      _supabaseWrapper.getInternalUserId() ?? (throw const _NotSignedIn());

  Future<Either<Failure, T>> _guard<T>(
    Future<T> Function() operation,
    String what,
  ) async {
    try {
      return Right(await operation());
    } on _NotSignedIn {
      _logger.warning('Refused $what: nobody is signed in');
      return const Left(
        CalculatorFailure(errorType: CalculatorErrorType.notSignedIn),
      );
    } on _NotFound {
      return const Left(
        CalculatorFailure(errorType: CalculatorErrorType.notFound),
      );
    } catch (error, stackTrace) {
      _logger.error('Error $what', error, stackTrace);
      return const Left(
        CalculatorFailure(errorType: CalculatorErrorType.storageError),
      );
    }
  }
}

class _NotFound implements Exception {
  const _NotFound();
}

class _NotSignedIn implements Exception {
  const _NotSignedIn();
}
