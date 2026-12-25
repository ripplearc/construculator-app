// coverage:ignore-file
import 'package:construculator/libraries/analytics/domain/entities/analytics_event.dart';
import 'package:construculator/libraries/analytics/domain/entities/analytics_group.dart';
import 'package:construculator/libraries/analytics/domain/entities/analytics_user_properties.dart';
import 'package:construculator/libraries/either/interfaces/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// Abstract contract for product analytics.
///
/// SDK lifecycle methods (initialize, flush) are infrastructure concerns
/// handled by the implementation and app bootstrap, not part of this
/// domain-only contract.
///
/// Details can be found in the design doc: docs/Logging/Posthog-Integration.md
abstract class AnalyticsRepository {
  /// Tracks [event].
  Future<Either<Failure, void>> track(AnalyticsEvent event);

  /// Associates subsequent events with [userId] and sets [properties] on
  /// their person profile.
  Future<Either<Failure, void>> identify({
    required String userId,
    required AnalyticsUserProperties properties,
  });

  /// Clears the current user's identity, reverting to an anonymous session.
  ///
  /// Call on every sign-out and when the signed-in user changes. Events
  /// already tracked are handed to the SDK to send first, and each keeps the
  /// user id it was tracked with, so none attach to the next user. If that
  /// hand-over fails, the identity is still cleared and the events stay
  /// queued.
  Future<Either<Failure, void>> reset();

  /// Updates the current user's person properties without changing identity.
  Future<Either<Failure, void>> setUserProperties(
    AnalyticsUserProperties properties,
  );

  /// Associates the current user with a group of type [groupType] identified
  /// by [groupKey], optionally setting group [properties].
  ///
  /// Call once per group type — a user may belong to several group types
  /// simultaneously (e.g. both `project` and `company`).
  Future<Either<Failure, void>> group({
    required String groupType,
    required String groupKey,
    Map<String, dynamic>? properties,
  });

  /// Associates the current user with every group in [groups], in list order.
  ///
  /// Not a transaction: the analytics provider takes one group per call. The
  /// first group that fails ends the call with its [Failure]; the groups
  /// before it stay set and the ones after it are not sent. An error the
  /// provider SDK handles itself is not reported here. Sending the same list
  /// again is safe. An empty list does nothing.
  ///
  /// A [reset] that starts while this call is running ends it with success,
  /// so the remaining groups are not set on the next identity.
  ///
  /// [groups] is copied when the call starts. Do not change a group's
  /// properties map until the call completes.
  Future<Either<Failure, void>> setGroups(List<AnalyticsGroup> groups);
}
