# Sentry Integration Guide

This document covers Sentry integration for error tracking and crash reporting in the Construculator Flutter application, integrated with our existing `AppLogger`.

---

## 1. Overview

Sentry provides real-time error tracking and crash reporting for our Flutter application. It automatically captures unhandled exceptions and allows us to manually report errors through our existing `AppLogger` infrastructure.

**What Sentry gives us:**
- Automatic crash reports for unhandled exceptions
- Error tracking integrated with `AppLogger.error()` and `AppLogger.omg()`
- Breadcrumb trails via `AppLogger.info()` and `AppLogger.warning()`
- Stack traces with source maps
- Release tracking to know which version has issues
- User context (who experienced the error)

---

## 2. Installation

Add Sentry to `pubspec.yaml`:

```yaml
dependencies:
  sentry_flutter: ^9.14.0
```

---

## 3. Configuration

### 3.1 Environment Variables

Add `SENTRY_DSN` to environment files.

`SENTRY_DSN` is the Sentry project connection string (Data Source Name) that tells the SDK where to send events. When it is empty, the SDK is disabled.

## Finding SENTRY_DSN in the Dashboard

1. Log in to your Sentry account at https://sentry.io
2. Navigate to **Settings** → **Projects**
3. Select your project
4. Go to **Client Keys (DSN)** in the left sidebar
5. Copy the DSN value displayed under "Your DSN"

The DSN configures the protocol, public key, server address, and project identifier. It is composed of the following parts:

{PROTOCOL}://{PUBLIC_KEY}:{SECRET_KEY}@{HOST}{PATH}/{PROJECT_ID}

```dotenv
# .env.dev - Empty DSN disables Sentry
SENTRY_DSN=

# .env.qa
SENTRY_DSN=https://your-qa-dsn@sentry.io/project

# .env.prod
SENTRY_DSN=https://your-prod-dsn@sentry.io/project
```

> ⚠️ **Never commit `.env.qa` or `.env.prod` files to source control.**

### 3.1.1 CI/CD (Codemagic) Setup

Use **Environment Groups** in Codemagic to organize secure variables per environment, then generate the complete env file during the build.

**Setup:**
1. Create environment groups in Codemagic (e.g., `construculator_dev`, `construculator_qa`, `construculator_prod`)
2. Add variables to each group: `SENTRY_DSN`, `ENVIRONMENT`, and any other sensitive values
3. Reference the appropriate group in each workflow

**Pre-build Script:**
```sh
# Generate the complete env file from environment group variables
cat > assets/env/.env.$ENVIRONMENT <<EOF
SENTRY_DSN=$SENTRY_DSN
# Add all other environment variables your app requires
# API_BASE_URL=$API_BASE_URL
# API_KEY=$API_KEY
EOF
```

**Build Command:**
```sh
# Use $ENVIRONMENT from the environment group
fvm flutter build apk --flavor fishfood --dart-define=ENVIRONMENT=$ENVIRONMENT
```

This approach keeps sensitive variables organized by environment and generates env files at build time without committing them to source control.

### 3.2 Initialize Sentry in main.dart

Start Sentry first and run the rest of app initialization inside `appRunner`, so a failure while Supabase or another service starts reaches Sentry through the SDK's global error handlers. The snippet below is trimmed from `lib/main.dart`; the Sentry options live in `SentryWrapperImpl.initialize`.

```dart
Future<void> main() async {
  SentryWidgetsFlutterBinding.ensureInitialized();

  const envName = String.fromEnvironment('ENVIRONMENT', defaultValue: devEnv);
  final envLoader = EnvLoaderImpl();
  final config = AppConfigImpl(envLoader: envLoader);
  await config.initialize(_getEnvironmentFromString(envName));
  final sentryWrapper = SentryWrapperImpl(
    envLoader: envLoader,
    config: config,
    sentrySdk: SentrySdkImpl(),
  );

  AppLogger.setSentryWrapper(sentryWrapper);
  AppLogger.setConfig(config);

  await sentryWrapper.initialize(() async {
    final appBootstrap = await _initializeApp(
      envLoader: envLoader,
      config: config,
      sentryWrapper: sentryWrapper,
    );
    runApp(
      ModularApp(module: AppModule(appBootstrap), child: const AppWidget()),
    );
  });
}
```

