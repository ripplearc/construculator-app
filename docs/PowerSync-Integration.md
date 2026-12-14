# PowerSync Integration

**Status as of 2026-08-27.** This is the handover doc referenced (but not previously
written) by [CA-643](https://ripplearc.youtrack.cloud/issue/CA-643) as the "PowerSync
Integration Wiki." It documents what actually exists today — merged code, open PRs, and
real subtask status — not a design proposal. Branch/PR state changes fast in this stack;
treat anything below tagged with a date as a snapshot, and re-verify before relying on it
for a merge decision.

**Related:** [CA-643](https://ripplearc.youtrack.cloud/issue/CA-643) (parent) ·
[CA-918](https://ripplearc.youtrack.cloud/issue/CA-918) (this spike) ·
`skills/code-data-powersync/SKILL.md` (agentic-coding skill for writing PowerSync data
layers — currently on an unmerged branch, see [Open Findings](#open-findings-and-gaps))

---

## Table of Contents

1. [Architecture](#architecture)
2. [What's Merged vs What's Still on the Stack](#whats-merged-vs-whats-still-on-the-stack)
3. [CA-643 Subtask Status](#ca-643-subtask-status)
4. [The Seam: Manager / Wrapper / Data Source](#the-seam-manager--wrapper--data-source)
5. [On-Demand Sync-Stream Lifecycle](#on-demand-sync-stream-lifecycle)
6. [Auth-Driven Connect / Disconnect](#auth-driven-connect--disconnect)
7. [Local Development Environment](#local-development-environment)
8. [Backend Config Invariants](#backend-config-invariants)
9. [Open Findings and Gaps](#open-findings-and-gaps)

---

## Architecture

```
Supabase Postgres  →  PowerSync Service  →  Flutter SDK (PowerSyncDatabase)  →  local SQLite
        ↑                                            │
        └──────────── upload queue (connector) ──────┘
```

- **Auth:** JWT-based via Supabase Auth. `SupabasePowerSyncConnector.fetchCredentials()`
  refreshes the Supabase session and hands PowerSync the access token.
- **Sync:** WAL replication, Sync Streams (**Edition 3**) — some streams auto-subscribe on
  connect (user profile, projects, memberships), others are on-demand, activated only
  while a feature is actively watching (cost estimates).
- **Writes:** optimistic and local-first. `execute()` commits to local SQLite immediately
  and queues the row for background upload; the connector drains the queue and applies it
  to Supabase. A write's `Future<Either<Failure, void>>` return means "persisted locally +
  queued," **not** "accepted by the server" — server rejection (RLS denial) is async and
  currently silent to the user (see [Open Findings](#open-findings-and-gaps)).
- **Conflict resolution:** server-authoritative. The connector completes the transaction to
  unblock the queue, rather than retrying, for RLS denials (Postgres `42501`), but only
  while the user of the batch is still the active user and Supabase holds a session for that
  user (without one, a denial may only mean the session ended, so the edits stay on the
  phone and the upload is retried later); for a `your_rates` or `cost_items` change the
  server refuses (and a `cost_items` change whose `calculation` is not JSON); for a
  `user_calculator_stores` change refused as a duplicate (the live row is overwritten when
  it can be, and the change is skipped when it is gone); and for a `cost_estimates` update
  the server answers with no row (`PGRST116`: the estimate is gone or this user may not
  edit it; no refusal is recorded for the user). Every other upload error is treated as
  transient and rethrown so PowerSync retries automatically. A request that gets no answer
  within 15 seconds fails and is retried the same way.

---

## What's Merged vs What's Still on the Stack

### Merged (on `main`)

| PR | Ticket | What it added |
|---|---|---|
| [#283](https://github.com/ripplearc/construculator-app/pull/283) | CA-645 | `lib/libraries/powersync/models/schema.dart` — client-side SQLite schema |
| [#284](https://github.com/ripplearc/construculator-app/pull/284) | CA-646 | `lib/libraries/powersync/data/connectors/supabase_powersync_connector.dart`, `powersync_module.dart` (connector binding only), `testing/fake_powersync_database.dart` |
| [#364](https://github.com/ripplearc/construculator-app/pull/364) | CA-648 | `lib/libraries/powersync/data/open_powersync_database.dart`, `interfaces/powersync_manager.dart` + `powersync_manager_impl.dart` (auth-driven connect/disconnect), `powersync_module.dart` (adds the `PowerSyncDatabase` + `PowerSyncManager` binds), `powerSyncDatabase` threaded through `AppBootstrap` |

On `main` today, `PowerSyncModule` binds `PowerSyncBackendConnector`, the opened
`PowerSyncDatabase`, and `PowerSyncManager` (a singleton that connects and clears only when its caller asks).
`PowerSyncDatabaseWrapper` is the one seam not yet on `main` — it arrives via #367 in the
open stack below.

> **Branches `feat/init-powersync-flutter`, `feat/powersync-configs`, and
> `feat/wire-powersync` are not stale** — they're the (undeleted) source branches for
> #283, #284, and #364 above, already merged. Ignore them when reasoning about what's
> still open.

### Open stack (unmerged, as of 2026-08-27)

The ticket that spawned this doc described a "4-PR chain." With #364 now merged, it's
**four** open PRs — the skill-doc PR contributes no `lib/` code, which makes it easy to
miss as a distinct link:

```
main  ← feat/wire-powersync merged via PR #364 (CA-648)
 └─ feat/power-sync-wrappers                   PR #367  CA-648  OPEN
     └─ skills/create-agentic-skill-for-powersync   PR #368  CA-671  OPEN (docs only)
         └─ feat/powersync_cost_estimate_data_source  PR #405  "migration PR1"  OPEN
             └─ feat/watch_estimation_by_id  PR #529  "PR2"  OPEN
```

PR #529 was not mentioned in the ticket that spawned this doc — it's already stacked on
top of #405 and will land next; flagging it here so it isn't a surprise.

| PR | Base ← Head | Adds |
|---|---|---|
| [#367](https://github.com/ripplearc/construculator-app/pull/367) | `feat/wire-powersync` (merged) ← `feat/power-sync-wrappers` | `PowerSyncDatabaseWrapper` interface + impl + fake (`getAll`/`watch`/`execute`/`writeTransaction`/`syncStream`) |
| [#368](https://github.com/ripplearc/construculator-app/pull/368) | `feat/power-sync-wrappers` ← `skills/create-agentic-skill-for-powersync` | `skills/code-data-powersync/SKILL.md` — the agentic-coding skill for writing PowerSync data layers |
| [#405](https://github.com/ripplearc/construculator-app/pull/405) | `skills/create-agentic-skill-for-powersync` ← `feat/powersync_cost_estimate_data_source` | First consumer: `PowerSyncCostEstimationDataSource(Impl)`, `CostEstimateDto`, DI registration |
| [#529](https://github.com/ripplearc/construculator-app/pull/529) | `feat/powersync_cost_estimate_data_source` ← `feat/watch_estimation_by_id` | `watchEstimationById` |

**Note:** #405 registers `PowerSyncCostEstimationDataSource` in DI. Since CA-1359 and
CA-1423, `CostEstimationRepositoryImpl` reads the estimate list through it and writes a
create, rename, lock change and delete to the phone's database, and PowerSync uploads them
later. Only the estimate summary's fallback read (`getEstimation`, when the phone has no
such row) still goes to Supabase.

### Does this still work on Flutter 3.44 / current coreui?

The ticket that spawned this doc flagged these branches as predating the Flutter 3.44 SDK
upgrade (CA-805) by roughly 100 commits — a real risk if true, since `a108666f9` (the
3.44 upgrade) and `d0d5878c2` (CA-825, the deprecated-API migration that followed it) both
landed on `main` well after this stack was cut.

**As of 2026-08-27, this needs re-checking before the stack lands.** The narrow facts still
hold — `a108666f9` (the 3.44 upgrade) and `d0d5878c2` (CA-825, the deprecated-API migration)
are old commits and remain ancestors of the four open branches. But those branches have
since drifted: `feat/power-sync-wrappers` (#367) and `feat/powersync_cost_estimate_data_source`
(#405) are **diverged from `main` — roughly 14 commits behind** after the 2026-08-25 merge
of #364. That much unreviewed `main` drift is exactly what can reintroduce API breakage, so
re-rebase each open branch onto `main` and re-confirm the 3.44 / CA-825 ancestry
(`git merge-base --is-ancestor <main-tip> origin/<branch>`) before relying on it.

---

## CA-643 Subtask Status

Real Stage as pulled from YouTrack today, not the ticket text:

| Ticket | Summary | Stage | Assignee | Points | Repo evidence |
|---|---|---|---|---|---|
| [CA-644](https://ripplearc.youtrack.cloud/issue/CA-644) | Local PowerSync dev environment | **Review** | Unassigned | 2 | No PR in this repo — Docker/YAML config lives in the backend repo, unverified here |
| [CA-645](https://ripplearc.youtrack.cloud/issue/CA-645) | Flutter schema, auto-table creation | **Review** | Unassigned | 2 | **Merged** — PR #283 |
| [CA-646](https://ripplearc.youtrack.cloud/issue/CA-646) | Backend connector, RLS error handling | **Review** | Unassigned | 2 | **Merged** — PR #284 |
| [CA-647](https://ripplearc.youtrack.cloud/issue/CA-647) | Sync Streams for core entities | **Review** | Unassigned | 2 | No PR in this repo — sync-stream YAML lives in the backend repo, unverified here |
| [CA-648](https://ripplearc.youtrack.cloud/issue/CA-648) | On-demand Sync Stream, cost estimates | **Review** | Unassigned | 0 | PR #364 **merged**; #367/#405 still open (see above); [CA-917](https://ripplearc.youtrack.cloud/issue/CA-917) tracks a non-blocking `pubspec.yaml` nit on #367, informally resolved (see below) |

All five sit at Stage=Review and are unassigned — none have progressed further despite
CA-645/CA-646's code already being on `main`. Interpretation: the *code* for CA-645/646
landed, but nobody moved the tickets past Review — treat the Stage field as stale for
those two, not as a signal the work is undone. CA-644 and CA-647 genuinely have no
corresponding code in *this* repo to point to — their deliverables (Docker compose config,
`sync-config.yaml` stream definitions) live in the backend repo referenced by the parent
ticket, which this spike did not have access to audit.

**CA-917, tracking PR #367's `pubspec.yaml` change, reads as informally resolved.** A
reviewer flagged (2026-06-30) that PR #367 promotes `sqlite_async` from a transitive to a
direct `pubspec.yaml` dependency (needed because `powersync_database_wrapper_impl.dart`
imports `SqliteWriteContext`), which violates the project convention of leaving
`pubspec.yaml`/`pubspec.lock` untouched in feature branches, and offered two options: (a)
accept the dependency promotion as impl-layer scaffolding, or (b) change
`writeTransaction`'s signature to avoid the SDK import entirely. What actually happened is
a hybrid, not a pick of either option outright: a later commit (R2, "improve nitss") added
a `_WriteContextAdapter` closure so the `sqlite_async` type no longer leaks into the
repository/interface layer above the impl — but it never touched `pubspec.yaml`, so
`sqlite_async: ^0.13.1` remains a direct dependency today, unchanged since R1. The nit was
flagged 🍊 (non-blocking), and that same review was `APPROVED`; PR #367 has since collected
a second `APPROVED` review (2026-08-19) with the pubspec change still in place. No explicit
team decision is recorded, but two approvals with the dependency promotion left standing is
the closest thing to one — treat CA-917 as informally accepted via option (a) rather than
as a blocker still awaiting a call.

---

## The Seam: Manager / Wrapper / Data Source

Three layers sit between feature code and the native PowerSync SDK, each with a distinct
job. The Manager layer is on `main` (via #364); the Wrapper layer is not yet — it arrives
via #367, and the per-feature data sources land later still (#405 onward).

| Layer | File | Owns |
|---|---|---|
| **Manager** | `powersync_manager.dart` / `powersync_manager_impl.dart` | Global connect/disconnect lifecycle, driven by the sign-in check |
| **Wrapper** | `powersync_database_wrapper.dart` / `_impl.dart` | Per-call seam (`getAll`/`watch`/`execute`/`writeTransaction`/`syncStream`) returning plain `Map` rows, plus `hasUnsentEdits` for the `ps_crud` upload queue — no PowerSync/sqlite types leak above this layer |
| **Data source** | e.g. `powersync_cost_estimation_data_source_impl.dart` | Per-feature on-demand sync-stream activation, tied to `watch()` subscription lifetime |

```dart
abstract class PowerSyncManager {
  PowerSyncDatabase get database;
  Future<void> connect();
  Future<void> connectKeepingData();
  Future<void> disconnectKeepingData();
  Future<void> disconnectMarkingRowsForClear();
  Future<void> disconnectAndClear();
  Future<void> disconnectAndClearOrThrow();
}
```

```dart
abstract class PowerSyncDatabaseWrapper {
  Future<List<Map<String, dynamic>>> getAll(String sql, [List<Object?> parameters = const []]);
  Stream<List<Map<String, dynamic>>> watch(String sql, {List<Object?> parameters = const [], Duration throttle = kDefaultWatchThrottle});
  Future<void> execute(String sql, [List<Object?> parameters = const []]);
  Future<T> writeTransaction<T>(Future<T> Function(WriteContext tx) action);
  Future<SyncStreamHandle> syncStream(String name);
  Future<bool> hasUnsentEdits();
}

abstract class SyncStreamHandle {
  void unsubscribe();
  Future<void> waitForFirstSync();
}
```

`waitForFirstSync()` completes once the stream has delivered its first rows. It
returns at once for a stream that synced in an earlier session. For a stream that has
never synced it waits, and with no signal that never ends, so callers bound the wait
(`LocalYourRatesDataSource` waits up to 3 seconds for a read, and a save waits up to
`yourRatesSaveFirstSyncWait` (1 second, or half of the time the save was given if that is
shorter); after that the wait is dropped and it reads what the phone holds).

`PowerSyncManagerImpl` does not listen to auth events. `SignInCheck` calls `.connect()` once it
has decided whose data is on the phone, or `.connectKeepingData()` when the owner record
names the user who signs in, so the edits kept after an expired session are not cleared. The manager does not check whose rows `.connectKeepingData()` keeps: the caller must be sure they belong to that user. When the Supabase session changes to another user while `.connect()` runs, PowerSync may already have synced that user's rows, because `fetchCredentials` sends the token of the current session. `SignInCheck` then calls `.disconnectMarkingRowsForClear()`, and the next `.connect()` or `.connectKeepingData()` clears them first. `AuthEventService` calls `SignInCheck.stopSyncing()`
(which calls `.disconnectKeepingData()`) when an event arrives for a different user, and
hands an event with no session to `SignOutHandler`. The handler stops syncing, then runs
the shared delete routine (a logout, a delete flag, or no owner record) or keeps the data
and saves the sign-out date (an expired or unreadable session).
Everything else — `PowerSyncDatabase`,
`PowerSyncDatabaseWrapper`, feature data sources — is a normal `addLazySingleton` consumer.

**These two lifecycles are independent, layered on the same already-open database:** the
manager owns the *global* connection (does the app talk to the PowerSync service at all
right now), while `syncStream()`/`SyncStreamHandle.unsubscribe()` in the wrapper owns
*per-feature* activation of individual on-demand streams. A feature can be actively
watching data while the manager is mid-reconnect, and disconnecting the manager doesn't by
itself release any feature's sync-stream handle.

---

## On-Demand Sync-Stream Lifecycle

This was the ticket's central open question: *"How does an on-demand sync stream activate
and deactivate, and where is `SyncStreamHandle.unsubscribe()` supposed to be called?"*

**Answer:** activation is tied to `watch()` subscription lifetime, owned entirely by the
feature data source — not the manager, not the wrapper. `PowerSyncCostEstimationDataSourceImpl.watchEstimations()`
(PR #405) is the concrete, already-correct reference implementation:

```dart
Stream<List<CostEstimateDto>> watchEstimations({required String projectId, ...}) {
  return Stream<List<CostEstimateDto>>.multi((controller) async {
    SyncStreamHandle? handle;
    StreamSubscription<List<CostEstimateDto>>? subscription;
    var listenerCancelled = false;

    Future<void> releaseHandle() async {
      final currentHandle = handle;
      handle = null;
      currentHandle?.unsubscribe();
    }

    // Registered BEFORE the await below — closes the cancel-during-activation race.
    controller.onCancel = () async {
      listenerCancelled = true;
      await subscription?.cancel();
      subscription = null;
      await releaseHandle();
    };

    try {
      handle = await _wrapper.syncStream(_syncStreamName);
    } catch (error, stackTrace) {
      controller.addError(error, stackTrace);
      await controller.close();
      return;
    }

    if (listenerCancelled || !controller.hasListener) {
      await releaseHandle(); // cancelled while syncStream() was still pending
      return;
    }

    subscription = _wrapper
        .watch(sql, parameters: parameters)
        .map((rows) => rows.map(CostEstimateDto.fromRow).toList())
        .listen(controller.add, onError: controller.addError, onDone: controller.close);

    if (listenerCancelled || !controller.hasListener) {
      await subscription?.cancel();
      subscription = null;
      await releaseHandle();
    }
  });
}
```

Sequence: on the **first** listener attach, `syncStream(name)` activates the named stream
server-side (JWT-gated — no client params) and returns a handle. `watch()` then becomes
the source of truth for local data. On **cancel**, the watch subscription is cancelled and
`handle.unsubscribe()` releases the on-demand stream — so it only stays active while
something is actually watching it.

### The skill doc's guidance matches this

`skills/code-data-powersync/SKILL.md` (PR #368, still open) teaches this exact pattern to
every future implementer. As of review round R3 (2026-07-09), reviewer `ripplearcgit` had
flagged **two open 🔴 findings** against the worked example:

1. `controller.onCancel` in the SKILL.md example was assigned **after** the `await
   _wrapper.syncStream(...)` call, not before. If the subscriber cancels while that await
   is still pending, the cancel fires before `onCancel` is set — Dart does not retroactively
   invoke a handler assigned after the cancel already happened — so both the sync-stream
   handle and the watch subscription leak. Reviewer reproduced this directly against
   `Stream.multi` (Dart 3.29.2) to confirm.
2. The example's `await _wrapper.syncStream(...)` wasn't wrapped in try/catch, so a throw
   (JWT denial, no network) escaped as an unhandled Zone exception instead of reaching
   `controller.addError` — contradicting the skill's own testing guidance a few sections
   later, which asserts that exact propagation path.

**Both were fixed the same day**, in commit `ea326af25` ("R3: fix: cancel-before-activation
race and unhandled syncStream() throw in on-demand example"): `onCancel` is now registered
synchronously before the `syncStream()` await (with a `cancelled` flag checked once it
resolves, releasing the handle immediately if a cancel raced it), and the `syncStream()`
call is wrapped in try/catch so a throw surfaces via `controller.addError` instead of
escaping as an unhandled exception. A later commit on #368 (`e243efc67`, "R4: sync the
skill with the changes") then replaced the worked `Stream.multi(...)` block with prose
rules — so there's no literal snippet left to copy — but those rules match the production
implementation above.

---

## Auth-Driven Connect / Disconnect

`disconnectAndClearOrThrow()` is the variant for the delete routine of the sign-out design:
it clears whatever the connection state is, and throws when the clear fails, where
`disconnectAndClear()` skips a disconnected manager and only logs a failure. It resets the
manager's state, so a later `connect()` works, and a failed clear is retried before that
connect. Only `PowerSyncSyncedDataService` calls it.

**Feature code never calls `powerSyncManager.connect()` or `.disconnectAndClear()`.** The
sign-in check, the sign-out handler and the auth event service do, in this order for every
Supabase auth event:

1. `AuthManagerImpl.logout()` calls `SupabaseWrapper.signOut()` → the Supabase SDK's own
   `auth.signOut()`. `AuthManagerImpl` has no PowerSync awareness at all.
2. That triggers `SupabaseWrapper.onAuthStateChange` to emit `AuthChangeEvent.signedOut`.
3. `AuthEventService` puts the event on the queue. An event with a session runs
   `SignInCheck`, which compares the session's user with the owner record, then adds the
   session module and calls `connect()`. An event with no session runs
   `SignOutHandler`, which stops syncing, shows the sign-in screen and ends the session
   module when a session is active, and then deletes or keeps the local data by what
   ended the session, except a first
   event (`initialSession`) whose saved value cannot be read as a session: start-up
   recovery removes that value, saves the sign-out date when an owner record exists, and
   clears nothing. A sign-out the app starts itself carries an intent that the handler
   follows instead of the reason: `delete`, `keep`, or `handled`. Today only start-up
   recovery's own sign-out sets one, `handled`, and its delete runs through the handler in
   the same item, so it runs once. A
   saved value that reads fine, or a read that fails, removes nothing and ends in the
   blocked state. Start-up recovery is the first item on the queue; it finishes a delete
   that a crash stopped before any event item runs. An event for a different user than
   the connected one calls `SignInCheck.stopSyncing()`, which calls
   `disconnectKeepingData()`, at once, before it joins the queue. If a connect is still
   running when the different user arrives, the check stops that connection as soon as it
   ends. The manager itself ignores the stream.

**Sign-out with a different user on the same device:** the shared delete routine calls
`disconnectAndClearOrThrow()`, which uses `clearLocal: false`. It wipes the locally synced
SQLite data and keeps the `Table.localOnly` tables. A sign-out for an expired session only
stops syncing and clears nothing. The next sign-in check for a different user triggers
a fresh `connect()` and resync, so synced rows do not leak between users. Local-only rows
do stay, which is why they are registered below. This wasn't independently tested
end-to-end in this spike. It's a read of the implementation's intent, not a verified
behavior.

**Local-only tables:** every `Table.localOnly` in `schema.dart` is listed in
`LocalOnlyTableRegistry` as "clear when the user changes" or "keep as a device setting",
and a test fails when one is not registered. Add the entry in the same change as a new
local-only table. `LocalDataDeleteService` runs `clearForUserChange` of every
registration (a device setting is kept), but nothing calls the service yet: the sign-in
check and the sign-out handler of the sign-out design will. Today only `current_company`
is deleted on sign-out, by `CurrentCompanyResolver.clearCache()`, and a failed delete is
only logged. Nothing empties `your_rate_refusals` on sign-out.

`FakeSupabaseWrapper._authStateController` was changed from `.broadcast()` to
`.broadcast(sync: true)` (PR #364) specifically so tests can assert on both listeners'
reactions synchronously, without draining the event loop. This is a shared-fake change —
it affects every other test using `FakeSupabaseWrapper`, not just PowerSync tests.

---

## Local Development Environment

Per [CA-644](https://ripplearc.youtrack.cloud/issue/CA-644) (Stage=Review, no code in this
repo to verify against): PowerSync runs as a Docker container alongside the local Supabase
stack, replicating from Postgres via WAL and issuing JWKS-verified credentials.

```
PS_POSTGRESQL_URI=postgresql://postgres:postgres@supabase_db:5432/postgres
PS_PORT=8080
PS_BACKEND_JWKS_URI=http://supabase_kong:8000/auth/v1/.well-known/jwks.json
PS_API_TOKEN=<generate-random-token>
```

Verify with `curl http://localhost:54321/auth/v1/.well-known/jwks.json` (non-empty keys
array) and `docker compose --file ./powersync/compose.yaml up -d`, then confirm the
PowerSync dashboard is reachable at `http://localhost:8080`.

**Known footgun:** `npx supabase@latest` is broken on darwin-arm64. Use `docker exec`
against the already-running local Supabase stack instead of the `npx` CLI wrapper.

This spike did not re-run or independently verify the local dev environment — the compose
file, `powersync.yaml`, and `sync-config.yaml` referenced by CA-644 were not found in this
repo, which matches the parent ticket's note that backend-side config lives outside it.
Confirming this setup still works is unfinished work, not something this doc can attest to.

---

## Backend Config Invariants

The PowerSync sync rules (`sync-streams.yaml`) live in the backend repo, not here — this
doc doesn't reproduce them (drift risk), but changing or adding a synced table requires
reconciling all of the following, per `skills/code-data-powersync/SKILL.md` §4:

- **Schema ↔ stream-SELECT parity.** Every column `schema.dart` declares for a table must
  be SELECTed by the matching backend stream, same names/types. A mismatch causes **silent
  data loss** — missing columns, no error.
- **RLS mirrors the connector.** The connector uploads via `upsert`/`update`/`delete` keyed
  on `id`; RLS policies must permit exactly those operations or uploads fail permanently
  (`42501`).
- **Table is in the Postgres publication** PowerSync replicates from — absence means it
  never syncs down, silently.
- **Permissions are JWT-derived, server-side** — the client passes no parameters for
  membership/permission checks; confirm the claim exists in the issued JWT.
- **On-demand streams are registered** in the backend sync rules so `syncStream(name)` from
  the client actually activates something.

None of these were independently verified against the backend repo in this spike.

---

## Open Findings and Gaps

Punch list of what's real vs. still needed before this stack can land, gathered from PR
review threads and direct code reading — not from re-running the app:

- **PR #368 (SKILL.md)'s 2 🔴 findings are fixed** (commit `ea326af25`, same-day fix); a
  later commit (`e243efc67`, R4) then swapped the worked `Stream.multi(...)` block for
  prose rules, so there's no snippet to copy — the rules match the production
  implementation — see [On-Demand Sync-Stream Lifecycle](#on-demand-sync-stream-lifecycle).
- **CA-917 (`sqlite_async` direct dependency on PR #367) reads as informally resolved,
  not blocking.** `sqlite_async` is still a direct `pubspec.yaml` dependency (added R1,
  unchanged since); the SDK-type leak into the repository layer was separately fixed via
  an adapter closure in R2. The flag was a non-blocking nit, and #367 has since collected
  two `APPROVED` reviews (2026-06-30, 2026-08-19) with the dependency promotion still in
  place — see [CA-643 Subtask Status](#ca-643-subtask-status).
- **RLS-denial conflicts are silent to the user.** `SupabasePowerSyncConnector` already
  distinguishes permanent RLS denials from transient errors correctly, but surfacing that
  to the UI is an explicit `TODO: [CA-660]` — not yet implemented.
- **`cost_items` is written on the phone and has no sync stream.** The Material form saves a
  line to the phone's `cost_items` table first (CA-1289). No backend stream sends that table
  down, so the phone holds only the lines it wrote itself, and PowerSync removes a line from
  the phone at the next sync checkpoint after its upload, because no stream covers it. The estimate total therefore joins
  the server's lines, the phone's lines and the lines the server refused (below) by id. When
  the server does not answer within 5 seconds the total returns its normal failure, so the page
  shows its error with Try again, and never a total made of the phone's lines alone. The cost
  items stream is part of CA-648.
- **Sign-out removes lines that were not sent yet.** Every clear of the PowerSync database
  deletes writes still in the upload queue, including `clearLocal: false`. The design in
  "Keep or delete local-only data on sign-out, per account" (CA-1297) warns before a logout
  with unsent edits and keeps them after an expired session. Neither is built yet.
- **`cost_items` upload details.** PowerSync leaves a null column out of a queued PUT, so the
  connector sends every `cost_items` column on a PUT (null where the line has no value), and a
  resend can clear a field. It also decodes `calculation` from JSON text to an object. A
  `cost_items` line the server refuses with `42501` (an estimate that was deleted, or access that
  was removed) is kept while a valid session of the batch's user exists. Without one,
  the edit stays queued and the upload is retried later. The connector saves the phone's row as JSON in the local-only
  `cost_item_refusals` table (with the time and the reason), skips the change so the queue
  moves on, and the estimate total still counts the line. A `calculation` text that is not JSON
  is handled the same way. The red card with move and discard is `TODO: [CA-1291]`.
- **CA-644 and CA-647** (local dev environment, core-entity sync streams) have no
  corresponding PR in this repo and weren't independently verified — their deliverables
  live in the backend repo.
- **PR #529** (`watchEstimationById`) is already stacked on top of #405 and will need to be
  accounted for in any plan to land this stack, even though it wasn't part of this ticket's
  original scope.
