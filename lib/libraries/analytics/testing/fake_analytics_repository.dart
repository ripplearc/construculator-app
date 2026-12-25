import 'dart:async';

import 'package:construculator/libraries/analytics/domain/entities/analytics_event.dart';
import 'package:construculator/libraries/analytics/domain/entities/analytics_group.dart';
import 'package:construculator/libraries/analytics/domain/entities/analytics_user_properties.dart';
import 'package:construculator/libraries/analytics/domain/repositories/analytics_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:equatable/equatable.dart';

/// Fake implementation of [AnalyticsRepository] for testing purposes.
///
/// Tracks all method calls and their parameters so tests can verify
/// that the correct methods are called with the expected arguments,
/// without going through the PostHog SDK boundary.
class FakeAnalyticsRepository implements AnalyticsRepository {
  /// Recorded calls to [track].
  final List<AnalyticsEvent> trackedEvents = [];

  /// Recorded calls to [identify].
  final List<IdentifyCall> identifyCalls = [];

  /// Number of times [reset] was called.
  int resetCallCount = 0;

  /// Recorded calls to [setUserProperties].
  final List<AnalyticsUserProperties> setUserPropertiesCalls = [];

  /// Recorded calls to [group].
  final List<GroupCall> groupCalls = [];

  /// Recorded calls to [setGroups].
  final List<List<AnalyticsGroup>> setGroupsCalls = [];

  /// Method names in call order, e.g. `['track', 'reset']` — lets tests
  /// assert ordering between methods, not just that each was called.
  final List<String> callSequence = [];

  /// When set, [track] stays pending until this completes, so a test can
  /// check what the caller does while the event is still being tracked.
  Completer<void>? trackGate;

  /// When set, completed the first time [track] is called, so a test can wait
  /// for the call without a timer.
  Completer<void>? trackStarted;

  @override
  Future<Either<Failure, void>> track(AnalyticsEvent event) async {
    callSequence.add('track');
    trackedEvents.add(event);
    final started = trackStarted;
    if (started != null && !started.isCompleted) started.complete();
    await trackGate?.future;
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> identify({
    required String userId,
    required AnalyticsUserProperties properties,
  }) async {
    callSequence.add('identify');
    identifyCalls.add(IdentifyCall(userId: userId, properties: properties));
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> reset() async {
    callSequence.add('reset');
    resetCallCount++;
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> setUserProperties(
    AnalyticsUserProperties properties,
  ) async {
    setUserPropertiesCalls.add(properties);
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> group({
    required String groupType,
    required String groupKey,
    Map<String, dynamic>? properties,
  }) async {
    groupCalls.add(
      GroupCall(
        groupType: groupType,
        groupKey: groupKey,
        properties: properties,
      ),
    );
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> setGroups(List<AnalyticsGroup> groups) async {
    callSequence.add('setGroups');
    setGroupsCalls.add(List.unmodifiable(groups));
    return const Right(null);
  }

  /// Clears all recorded calls.
  ///
  /// Named to avoid colliding with [reset], the interface method under test.
  void resetFake() {
    trackedEvents.clear();
    identifyCalls.clear();
    resetCallCount = 0;
    setUserPropertiesCalls.clear();
    groupCalls.clear();
    setGroupsCalls.clear();
    callSequence.clear();
    trackGate = null;
    trackStarted = null;
  }
}

/// Represents a call to [FakeAnalyticsRepository.identify].
class IdentifyCall extends Equatable {
  /// Creates a recorded identify call.
  const IdentifyCall({required this.userId, required this.properties});

  /// Identified user id.
  final String userId;

  /// User properties passed alongside identification.
  final AnalyticsUserProperties properties;

  @override
  List<Object?> get props => [userId, properties];
}

/// Represents a call to [FakeAnalyticsRepository.group].
class GroupCall extends Equatable {
  /// Creates a recorded group call.
  const GroupCall({
    required this.groupType,
    required this.groupKey,
    this.properties,
  });

  /// Group type, e.g. `project`.
  final String groupType;

  /// Group key.
  final String groupKey;

  /// Optional group properties.
  final Map<String, dynamic>? properties;

  @override
  List<Object?> get props => [groupType, groupKey, properties];
}
