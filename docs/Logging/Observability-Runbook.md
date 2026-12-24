# Observability Runbook

How to use Sentry and PostHog for Construculator. The statements about the app
were checked against the code on 2026-12-24. For how the integrations are
built, see [Sentry](Sentry.md) and [PostHog](Posthog-Integration.md).

## What each tool answers

| Tool | Question | What it receives |
|------|----------|------------------|
| Sentry | What is broken? | Errors, crashes, the steps before them, performance traces |
| PostHog | What do people do? | Events such as a sign-in or an opened screen, and feature flags |

## Which builds send data

| Build | Sentry environment | Sentry | PostHog |
|-------|--------------------|--------|---------|
| fishfood (`ENVIRONMENT=dev`) | `Development` | When `SENTRY_DSN` is set | When `ANALYTICS_ENABLED=true` and the key and host are set |
| dogfood (`ENVIRONMENT=qa`) | `QA` | Yes, CI fails the build without a DSN | No |
| prod (`ENVIRONMENT=prod`) | `Production` | Yes, CI fails the build without a DSN | No |
| performance lab (`ENVIRONMENT=perf`) | none | No | No |

- `scripts/ci/generate_env_file.sh` forces `ANALYTICS_ENABLED=false` for `qa`,
  `prod` and `perf`, whatever Codemagic holds.
- `codemagic.yaml` has no prod release workflow yet.
- An app without a DSN prints `Sentry is off: SENTRY_DSN is empty` on the
  console.

## Read Sentry

1. Open the project, then **Issues**. One row is many copies of one problem.
2. Set the **environment** filter to `Development`, `QA` or `Production`, and
   pick a date range.
3. Sort by users affected, or by number of events.
4. Open an issue and read it in this order:
   - **Title.** For errors logged with an error object it is
     `LoggedErrorType: <type>`, and the text of the error is not sent. Errors
     logged without one are titled with the logged message. Never put user data
     or error text into a log message.
   - **`log` context.** The message the code logged.
   - **Breadcrumbs.** The `info` and `warning` logs and the screens before the
     error.
   - **Stack trace.** Where it happened.
   - **Tags.** `logger_tag` (which class logged it), `error_type`,
     `environment`, `release`.
   - **User.** The Supabase user id, when someone was signed in.

The SDK sets `release` and `dist` from the app version and build number.

## Read PostHog

1. Open **Activity** (live events). Use it to see that data arrives.
2. Open **Product analytics** and make a **Trends** insight: pick an event, a
   date range and, if useful, a property to break down by.
3. Make a **Funnel** to see where people stop, for example `screen_viewed` then
   `user_registered`.
4. Open **Feature flags** to see who gets a flag. The app reads one flag,
   `calculator-enabled`, once at start-up.

The app sends these events:

| Event | Sent when |
|-------|-----------|
| `screen_viewed` | A screen is opened. Going back, switching tabs and screens opened inside a tab do not send it |
| `user_registered` | An account is created |
| `user_registration_failed` | Creating an account fails (`reason`) |
| `user_logged_in` | A password sign-in succeeds |
| `user_login_failed` | A password sign-in fails (`reason`) |
| `user_logged_out` | The user signs out from the app |

Every event carries `app_version`, `platform` and `screen_name`. The person is
the Supabase user id. A sign-out, including an expired session, clears the
identity.

## Keep dev, QA and prod data apart

- **Sentry:** one project can hold all builds. Always set the environment filter
  before reading a number.
- **PostHog:** only fishfood sends data, to one project. Events have no
  environment property, so do not turn on dogfood or prod in the same project.

## Weekly review (15 minutes)

**Owner:** `@ripplearcgit`

No saved dashboards or alerts are confirmed yet
([CA-1418](https://ripplearc.youtrack.cloud/issue/CA-1418)), so use these views.

1. **Sentry, 5 minutes.** Issues, last 7 days, `Production` and then `QA`. Look
   at new issues first, then at the ones with the most users.
2. **PostHog, 5 minutes.** Trends for the last 7 days: `user_registered`,
   `user_logged_in`, `user_login_failed` broken down by `reason`, and
   `screen_viewed` broken down by `screen_name`.
3. **Decide, 5 minutes.** Each new Sentry issue gets a YouTrack ticket, or is
   resolved or ignored with a reason. Each surprising PostHog number gets a
   ticket or a named person to look at it.

## Before each release

In Sentry, filter Issues to `environment:QA` and the release under test. Fix
each unresolved issue, or file a ticket and accept it, before the release.

## See your own test event

1. Create `assets/env/.env.dev` from `assets/env/.env.template` if it does not
   exist. Ask a team member for the dev values of `SENTRY_DSN`,
   `POSTHOG_API_KEY` and `POSTHOG_HOST`, and set `ANALYTICS_ENABLED=true`.
2. For Sentry, add this as the first line inside the
   `sentryWrapper.initialize` callback in `lib/main.dart`:

   ```dart
   AppLogger().tag('Test').error(
     'Testing Sentry',
     Exception('Test error'),
     StackTrace.current,
   );
   ```

3. Run the app:

   ```sh
   fvm dart run scripts/ci/resolve_build_features.dart fishfood
   fvm flutter run --flavor fishfood \
     --dart-define=ENVIRONMENT=dev \
     --dart-define-from-file=build/generated/flavors/fishfood.json
   ```

4. In Sentry, open Issues with the environment `Development`. Look for
   `LoggedErrorType: _Exception` with the tag `logger_tag: Test`.
5. In PostHog, open Activity and look for `screen_viewed`.
6. Remove the line from `lib/main.dart`.

If the Sentry event does not appear, try an emulator or another phone. On an
Infinix X6816 debug build, events were saved on the phone and not sent. The
cause is not known yet:
[CA-1712](https://ripplearc.youtrack.cloud/issue/CA-1712).

## Set up a new flavor or a second PostHog project

1. Create the project in Sentry or PostHog and copy its DSN, or its API key and
   host.
2. In Codemagic, put these in the environment group of the build
   (`construculator_dev`, `construculator_qa` or `construculator_prod`), marked
   secure: `ENVIRONMENT`, `SENTRY_DSN`, `POSTHOG_API_KEY`, `POSTHOG_HOST`.
3. For PostHog on `qa` or `prod`, also change
   `scripts/ci/generate_env_file.sh`, which forces `ANALYTICS_ENABLED=false`
   there. Feature flags follow the same switch
   ([CA-1417](https://ripplearc.youtrack.cloud/issue/CA-1417)).
4. Build the flavor and prove that data arrives: cause one test error as above
   and open one screen, then find both in the new project.

## Still unknown

To be filled in by
[CA-1418](https://ripplearc.youtrack.cloud/issue/CA-1418):

| Question | Answer |
|----------|--------|
| Sentry plan | unknown |
| PostHog plan and number of projects | unknown |
| Who receives Sentry alerts | unknown |
| Saved PostHog dashboards | none confirmed |
