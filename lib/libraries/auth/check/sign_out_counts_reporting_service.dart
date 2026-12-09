import 'dart:async';

import 'package:construculator/libraries/analytics/domain/entities/analytics_event.dart';
import 'package:construculator/libraries/analytics/domain/repositories/analytics_repository.dart';
import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/consent/domain/entities/consent_status_entity.dart';
import 'package:construculator/libraries/consent/domain/types/consent_types.dart';
import 'package:construculator/libraries/consent/domain/usecases/params/consent_usecase_params.dart';
import 'package:construculator/libraries/consent/domain/usecases/watch_consent_status_usecase.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/storage/models/count_range.dart';
import 'package:construculator/libraries/storage/models/sign_out_counts.dart';
import 'package:construculator/libraries/storage/sign_out_counts_service.dart';

/// Reports the three sign-out counts to analytics, in ranges, once the
/// signed-in user's terms and privacy acceptance is on file.
///
/// That acceptance is what covers product analytics: there is no separate
/// analytics opt-in (see `docs/Logging/Posthog-Integration.md`).
///
/// The event carries no user id in its properties. Analytics still attaches
/// the user it has identified, as it does to every event.
///
/// It starts watching at once. Each time a check finishes for a user it waits
/// for that user's acceptance to be satisfied, then sends one
/// [eventName] event. It sends at most once per app start, and nothing at all
/// for a user whose acceptance is missing, outdated or not yet known.
/// The counts are totals since install, so every app start reports the current
/// ranges. A send that fails is not retried until a check finishes for a user
/// again. Call [dispose] to stop watching; a send already under way still
/// finishes.
class SignOutCountsReportingService {
  /// The name of the analytics event this service sends.
  static const eventName = 'sign_out_counts_reported';

  static final _logger = AppLogger().tag('SignOutCountsReportingService');

  final SignOutCountsService _counts;
  final WatchConsentStatusUseCase _watchConsentStatus;
  final AnalyticsRepository _analytics;

  StreamSubscription<String?>? _checkSubscription;
  StreamSubscription<void>? _consentSubscription;
  bool _isReportingOrReported = false;

  /// Watches [state] and reports through [analytics] when [watchConsentStatus]
  /// says the terms and privacy acceptance is satisfied.
  SignOutCountsReportingService({
    required this._counts,
    required this._watchConsentStatus,
    required this._analytics,
    required CheckFinishedState state,
  }) {
    _checkSubscription = state.changes
        .map((value) => value is FinishedFor ? value.userId : null)
        .listen(_watchConsentOf);
  }

  /// Stops watching. A send already under way still finishes.
  Future<void> dispose() async {
    final checkSubscription = _checkSubscription;
    _checkSubscription = null;
    await Future.wait([
      if (checkSubscription != null) checkSubscription.cancel(),
      _stopWatchingConsent(),
    ]);
  }

  Future<void> _stopWatchingConsent() async {
    final subscription = _consentSubscription;
    _consentSubscription = null;
    await subscription?.cancel();
  }

  void _watchConsentOf(String? userId) {
    unawaited(_stopWatchingConsent());
    if (userId == null || _isReportingOrReported) return;
    _consentSubscription =
        _watchConsentStatus(
              const ConsentStatusParams(consentType: ConsentType.termsAndPrivacy),
            )
            .where((status) => status is ConsentSatisfied)
            .take(1)
            .listen(
              (_) => unawaited(_report()),
              onError: (Object error) => _logger.warning(
                'Could not watch the terms and privacy acceptance',
                error.runtimeType.toString(),
              ),
            );
  }

  Future<void> _report() async {
    _isReportingOrReported = true;
    try {
      final result = await _analytics.track(_eventFor(await _counts.read()));
      final failure = result.getLeftOrNull();
      if (failure != null) {
        _isReportingOrReported = false;
        _logger.warning(
          'Could not send the sign-out counts',
          failure.runtimeType.toString(),
        );
      }
    } catch (error) {
      _isReportingOrReported = false;
      _logger.warning(
        'Could not send the sign-out counts',
        error.runtimeType.toString(),
      );
    }
  }

  AnalyticsEvent _eventFor(SignOutCounts counts) => AnalyticsEvent(
    name: eventName,
    properties: {
      'owner_changes': CountRange.of(counts.ownerChanges).label,
      'no_owner_record_sign_outs': CountRange.of(
        counts.noOwnerRecordSignOuts,
      ).label,
      'unsent_edits_deleted': CountRange.of(counts.unsentEditsDeleted).label,
    },
  );
}