Limits of this order:
- `config.initialize` runs before Sentry, because the DSN comes from the config. A failure there is not reported.
- Sentry only starts when `SENTRY_DSN` is set. With an empty DSN, `SentryWrapperImpl.initialize` just runs the app runner and nothing is reported.

---

## 4. AppLogger Integration

### 4.1 Update AppLogger

Add Sentry calls to `lib/libraries/logging/app_logger.dart`. Sentry gets the type of an error, never its text (see 4.2): the listing below uses `LoggedErrorType.of(error)`, defined in that file, for that.

```dart
import 'package:sentry_flutter/sentry_flutter.dart';

class AppLogger {
  // ... existing code ...

  void info(String message, [dynamic error, StackTrace? stackTrace]) {
    _internalLogger.i(_formatMessage(message), error: error, stackTrace: stackTrace);

    // Add breadcrumb to Sentry
    Sentry.addBreadcrumb(Breadcrumb(
      message: _formatMessage(message),
      level: SentryLevel.info,
      category: _tag,
    ));
  }

  void warning(String message, [dynamic error, StackTrace? stackTrace]) {
    _internalLogger.w(_formatMessage(message), error: error, stackTrace: stackTrace);

    Sentry.addBreadcrumb(Breadcrumb(
      message: _formatMessage(message),
      level: SentryLevel.warning,
      category: _tag,
      data: error != null ? {'error': LoggedErrorType.of(error).type} : null,
    ));
  }

  void error(String message, [dynamic error, StackTrace? stackTrace]) {
    _internalLogger.e(_formatMessage(message), error: error, stackTrace: stackTrace);

    // Send error event to Sentry
    if (error != null) {
      Sentry.captureException(
        LoggedErrorType.of(error),
        stackTrace: stackTrace ?? _stackTraceOf(error),
        withScope: (scope) {
          scope.setTag('logger_tag', _tag);
          scope.setContexts('log', {'message': _formatMessage(message)});
        },
      );
    } else {
      Sentry.captureMessage(
        _formatMessage(message),
        level: SentryLevel.error,
        withScope: (scope) => scope.setTag('logger_tag', _tag),
      );
    }
  }

  void debug(String message, [dynamic error, StackTrace? stackTrace]) {
    _internalLogger.d(_formatMessage(message), error: error, stackTrace: stackTrace);
    // Debug logs NOT sent to Sentry
  }

  void omg(String message, [dynamic error, StackTrace? stackTrace]) {
    _internalLogger.f(_formatMessage(message), error: error, stackTrace: stackTrace);

    // Send fatal error to Sentry
    Sentry.captureException(
      error == null ? Exception(message) : LoggedErrorType.of(error),
      stackTrace: stackTrace ?? _stackTraceOf(error),
      withScope: (scope) {
        scope.setTag('logger_tag', _tag);
        scope.setTag('severity', 'fatal');
        scope.setContexts('log', {'message': _formatMessage(message)});
      },
    );
  }
}
```

### 4.2 What Gets Sent to Sentry

| Method | Console | Sentry Event | Breadcrumb | Use Case |
|--------|---------|--------------|------------|----------|
| `debug()` | ✅ | ❌ | ❌ | Internal state, dev details |
| `info()` | ✅ | ❌ | ✅ | Operations, context |
| `warning()` | ✅ | ❌ | ✅ | Recoverable issues |
| `error()` | ✅ | ✅ | ❌ | Unexpected failures in the data layer |
| `omg()` | ✅ | ✅ (fatal) | ❌ | Invariant violations |

**Key points:**
- `info()` and `warning()` create breadcrumbs (appear in error reports, don't consume quota)
- `error()` and `omg()` create actual Sentry events (consume quota)
- `debug()` stays local only
- Sentry receives the type of the error passed to `warning()`, `error()` and `omg()`, never its text; the console keeps the full error. Events are typed `LoggedErrorType`, with the error's type name as the value; grouping should follow the stack trace (not yet seen in Sentry).
- A `String` or a `Type` passed in place of the error is sent as it is, so pass only a name, such as `error.runtimeType` or `failure.errorType.name`. Never pass `e.toString()`, and pass the real `StackTrace` as the third argument, not `stackTrace.toString()` as the error.
- `SentryWrapperImpl` sets `enablePrintBreadcrumbs = false`. The SDK's default copies every printed line into a breadcrumb, and the console output of `AppLogger` holds the full error.
- Uncaught exceptions caught by the SDK's own handlers, and failed HTTP request events, are not sent through `AppLogger` and are not changed by this.
- All Sentry calls are no-ops if DSN is empty

---

## 5. User Context

Set user context after authentication:

```dart
// After login
await Sentry.configureScope((scope) {
  scope.setUser(SentryUser(id: userId));
});

// On logout
await Sentry.configureScope((scope) {
  scope.setUser(null);
});
```

Add this to your authentication flow (Inside a repository during signin, login and logout).

---

## 6. Additional Sentry Features

### 6.1 Navigation Tracking

Track screen navigation automatically using `SentryNavigatorObserver` with `flutter_modular`.

Add the observer in your `AppWidget` where you use `MaterialApp.router`:

```dart
import 'package:sentry_flutter/sentry_flutter.dart';

class AppWidget extends StatelessWidget {
  const AppWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final routerDelegate = Modular.routerDelegate;
    routerDelegate.setObservers(  
      [
        SentryNavigatorObserver(),
      ]
    );
    routerDeligate.setNavipapp
    return MaterialApp.router(
      title: 'Construculator',
      routerConfig: Modular.routerConfig
      routerDeligate: routerDeligate,
      // ... rest of your config
    );
  }
}
```

**What this gives you:**
- Breadcrumbs for every screen navigation
- Performance tracking for route transitions
- See which screen a user was on when an error occurred

**Example breadcrumb:**
```
navigation: /home → /estimation/create
navigation: /estimation/create → /estimation/123
ERROR: Failed to save estimation
```

### 6.2 Performance Monitoring

Sentry provides performance monitoring capabilities to track app performance metrics.

**Automatic Metrics:**
Enable in `SentryWrapperImpl.initialize`:
```dart
options.tracesSampleRate = _config.isProd
    ? _prodTracesSampleRate
    : _nonProdTracesSampleRate;
options.enableAutoPerformanceTracing = true;
```

This tracks:
- App start time (cold/warm starts)
- Screen load time (TTID/TTFD)
- Route transition duration

**Custom Tracking:**
For critical operations:
```dart
final transaction = Sentry.startTransaction('load_estimations', 'task');
try {
  final span = transaction.startChild('database_fetch');
  final result = await repository.fetchEstimations();
  span.finish(status: SpanStatus.ok());
  transaction.finish(status: SpanStatus.ok());
} catch (e) {
  transaction.finish(status: SpanStatus.internalError());
  rethrow;
}
```

### 6.3 HTTP Request Tracking

Enable automatic tracking of failed HTTP requests:

```dart
options.captureFailedRequests = true;
```

This captures:
- Failed HTTP requests (4xx, 5xx)
- Request URL, method, status code
- Request/response headers (sanitized)

The option applies to HTTP clients wrapped by Sentry. The app does not wrap
one today. If one is added, the URL scrubbing in section 9.2.1 removes query
strings from the captured request.

### 6.4 User Feedback

Collect user feedback when errors occur:

```dart
final eventId = await Sentry.captureException(exception);

if (eventId != null) {
  final userFeedback = await showDialog<String?>(
    context: context,
    builder: (_) => UserFeedbackDialog(),
  );

  if (userFeedback != null) {
    await Sentry.captureUserFeedback(SentryFeedback(
      associatedEventId: eventId,
      message: userFeedback,
    ));
  }
}
```

**Use case:** Let users describe what they were doing when an error occurred.

### 6.5 Session Replay

> ⚠️ **Not recommended** - Privacy concerns and quota cost

Sentry can record user sessions (screenshots + interactions):

```dart
options.experimental.replay.sessionSampleRate = 0.1; // 10% of sessions
options.experimental.replay.onErrorSampleRate = 1.0;  // All error sessions
```

**Why we're not using it:**
- Privacy: Captures potentially sensitive information
- Quota: Very expensive (large video files)
- Alternatives: Screenshots on error (`attachScreenshot`) is lighter

### 6.6 Release Tracking

Tag errors with app version:

```dart
options.release = 'construculator@1.2.3+45';
```

**Benefits:**
- See which version introduced bugs
- Track regression between releases
- Measure crash-free rate per version

**TODO:** Automate this from `pubspec.yaml` version.

### 6.7 Custom Tags and Context

Add searchable metadata to errors:

```dart
// Global tags (set once)
await Sentry.configureScope((scope) {
  scope.setTag('feature', 'cost_estimation');
  scope.setTag('team', 'mobile');
});

// Event-specific context
Sentry.captureException(
  error,
  withScope: (scope) {
    scope.setTag('operation', 'create_estimation');
    scope.setContexts('estimation', {
      'project_id': projectId,
      'total_cost': totalCost,
    });
  },
);
```

**Use case:** Filter/search errors in Sentry dashboard by feature, team, operation type.

---

## 7. Practical Usage

### 7.1 Log a Failure Once, in the Data Layer

Every `error()` and `omg()` is a billed Sentry event, so one failure sends one event:

- A remote data source does not log a failure it passes on. Its repository logs it once, after sorting it, and passes the original stack trace so the event still points at the failing call.
- A data source, wrapper or service that has no repository above it, such as the PowerSync connector, logs the failure itself.
- Use cases, BLoCs and widgets never call `error()` or `omg()`. `test/libraries/logging/units/sentry_event_layers_test.dart` fails when one does.
- A widget that catches a failure nothing below it reported, such as a route that cannot open, shows its message and rethrows. The Sentry SDK then reports it once, as an uncaught error.
- Code that has already logged a failure and must still throw into the auth event queue throws an `ExpectedException`, which the queue logs as a warning.

### 7.2 Expected and Unexpected Failures

For a failed server call, use `remoteFailure` from `lib/libraries/supabase/remote_failure_classifier.dart`. It picks the level from the error:

```dart
_logger.remoteFailure(
  'Unexpected error $operation: ${error.runtimeType}',
  error,
  stackTrace,
);
```

| Failure | Level |
|---------|-------|
| Timeout, no signal, dropped connection | `warning()` |
| Row not found (`PGRST116`), duplicate (`23505`), foreign key (`23503`) | `warning()` |
| Wrong credentials, email taken, signup turned off, same password | `warning()` |
| Auth rate limit, which can mean the project's email or SMS allowance is used up | `error()` |
| Broken or missing session token (`bad_jwt`, `session_not_found` and similar) | `error()` |
| Permission refused (`42501`) | `error()` |
| Any other server error, and a response that cannot be parsed | `error()` |

### 7.3 What You'll See in Sentry

When an error occurs, Sentry shows:
- Exception type and message
- Stack trace
- Breadcrumb trail (all `info()` / `warning()` calls before the error)
- Tags: `logger_tag`, `environment`
- User context (if set)
- Device info, OS, Flutter version

---

## 8. Testing

To test locally, temporarily add DSN to `.env.dev`:

```dotenv
SENTRY_DSN=https://your-test-dsn@sentry.io/project
```

Trigger a test error:

```dart
AppLogger().tag('Test').error(
  'Testing Sentry',
  Exception('Test error'),
  StackTrace.current,
);
```

Verify in Sentry dashboard → Issues.

**Remember to remove DSN before committing.**

---

## 9. Best Practices

### 9.1 Don't Send PII

```dart
// ❌ Bad
_logger.error('Login failed for user@example.com');

// ✅ Good
_logger.error('Login failed for userId: $userId');
```

### 9.2 Include Context

Name the operation and the outcome, and add an identifier or an error code.
Do not add exception text: `message`, `details` and `hint` of a Postgres error
can echo the row or the value that failed, and the text of an HTTP exception
contains the request URL with its query string.

```dart
// ✅ Good - operation, identifier and error code
_logger.error(
  'PostgreSQL error during $operation [projectId=$projectId]: '
  'code=${error.code}',
  error,
);

// ✅ Good - exception type for an unexpected error
_logger.error('Unexpected error $operation: ${error.runtimeType}', error);

// ❌ Bad - the exception text can carry what the user typed
_logger.error('PostgreSQL error during $operation: ${error.message}');
```

Do not write an exception or its `message`, `details` or `hint` into the log message. Postgres and network errors can quote what the user sent, such as `Key (email)=(x@y.com) already exists`. Write `${error.runtimeType}` or the error `code` instead.

Search text and URLs never go into an info, warning or error message, in any
layer. `debug` messages never reach Sentry and may still carry them. This is
what CA-1449 removed from the project and global search data sources and
repositories, the project search bloc and the URL launcher.

### 9.2.1 URL Scrubbing

`SentryWrapperImpl` installs `scrubBreadcrumbUrls` as `beforeBreadcrumb` and
`scrubEventUrls` as `beforeSend` (`lib/libraries/sentry/sentry_url_scrubber.dart`).
They remove the query string and fragment from http(s) and ws(s) URLs in
breadcrumb messages and data, event messages, exception values, tags, the
transaction name and custom contexts such as the `log` context that
`AppLogger.error` fills. They drop the SDK's `http.query` and `http.fragment`
breadcrumb entries and reduce the event request to its method and URL.

This is a safety net for a client that is later wrapped by Sentry, not a
replacement for keeping text out of messages. A URL ends at whitespace, so text
after an unencoded space in a query is kept. The scrubber does not recognise
relative paths or URLs without a scheme. It does not scrub `extra`, `user`,
exception mechanism data, breadcrumbs already attached to an event,
transaction spans, or objects other than strings,
maps and lists inside breadcrumb data, and it cannot know search text that is
not part of a URL. If scrubbing fails, the breadcrumb or event is dropped
instead of being sent unscrubbed.

### 9.3 Use Breadcrumbs Liberally

`info()` and `warning()` don't cost quota - use them to create a trail:

```dart
_logger.info('User tapped create button');
_logger.info('Validation passed');
_logger.warning('Network slow - retrying');
```

---

## 10. Environment Strategy

**Fishfood (.env.dev):**
```dotenv
SENTRY_DSN=  # Empty - disabled
```
- Avoids noise from local development
- Only enable temporarily for testing Sentry integration

**Dogfood (.env.qa):**
```dotenv
SENTRY_DSN=https://your-qa-dsn@sentry.io/project
```
- Separate Sentry project for QA
- Catch bugs before production

**Production (.env.prod):**
```dotenv
SENTRY_DSN=https://your-prod-dsn@sentry.io/project
```
- Main production monitoring

---

## 11. Sentry Cost Estimation

### Assumptions

Before we get into numbers, here's what this estimate is based on:

| Parameter | Value |
|-----------|-------|
| Traces sample rate | 20% (`tracesSampleRate = 0.2`) |
| Sessions per user per day | 1 |
| Crash / unhandled error rate | 0.5% – 1% of sessions |
| Handled errors (`captureException`) | ~4% of sessions trigger `captureException`, averaging 1.5 events per affected session |
| Breadcrumbs | Used for `info()` & `warning()` (don't count toward error quota) |
| Navigator observer | Enabled (contributes spans) |
| Avg spans per traced session | ~10 spans (navigation + network) |
| Avg log size | ~2 KB per entry |
| DAU scenarios | 1k / 100k / 1M |

### How We Calculate

**Errors:**
```
Total errors = (DAU × crash rate × 30) + (DAU × 4% × 1.5 events × 30)
```

In a well-maintained production app, `captureException` should only fire when something genuinely unexpected happens—a failed API parse, an auth token refresh failure, a storage read error. Most users will have a smooth session with zero handled errors. We estimate ~4% of sessions trigger at least one `captureException`, averaging 1.5 events per affected session.

**Spans (Tracing):**
```
Spans = DAU × 10 spans/session × 20% sample rate × 30 days
```

Only 20% of sessions are traced. Each traced session generates roughly 10 spans from navigation (`SentryNavigatorObserver`) and any instrumented network calls.

**Logs:**
```
Log volume = DAU × avg log entries/session × 2 KB × 30 days
```

We estimate ~50 log entries per session (breadcrumbs + structured logs attached to events). Note that breadcrumbs attached to errors are part of the error payload, not separate log volume.

**Session Replays:**
Replays are triggered on errors. We estimate 1 replay per crash event. At the default 50 replays/month limit, this runs out quickly at higher DAU.

### Usage Estimates by DAU Tier

**Crash rate (1%) scenario:**

| Metric | 1k DAU | 100k DAU | 1M DAU |
|--------|--------|----------|--------|
| Unhandled errors/month | ~300 | ~30k | ~300k |
| Handled errors/month (4% sessions, 1.5 avg) | ~1,800 | ~180k | ~1.8M |
| Total error events/month | ~2.1k | ~210k | ~2.1M |
| Spans/month (20% sampled, 10 spans) | ~60k | ~6M | ~60M |
| Session replays/month | ~300 | ~30k | ~300k |
| Log volume/month (50 entries × 2KB) | ~3 GB | ~300 GB | ~3 TB |

**Key insight:** With a realistic 4% session rate, 1k DAU sits comfortably within the Team tier (~2.1k errors/month vs 50k limit). The picture changes sharply at 100k DAU (~210k/month), where you'd exceed the Team/Business quota and need either rate limiting or an Enterprise plan.

> ⚠️ **Note:** These numbers assume `captureException` is reserved for genuinely unexpected failures (failed API response parsing, auth token refresh errors, critical storage failures). Using it for expected API errors (404s), validation failures, or informational logging will inflate error count fast and push into a higher tier unnecessarily. When in doubt, use `addBreadcrumb` instead—it's free and gives the same context trail attached to error events.

### Sentry Tier Breakdown

| Tier | Price | Error Events | Spans | Replays | Logs | Users |
|------|-------|--------------|-------|---------|------|-------|
| Developer | $0/mo | 5k | 5M | 50 | 5 GB | 1 |
| Team | $26/mo (annual) | 50k | 5M | 50 | 5 GB | Unlimited |
| Business | $80/mo (annual) | 50k | 5M | 50 | 5 GB | Unlimited |
| Enterprise | Custom | Custom | Custom | Custom | Custom | Unlimited |

**Additional data beyond plan limits:** +$0.50/GB logs.

### Where Each Tier Breaks

**Developer (free):** Fine for solo development and SDK testing. With disciplined `captureException` usage (~4% sessions), even a small user base stays under 5k for a while, but any real traffic will exceed this fast.

**Team ($26/mo):** A solid starting point. At 1k DAU with realistic usage (~2.1k errors/month), you're well within limits. Starts breaking around 25k DAU where handled errors approach the 50k ceiling. Good choice for early-stage apps.

**Business ($80/mo):** Same error quota as Team (50k), but the main value is **90-day data retention** (vs 30 days on Team). Also adds better alerting, SSO, and compliance features. The quota problem doesn't change—you'd still need rate limiting. The upgrade is about data retention and lookback for analytics, not quota.

**Enterprise:** Required at 100k+ DAU where error volume (~210k/month) exceeds the 50k quota. At this scale, client-side rate limiting also becomes important to manage spikes.

### Cost Control Strategies

#### 1. Spike Protection
Sentry's built-in feature that automatically drops events when you're on track to exceed your monthly quota. It kicks in when Sentry predicts you'll exceed limits based on current rate.

**Recommended:** Enable this. Without it, a single bug hitting millions of users could exhaust your entire monthly quota in hours and stop error reporting for the rest of the month.

#### 2. Spend Notifications
Sentry will email you when you hit certain thresholds of your quota (e.g., 50%, 80%, 100%). Set these up so you're not surprised by overage charges at the end of the month.

#### 3. Client-Side Rate Limiting
This is the most impactful lever you have. You can configure the Sentry SDK to drop events before they're even sent:

| Technique | What it does | When to use |
|-----------|--------------|-------------|
| `beforeSend` callback | Inspect and drop events before sending—can filter by type, message, or user | Filter out noisy, low-value errors |
| `maxBreadcrumbs` | Limit breadcrumb buffer size per event | Reduce payload size |
| `sampleRate` (errors) | Random % of error events to send (separate from `tracesSampleRate`) | Reduce error volume for high-traffic apps |
| `tracesSampleRate` | % of sessions to trace (you're already at 20%) | Already configured |
| `ignoreErrors` | Regex list of error messages to never send | Filter out 3rd party / network noise |

**Quick win:** Add a `beforeSend` that checks if the same error has been sent more than once in the current session. This alone can cut error volume by 60–80% without losing meaningful signal.

#### 4. Fingerprinting
By default Sentry groups similar errors together into 'issues' using automatic fingerprinting. But you can customize this to merge noisy variants of the same problem into one issue—which keeps your dashboard clean but doesn't reduce event volume.

**Important distinction:** Fingerprinting affects grouping and issue count, NOT quota consumption. Each individual error event still counts against your limit regardless of how it's fingerprinted. Use fingerprinting for signal quality, not cost control.

### Practical Recommendation

| DAU | Recommended Plan | Key Action Required |
|-----|------------------|---------------------|
| < 500 DAU | Developer (free) | Fine with disciplined `captureException` usage |
| 1k DAU | Team | Comfortably within 50k limit (~2.1k errors/month) |
| 10k–25k DAU | Team or Business* | Start monitoring quota usage; consider rate limiting above 25k DAU |
| 25k–100k DAU | Team or Business* + rate limiting | Approaching/exceeding 50k quota; client-side rate limiting required |
| 100k+ DAU | Enterprise | Exceeds Team/Business quota; custom quota negotiation required |

*Choose Business if you need 90-day data retention for trend analysis; otherwise Team is sufficient.

---

## 12. Summary

**Currently enabled:**
- ✅ Error capture via `AppLogger.error()` / `AppLogger.omg()`
- ✅ Breadcrumbs via `AppLogger.info()` / `AppLogger.warning()`
- ✅ Automatic crash reports
- ✅ Failed HTTP request tracking
- ✅ Session tracking (crash-free rate)

**Available but not enabled (can add later):**
- 📊 Performance monitoring (app start, TTID, TTFD, route transitions)
- 🧭 Navigation tracking via `SentryNavigatorObserver`
- 📝 User feedback collection
- 🏷️ Release tracking (version tagging)
- 🎥 Session replay (not recommended - privacy/cost)

**Integration approach:**
- All error reporting happens through `AppLogger` - no direct Sentry calls in repositories
- Developers don't need to change existing code
- BLoCs don't log errors - only repositories do

---

## 13. Related Documentation

- [Sentry Flutter Documentation](https://docs.sentry.io/platforms/flutter/)
- [Performance Monitoring](https://docs.sentry.io/platforms/flutter/performance/)
- [Breadcrumbs](https://docs.sentry.io/platforms/flutter/enriching-events/breadcrumbs/)
- [User Context](https://docs.sentry.io/platforms/flutter/enriching-events/identify-user/)

---
