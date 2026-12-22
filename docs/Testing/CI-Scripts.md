# CI Scripts and Workflows

This page explains how our local validation script (`scripts/run_check.sh`) and Codemagic workflows (`codemagic.yaml`) work together.

## Purpose

- Keep pull requests healthy by running analysis, linter, tests, coverage checks, mutation checks, and builds.
- Align local checks with CI behavior to reduce surprises during review.

## At a Glance

- Local validation entrypoint: `scripts/run_check.sh`
- CI orchestration: `codemagic.yaml`
- CI trigger from PR comments: `#runcheck` (case-insensitive)
- Toolchain manager: `fvm`
- Primary quality gates:
   - Static analysis
   - Custom lint (`ripplearc_linter`)
   - Unit/widget tests
   - Coverage threshold enforcement
   - Mutation testing
   - Platform builds (Android and iOS where applicable)

## Local Script: `scripts/run_check.sh`

### Why use this script before creating a PR?

Running the script locally helps catch:

- Rebase conflicts with the target branch.
- Analysis and custom lint failures.
- Coverage regressions.
- Test placement issues (tests not discovered by configured paths).
- Build issues that would fail CI.

After pushing, run `--pre` first to quickly check changed files, then run `--all` or `--comp` for full validation before creating PR.

### Supported modes

```bash
./scripts/run_check.sh --pre
./scripts/run_check.sh --comp
./scripts/run_check.sh --all
./scripts/run_check.sh --mutations
./scripts/run_check.sh --all --target main
```

- `--pre`: Fast PR-oriented checks on changed files/tests.
- `--comp`: Full repository checks (analysis, broader tests, builds).
- `--all`: Runs both pre-check and comprehensive check.
- `--mutations`: Runs mutation tests only.
- `--target BRANCH`: Compares and rebases against target branch (default: `main`).

### Typical command choices

- After pushing (quick check on changed files):

```bash
./scripts/run_check.sh --pre --target main
```

- After `--pre` passes, run full validation (use Docker for golden tests):

```bash
./scripts/run_check.sh --all --target main
```

- Mutation-only iteration:

```bash
./scripts/run_check.sh --mutations --target main
```

### What the script does

1. Verifies required tools (`git`, `flutter`, `dart`, and `lcov` when needed).
2. Validates branch and dependency state before quality gates.
3. Runs `fvm flutter pub get`.
4. Rebases against `origin/<target>` to detect conflicts early.
5. Runs analysis:
   - Pre-check: changed Dart files only.
   - Comprehensive: full project (`.`).
6. Runs custom lint rules via `ripplearc_linter` (non-generated changed files).
7. Runs relevant tests and enforces coverage threshold.
8. Runs mutation tests when mutation config XML files changed (or explicitly requested).
9. Builds Android APK; builds iOS debug (macOS only).

### Execution flow (simplified)

1. Parse mode flags (`--pre`, `--comp`, `--all`, `--mutations`).
2. Resolve target branch (`TARGET_BRANCH`, default `main`).
3. Validate local dependencies.
4. Run selected check function(s):
   - `pre_check`
   - `comprehensive_check`
   - `run_mutation_tests`
5. Exit non-zero on first critical failure.

### Rebase check behavior

The script rebases onto `origin/<target_branch>` before analysis to detect conflicts early.

- On conflict: it prints conflicted files (when possible), aborts rebase, and exits with failure.
- On success: proceeds with analysis/test/build gates.

### Custom lint scope

Custom lint runs only on changed Dart files in `lib` and `test`, excluding generated files:

- `lib/generated/`
- `*.g.dart`
- `*.freezed.dart`
- `lib/l10n/generated/`

This keeps pre-checks faster while preserving quality on authored code.

### Coverage behavior

- Default target comes from `ARC_CODE_COVERAGE_TARGET` (script default: `95`).
- Coverage is calculated from `coverage/lcov.info` after filtering generated/localization files.
- Script fails when coverage is below target.

### Mutation testing behavior

- Mutation mode is triggered by running the script with the `--mutations` flag.
- The script looks for changed XML config files under:
   - `test/features/**/mutations/*.xml`
   - `test/libraries/**/mutations/*.xml`
   - `test/app/**/mutations/*.xml`
   - `test/tools/**/mutations/*.xml`
- If no mutation config changed, mutation run is skipped with a success exit.
- If configs changed, the script runs:

```bash
dart run mutation_test <changed-configs> --no-builtin
```

### Build behavior

- Android:
   - Detects product flavors by grepping `productFlavors` in `android/app/build.gradle` and `android/app/flavorizr.gradle` (flutter_flavorizr keeps the block in the latter).
   - When flavors are present: asserts `fishfood`/`dev` via `scripts/ci/assert_flavor_environment.sh` (see below), then builds with `--debug --flavor fishfood`, expects `app-fishfood-debug.apk`.
   - When flavors are absent: builds with no `--flavor` flag at all (CA-620 — passing one fails the build, since there's no flavor for Gradle to select), expects `app-debug.apk`.
   - Verifies expected APK output path based on flavor configuration.

### Flavor/environment assertion (CA-926)

`--flavor` and `--dart-define=ENVIRONMENT=` are two independent build inputs that must agree, or the build ships a binary branded for one environment while pointed at another's backend. `scripts/ci/assert_flavor_environment.sh <flavor> <environment>` fails fast with a specific message on a mismatched pair or an unrecognized flavor/environment value.

The expected pairing (`fishfood`↔`dev`, `dogfood`↔`qa`, `prod`↔`prod`) mirrors the display-alias mapping in `lib/libraries/config/env_constants.dart` (`devAlias`/`qaAlias`/`prodAlias`). That mapping is Dart and cannot be imported into a bash script, so this is a deliberate bash-side mirror — keep both in sync if a flavor or environment is ever added or renamed.

Called from:
- `codemagic.yaml`: `comprehensive-check`, `periodic-check`, and `dogfood-release`, immediately before their `fvm flutter build apk` step.
- `scripts/run_check.sh`'s `comprehensive_check()`, in the flavors-present branch, asserting `fishfood`/`dev` — that build has no `--dart-define=ENVIRONMENT=` of its own and relies on `lib/main.dart`'s default (`devEnv`), so the assertion checks against that default explicitly rather than leaving it unenforced. The flavors-absent branch has nothing to assert (no flavor is built there).
- iOS (Darwin only):
   - Pre-caches iOS artifacts.
   - Runs CocoaPods install (`ios/pod install`).
   - Builds debug app with no code signing.

## Codemagic Workflows (`codemagic.yaml`)

### How Codemagic is triggered

Codemagic is triggered from GitHub by commenting `#runcheck` on a pull request.

- Trigger source: `.github/workflows/run_c_check.yml` (`issue_comment` event).
- Required marker: `#runcheck` in the PR comment body (case-insensitive).
- Examples that work: `#runcheck`, `#RunCheck`, `#RUNCHECK`.

When triggered, the workflow starts these Codemagic pipelines for the PR source branch:

- `pre-check`
- `comprehensive-check`

`#RunCheck` does not start `ios-debug-build`. The Pre-check starts it, and only when an iOS-related file changed (see below).

The Comprehensive Check also runs everything the Pre-check runs (see below), so a separate Pre-check build only repeats machine start-up, analysis and the changed-test run, and starts the iOS build. The Pre-check is skipped when the repository variable `RUNCHECK_SKIP_PRECHECK` is `true`. While it is `true`, the Pre-check does not run, and the Comprehensive Check decides and starts the iOS build (see below). The job summary of the `#RunCheck` run says so. Check it with `gh variable list`. It was `true` when CA-1534 was written. The ruleset "Merge to Main Branch" has no required status checks. The required checks are "Comprehensive Check" (ruleset 4525023) and "Ios Debug Build" (ruleset 4720367), both from the Codemagic app only. Check them with `gh api repos/ripplearc/construculator-app/rules/branches/main`. Switch over in this order:

1. To make the iOS check run again, delete the variable: `gh variable delete RUNCHECK_SKIP_PRECHECK`. `#RunCheck` then starts both pipelines.
2. To skip the Pre-check again, set it: `gh variable set RUNCHECK_SKIP_PRECHECK --body true`. The Comprehensive Check then decides and starts the iOS build instead (see below). Do this only if a required check still covers iOS.

**When the Pre-check is off, the Comprehensive Check does the iOS step.** `trigger_codemagic_builds.sh` sends `IOS_BUILD_IN_COMPREHENSIVE=true` to every build it starts when `RUNCHECK_SKIP_PRECHECK` is `true`, and `false` otherwise. The Comprehensive Check runs the same decision script as the Pre-check (`decide_ios_build.sh`, with the rules from `origin/main`) only when `IOS_BUILD_IN_COMPREHENSIVE` is `true`. Otherwise it writes `skip: the Pre-check decides` and starts nothing, so the two builds never start two Mac builds for one `#RunCheck`. The decision comes before the long steps, and the Mac build starts right after it, in the second step of the Comprehensive Check. The Comprehensive Check does **not** wait for the Mac build: it sets `WAIT_FOR_IOS_BUILD=false`, so `start_ios_build_and_wait.sh` exits 0 at once and leaves the Mac build running. Because it does not wait, `#RunCheck force` after an early failure can reach this step again while the first Mac build still runs. The step passes `CM_COMMIT`, and the script then lists the branch's builds and does not start another `ios-debug-build` for that commit while one is `queued`, `preparing`, `fetching`, `testing`, `building`, `publishing` or `finishing`. The Mac build posts its own `Ios Debug Build` check, which is red if iOS fails, and the ruleset still requires it. A pull request with no iOS-related file gets no `Ios Debug Build` check in this mode either, so the ruleset step in the owner actions below still applies.

The Comprehensive Check imports the same `codemagic_api` group as the Pre-check, so the token is readable by the Comprehensive Check build of any branch. That build already runs the branch's tests and scripts, so this adds no new kind of exposure, but it does add a second workflow that can read the token.

`#RunCheck ios` still forces the decision, but a commit that already has a Comprehensive Check result is not run again, so use `#RunCheck force` to run the Comprehensive Check again for iOS.

The `pre-check` workflow stays in `codemagic.yaml` for manual runs.

The pipelines start independently through `scripts/ci/trigger_codemagic_builds.sh`. A failure in one does not stop the others from starting. If Codemagic rejects a request, or answers without a `buildId`, the workflow run turns red instead of reporting success.

### Starting the iOS build only when an iOS-related file changed

Codemagic has to start a Mac before the first step of `ios-debug-build` can run, even when the step then does nothing. The file check is a git command, so it runs in the Linux `pre-check` workflow, and the Pre-check starts the Mac build only when it is needed.

1. **First step of the Pre-check:** `scripts/ci/decide_ios_build.sh` copies `ios_build_needed.sh` and `ios_build_paths.conf` from `origin/main` into a temporary folder and runs that copy on the checked-out commit. The copy fetches `main`, lists the files the commit changed since it left `main`, including the old name of a renamed file, and compares them with the list. The list covers `ios/`, `pubspec.yaml`, `pubspec.lock`, `pubspec_overrides.yaml`, `.fvmrc`, `codemagic.yaml`, `.github/workflows/run_c_check.yml`, `assets/`, `config/`, `scripts/ci/`, `l10n.yaml`, `build.yaml` and `flutter_launcher_icons-*.yaml`. The step keeps the one-line answer in `$HOME/ios_build_decision.txt`.
2. **Last step of the Pre-check, "Build iOS when needed":** `scripts/ci/build_ios_when_needed.sh` reads that file. Only a line that starts with `skip:` ends the step at once. A missing file, an empty file or any other text builds. Otherwise `scripts/ci/start_ios_build_and_wait.sh` starts `ios-debug-build` on the same branch through the Codemagic API and polls the build every 30 seconds, at most 90 times (45 minutes). The step runs last on purpose: a Pre-check that fails early never starts a Mac build. The Linux Pre-check keeps running (and is billed) while it waits.
3. **The Pre-check passes only if the Mac build finishes.** It fails when the Mac build fails, is canceled, times out or ends in any status the script does not know, when the Codemagic API answers with an error on start or while waiting, and when the build is still running after 90 polls. One failed poll fails the Pre-check at once.
4. **The Mac build is canceled when the script stops while it may still run:** after a polling error, after the last poll, after a status word the script does not know, and on SIGTERM (SIGINT is handled the same way by bash but is not tested), which is what Codemagic is expected to send when the Pre-check is canceled (not verified). This is best effort. A Mac build can still be left running if the Pre-check runner is killed without a signal, if Codemagic does not send one, or if the start request times out after Codemagic accepted it (the script has no build id yet). The `pre-check` workflow has `max_build_duration: 90` (setup and tests, plus the 45-minute wait), so Codemagic ends a stuck Pre-check. With `RUNCHECK_DEDUPE` on, a newer `#RunCheck` also cancels queued and running builds on older commits of the pull request, Mac builds included.

The `ios-debug-build` workflow no longer decides anything. Whoever starts it gets a full build. The Mac build is started by branch, so if a newer commit lands during the Pre-check, the Mac build tests the newer head while the Pre-check judged the older one. The Codemagic status words the wait script reads (`queued`, `preparing`, `fetching`, `testing`, `building`, `publishing`, `finishing` as running, `finished` as success) come from the Codemagic documentation and were not confirmed against a live response. Any other word fails the Pre-check, which is safe but can be a false red. Each poll prints the status, so the first real run shows the words.

- **Rules come from `main`:** the path list and the decision script come from `origin/main`, so a pull request cannot loosen them for its own files. A change to either file only counts after it is merged. What a pull request does control is the glue: `codemagic.yaml`, `decide_ios_build.sh`, `build_ios_when_needed.sh` and `start_ios_build_and_wait.sh` run from the pull request commit, so a hostile branch could edit them to skip the Mac build. The guards are code-owner approval of `codemagic.yaml` and `scripts/ci/` (`.github/CODEOWNERS`, ruleset "Protect Config Files"), which acts only at merge time, after the build on the branch has already run. A Pre-check that skips the Mac build is therefore not proof for a pull request that edits these files.
- **It builds when unsure:** a changed file that the list does not mention, a failed fetch of `main`, a missing or failing script or list on `main`, no common commit with `main`, a failed file listing, a decision other than `skip`, or no changed file at all. The last case is the nightly build, which runs on `main` itself.
- **Force it:** `#RunCheck ios` always builds. `trigger_codemagic_builds.sh` reads the comment and sends `FORCE_IOS_BUILD=true` to the Pre-check. Every other comment sends `false`. Both scripts read the comment words through `comment_has_runcheck_word` in `scripts/ci/runcheck_words.sh`. `plan_runcheck.sh` treats `#RunCheck ios` as a force word for the Pre-check only, so the whole Pre-check (analysis and tests too, not only the iOS build) runs again on a commit that already has a Pre-check result. It never starts a second copy of a Pre-check that is still running. The nightly build starts `ios-debug-build` directly, and that workflow always builds.
- **No variable can turn a build into a skip.** `FORCE_IOS_BUILD` can only force a build. The old `IOS_SKIP_ENABLED` switch and the `BASE_BRANCH` and `IOS_BUILD_PATHS_FILE` overrides are gone, so the decision depends on the git diff and the rules on `main` alone. To go back to always building, revert the change to `codemagic.yaml`.
- **Safety net:** the nightly iOS build on `main` (see below). Code analysis and the tests in the Comprehensive Check still compile the Dart code on every comment. The Android build is now skipped in the same way when no Android-related file changed (see "Skipping the Android build when no Android-related file changed").
- **New top-level paths:** `ios_build_needed_test.sh` fails until every top-level path in the repository is classified in `ios_build_paths.conf`, so a new directory cannot be forgotten.

Only Codemagic posts the `Ios Debug Build` result. No GitHub Actions workflow posts it, so a workflow pushed to a side branch cannot fake it. A pull request with no iOS-related file has no `Ios Debug Build` check at all.

**Owner actions, in this order, all before or on the day the pull request merges:**

1. Create a Codemagic API token with the least role that can start and cancel builds and read them (a bot user's token is better than a personal one). Add it as a secure variable named `CODEMAGIC_API_TOKEN` to a new Codemagic environment group `codemagic_api`. Only the `pre-check` workflow imports that group. The group is imported for the whole Pre-check, so any code the build runs (tests, pub hooks, `codemagic.yaml`) can read the token. Treat it as readable by anyone who can push a branch, and rotate it on a schedule. The Pre-check takes the app id from `CM_PROJECT_ID`, so no second variable is needed. The group must exist before the merge, or the Pre-check build cannot start.
2. Delete the repository variable `RUNCHECK_SKIP_PRECHECK` if it is `true` (see above), so the Pre-check runs on `#RunCheck`.
3. Add `Pre-check` to the required status checks, with Codemagic as its only source. Today it is not required, so a red Pre-check, which now includes the Mac build, does not block a merge.
4. Only then remove "Ios Debug Build" from the required checks. Never set the source of a required check to "Any source". Until this is done, a pull request with no iOS file has no "Ios Debug Build" check and cannot merge, so do steps 2 to 4 on the day of the merge.
5. `IOS_SKIP_ENABLED` is no longer read. Delete it from the Codemagic group where it was set.
6. Tell the authors of open pull requests to rebase on `main` before they rely on the missing "Ios Debug Build" check. Codemagic reads `codemagic.yaml` from the branch it builds, so a branch based on the old `main` has a Pre-check with no iOS steps, and `#RunCheck` no longer starts `ios-debug-build` for it. The ruleset does not require branches to be up to date, so such a pull request can merge with no iOS build.

**The `codemagic_api` group and the branch builds:** every Pre-check build of a branch that contains this change needs the group to exist, including the real runs below.

**Showing it before the merge:** a `#RunCheck` comment runs `run_c_check.yml` from `main` (comment workflows use the default branch), which still starts `ios-debug-build` next to the Pre-check. Use `gh workflow run run_c_check.yml --ref <branch> -f pr_number=<N> -f dry_run=false` instead. The test branches must contain this change, because Codemagic reads `codemagic.yaml` from the branch it builds. Until this change is merged, `origin/main` still holds the old decision script, which skips only when `IOS_SKIP_ENABLED` is `true` in the build's groups. Set it in `ripple_arc` for the skip run, or show that case on the first pull request after the merge.

A change to a workflow file, to `.github/CODEOWNERS`, or to another protected file needs a code owner's approval in a pull request to `main` (ruleset "Protect Config Files"). `.github/CODEOWNERS` covers all of `.github/workflows/` and `scripts/ci/`.

### Skipping the Android build when no Android-related file changed

The owner decided this on 2026-12-22. No test uses the APK, and most pull requests change only Dart code. Skipping the build on those pull requests saves about $10.86 a week of Linux build time. The nightly Android build on `main` still builds every day that `main` changed (see "Nightly Android debug build").

1. **Decision step:** the Comprehensive Check runs `scripts/ci/decide_platform_build.sh android` before the long steps. It copies `android_build_needed.sh` and `android_build_paths.conf` from `origin/main` into a temporary folder and runs that copy on the checked-out commit, the same way as for iOS. The step keeps the one-line answer in `$HOME/android_build_decision.txt`.
2. **"Generate env file" and "Build Android Debug":** both steps read that file. Only a line that starts with `skip: ` ends the step at once, and the step prints the reason in the log. A missing file, an empty file or any other text builds. No other step reads the env file or the flavor manifest, so "Generate env file" is skipped together with the build.

The list covers `android/`, `pubspec.yaml`, `pubspec.lock`, `pubspec_overrides.yaml`, `.fvmrc`, `.fvm/`, `codemagic.yaml`, `.github/workflows/run_c_check.yml`, `.github/workflows/nightly_android_build.yml`, `assets/`, `config/`, `scripts/ci/`, `l10n.yaml`, `build.yaml`, `flutter_launcher_icons-*.yaml`, and the two Dart files that `resolve_build_features.dart` reads: `lib/libraries/config/feature_availability.dart` and `lib/libraries/config/build_features.dart`. Native plugins come from `pubspec.yaml` and `pubspec.lock`, so a plugin change builds. A file the list does not mention builds. When you are not sure, add a path as `android`. A missed build costs more than a spare one.

- **Rules come from `main`:** the same as for iOS. A change to the list or to `android_build_needed.sh` only counts after it is merged. Until this change is merged, `main` has no Android rules, so every pull request builds Android.
- **One decision script for both platforms:** `decide_platform_build.sh <ios|android>` does the work. `decide_ios_build.sh` only calls it with `ios`, so the Pre-check and `codemagic.yaml` keep the old name. An unknown platform answers "run".
- **Force it:** `#RunCheck android` always builds Android. `trigger_codemagic_builds.sh` sends `FORCE_ANDROID_BUILD=true` to every build it starts. Every other comment sends `false`. `plan_runcheck.sh` treats `#RunCheck android` as a force word for the Comprehensive Check only, so the whole Comprehensive Check runs again on a commit that already has a result. It never starts a second copy that is still running. To force both platforms, write `#RunCheck ios #RunCheck android`. `#RunCheck ios android` forces only iOS, because each word must follow its own `#RunCheck`.
- **No variable can turn a build into a skip.** `FORCE_ANDROID_BUILD` can only force a build.
- **New top-level paths:** `android_build_needed_test.sh` fails until every top-level path in the repository is classified in `android_build_paths.conf`.
- **No ruleset change:** the Android build is a step inside the Comprehensive Check, not its own required check. A skipped step still lets the Comprehensive Check pass.

### Not starting a build that already has a result, and cancelling old ones

Writing `#RunCheck` twice on the same commit starts every build twice and gives the same answer. Pushing a fix while an earlier run is still going keeps paying for a run on an outdated commit. `scripts/ci/plan_runcheck.sh` plans both:

- **Skip:** a workflow is not started when Codemagic already has a check run for it on the pull request head commit that is queued, running, passed or failed. A canceled or timed-out run is not a result. The workflow then comments on the pull request, listing each skipped build with its result and link.
- **Force:** `#RunCheck force` starts a workflow again after a finished run, for example after a flaky test or a network error. It never starts a second copy of a build that is still running.
- **Cancel:** queued or running builds on the 10 most recent older commits of the pull request are cancelled (`scripts/ci/cancel_codemagic_builds.sh`). The build on the head commit and builds of other pull requests are never touched.
- **Fails safe:** if GitHub cannot be read, nothing is skipped and nothing is cancelled. A failed cancel or comment never stops the builds from starting.
- **No loops:** comments made by the workflow do not start it again (a comment made with the workflow's `GITHUB_TOKEN` starts no workflow, and comments from bots are ignored as well). Runs for one pull request go one at a time (GitHub keeps one waiting run and replaces an older waiting one with a newer), so two quick comments cannot both pass the check. The group is on the `trigger` job, not on the workflow, so a comment that does not contain `#RunCheck` skips the job and never takes the place of a waiting `#RunCheck`.

It stays off until the repository variable `RUNCHECK_DEDUPE` is `true`. Until then every `#RunCheck` writes "Plan (observation only)" to the job summary with what it would have skipped and cancelled. To switch on: `gh variable set RUNCHECK_DEDUPE --body true`. To go back: `gh variable delete RUNCHECK_DEDUPE`. Nothing in GitHub settings needs to change.

Known gaps:
- A build that failed while Codemagic was fetching the sources counts as a result, so `#RunCheck force` is needed to run it again. The ticket asks for a rerun without the force word. How such a build shows up in the check run has not been seen yet.
- A build that is still waiting for a machine has no check run yet, so the plan cannot see it: a queued build on an older commit is not cancelled, and a queued build on the head commit does not stop a second `#RunCheck` from starting another one. `scripts/ci/list_codemagic_builds.sh` lists the builds of the branch from Codemagic. Whether that list includes queued builds has not been confirmed on a real run. Every `#RunCheck` writes the number of builds and their statuses to the job summary ("Codemagic builds on the branch (observation only)"), or a line saying the list could not be read. The plan does not use it yet. The script reads one page only. A page holds 30 builds, newest first, so a cut list drops the oldest builds. It writes "More builds on later pages: yes" to its notes when Codemagic sends a `nextPageUrl`, and the job summary line then ends with "more builds on later pages, not read".
- Builds on commits that were removed by a force push, or older than the 10 most recent older commits, are not cancelled. The commit list is read once with 100 entries, so a pull request with more than 100 commits is not covered.
- Editing a comment that contains `#RunCheck` runs the workflow again. With the skip on, an unchanged commit starts nothing.

### Testing a trigger change without spending Codemagic minutes

GitHub runs an `issue_comment` workflow from the version on `main`, so a `#RunCheck` comment on a branch never uses that branch's `run_c_check.yml`. To try a branch's version, run it by hand:

```bash
gh workflow run run_c_check.yml --ref <branch> -f pr_number=<PR number> -f dry_run=true
```

With `dry_run=true` the workflow looks up the PR's branch, prints the request it would send for each pipeline, and sends nothing. Use `-f dry_run=false` only when a real build is wanted.

`scripts/ci/trigger_codemagic_builds_test.sh` covers the script itself with a fake `curl`, and runs as part of `./scripts/run_check.sh --pre`.

### How local and CI responsibilities split

**Important**: Codemagic runs are expensive. Always validate locally after pushing before creating a PR.

- Local script: fast, low-cost feedback. After pushing: run `--pre` on changed files, then `--all`/`--comp` for full validation.
- Codemagic: branch/PR enforcement and artifact production. Only triggered after local validation passes.

This approach saves CI resources and provides faster iteration cycles for developers.

### `pre-check` workflow (Linux)

**Use locally via `./scripts/run_check.sh --pre --target main`** after pushing to quickly verify your changed files.

CI mirrors this quick check:

- Installs FVM and project Flutter SDK.
- Runs code analysis on changed files.
- Runs the changed unit/widget tests with coverage through `scripts/ci/run_changed_tests_with_coverage.sh`:
  - A new `lib/` file that no changed test covers fails (CA-658).
  - New files must meet `ARC_CODE_COVERAGE_TARGET`, or `CODE_COVERAGE_MINIMUM` when the last commit message has `#DeltaCoverageLow` or `DCL`. A missing variable fails the step instead of skipping the check.
  - A change with no `lib/` file, for example only `scripts/`, passes (CA-1033).
  - The base is the pull request target. When there is none, as for `#RunCheck`, it is `main`. `#RunCheck` starts builds by branch, so Codemagic gives no pull request target, and the script never compares against an empty branch name. If it cannot find the merge base it fails. It never treats that as "no tests changed".
- Publishes the test report to `coverage/changed/flutter.json`.
- Decides whether an iOS-related file changed (first step) and, when one did, starts the Mac build and waits for it (last step).

The Pre-check also decides whether an iOS-related file changed (first step) and starts and waits for the Mac `ios-debug-build` when one did (last step); see "Starting the iOS build only when an iOS-related file changed". The Comprehensive Check runs the same changed-test step, but not the iOS steps, so skipping the Pre-check with `RUNCHECK_SKIP_PRECHECK` also drops the iOS check.

If this passes, proceed to full validation with `--all` or `--comp`.

### `comprehensive-check` workflow (Linux)

**Run locally via `./scripts/run_check.sh --all --target main`** after `--pre` passes, before creating a PR.

---

## ⚠️ CRITICAL: Always Use Docker for Comprehensive Checks ⚠️

**You MUST run comprehensive checks inside the Docker container.** Do not run `--all` or `--comp` modes directly on your host machine.

**Why?** Golden/screenshot tests depend on exact font rendering and UI consistency. Running outside Docker will generate mismatched golden files that fail in CI (if commited to your pr), wasting time and CI resources.

**How to run:**

```bash
# Start a shell session in the running Docker container
docker exec -it construculator-app-flutter-1 bash

# Then run the comprehensive check
./scripts/run_check.sh --comp
```

**Never skip this step.** If you run comprehensive checks outside Docker, CI will fail with golden test mismatches.

---

CI mirrors this full validation:

- Fails when `scripts/ci/check_flutter_version_pins.sh` finds a Flutter version that differs from `.fvmrc`.
- Fails when the last commit message contains `[skip ci]` or `[ci skip]`.
- Runs full code analysis across the entire project.
- Runs all unit/widget tests with comprehensive coverage validation.
- Runs the changed tests again with coverage (`scripts/ci/run_changed_tests_with_coverage.sh`, same rules as the Pre-check). It writes to `coverage/changed/`, so the full run's `coverage/lcov.info` is not overwritten.
- Runs every `scripts/ci/*_test.sh` and `scripts/perf/*_test.sh` self-test.
- Runs screenshot (golden) tests (if present).
- Runs mutation tests when mutation XML files changed from base.
- Asserts flavor/environment pairing, then builds Android debug APK (`--flavor fishfood`) to verify no build regressions.
- Exports APK, coverage, test report, and mutation report artifacts.

This is the heaviest local check and also the most expensive CI run. Always pass it locally before creating PR, especially for high-impact or release-sensitive changes.

### `periodic-check` workflow (Linux scheduled/base branch checks)

Runs on a schedule against the base branch for ongoing health monitoring:

- Runs full analysis, all tests, screenshots, mutation tests, and Android build.
- Uses discovery of mutation config files and runs all found configs.
- Detects quality drift that may not surface in narrow PR scopes.


### `ios-debug-build` workflow (macOS)

**Run locally via `./scripts/run_check.sh --all --target main`** (iOS build is included in `--all` mode) after pushing and passing `--pre`, before creating a PR.

CI validates iOS builds separately:

- Installs iOS dependencies (`pod install`).
- Pre-caches iOS artifacts and builds the iOS debug app with `--no-codesign --flavor fishfood --dart-define=ENVIRONMENT=dev`.
- Exports iOS debug artifact (`.app`).

The Pre-check starts this workflow when an iOS-related file changed (see "Starting the iOS build only when an iOS-related file changed"). The workflow always builds when it starts.

Building every iOS flavor in CI is tracked separately in CA-934. `--no-codesign`
means no provisioning profile or certificate is selected, so there is nothing to
resolve per flavor here; that applies once a signed iOS workflow exists.

MacOS developers should always verify iOS builds pass locally before creating PR changes.

### `android-debug-build` workflow (Linux)

Builds the fishfood debug APK with the same command as the Comprehensive Check: install FVM, `pub get`, generate the env file, resolve the build features, then `flutter build apk --flavor fishfood --dart-define=ENVIRONMENT=dev --dart-define-from-file=build/generated/flavors/fishfood.json`. It does not decide anything. Whoever starts it gets a full build. Only the nightly Android build starts it. It posts the `Android Debug Build` check.

### Nightly iOS debug build

`.github/workflows/nightly_ios_build.yml` runs at 01:17 UTC every day. It starts the `ios-debug-build` Codemagic workflow on `main` only when the tip of `main` has no `Ios Debug Build` result yet, so a day with no merge costs nothing.

- The decision lives in `scripts/ci/main_needs_ios_build.sh`. It reads the check runs on the tip of `main`. Codemagic reports through GitHub check runs from the `codemagic-ci-cd` app, not through commit statuses.
- A queued, running, successful or failed run from Codemagic counts as a result. A canceled or timed-out run does not, and neither does a check run with the same name from another app.
- If GitHub cannot be read, the answer is "build". A lookup problem can cost one build, but it never hides a broken `main`.
- A failing nightly build reports through the normal Codemagic failure message to `#build-notifications`.
- If Codemagic does not start the build (for example, an expired API token), only the GitHub run turns red. GitHub emails the person who last changed the cron line. Check the Actions tab after a token change.
- Run it by hand with `gh workflow run nightly_ios_build.yml -f dry_run=false` (`dry_run` defaults to `true` for manual runs and prints the request without sending it).

### Nightly Android debug build

`.github/workflows/nightly_android_build.yml` runs at 01:47 UTC every day. It works like the nightly iOS build. It starts the `android-debug-build` Codemagic workflow on `main` only when the tip of `main` has no `Android Debug Build` result yet.

- The decision lives in `scripts/ci/main_needs_android_build.sh`. It has the same rules as `main_needs_ios_build.sh`, with the check name `Android Debug Build`. Codemagic names the check after the workflow's `name:` in `codemagic.yaml`.
- If GitHub cannot be read, the answer is "build".
- A failing nightly build reports through the normal Codemagic failure message to `#build-notifications`.
- Run it by hand with `gh workflow run nightly_android_build.yml -f dry_run=false`.

## Environment and Configuration

### Toolchain

- Flutter: the version in `.fvmrc`, installed by FVM. `codemagic.yaml` pins no Flutter version of its own, and `scripts/ci/check_flutter_version_pins.sh` fails the Comprehensive Check (and `./scripts/run_check.sh --pre`, with its test) if it, or a `flutter-version:` in a GitHub workflow, differs from `.fvmrc`.
- FVM is the standard entrypoint for local and CI commands.

### Required tools (local)

- `git`
- `flutter`
- `dart`
- `lcov` (required for `--pre`, `--comp` and `--mutations`)
- `bc` (used for coverage arithmetic in script logic)

If any required tool is missing, the script fails fast.

### Environment-Specific Configuration

The CI builds use environment-specific configuration files generated from Codemagic environment groups. This allows different builds (dev, qa, prod) to use different API endpoints, api keys, and service configurations without hardcoding secrets.

**How it works:**

1. **Environment groups in Codemagic UI** store variables like `SENTRY_DSN`, `API_URL`, `SUPABASE_URL`, etc.
2. **Pre-build script** (`scripts/ci/generate_env_file.sh`) reads these variables and generates the appropriate `.env` file.
3. **Build command** passes `--dart-define=ENVIRONMENT=xxx` to select which config the app loads at runtime.

**Environment groups:**

- `construculator_dev` → generates `assets/env/.env.dev` (used by fishfood builds)
- `construculator_qa` → generates `assets/env/.env.qa` (used by dogfood builds)
- `construculator_prod` → generates `assets/env/.env.prod` (production builds)

**Workflow mapping:**

- `comprehensive-check`, `periodic-check`, `ios-debug-build`, `android-debug-build` → use `construculator_dev`
- `pre-check` → uses `ripple_arc` and `codemagic_api`, which holds `CODEMAGIC_API_TOKEN` for the iOS build it starts
- `dogfood-release` → uses `construculator_qa`

**Adding new environment variables:**

1. Update `scripts/ci/generate_env_file.sh` to read and write the new variable to the `.env` file.
2. Add the variable to each environment group in Codemagic UI:
   - Navigate to: Codemagic → construculator-app → Environment variables → Select group
   - Select the environment group (`construculator_dev`, `construculator_qa`, or `construculator_prod`)
   - Enter variable name (matches script expectations: `SENTRY_DSN`, `API_URL`, etc.)
   - Enter value (environment-specific)
   - Mark as "Secure" if it contains secrets (API keys, tokens, DSNs)
   - Save


Example variables in `construculator_dev`:

```
ENVIRONMENT=dev
SENTRY_DSN=           (empty - Sentry disabled in dev)
API_URL=http://localhost:8000/api
SUPABASE_URL=http://localhost:24321
DEBUG_MODE=true
ANALYTICS_ENABLED=true
POSTHOG_API_KEY=...   (dev only for now)
POSTHOG_HOST=...      (dev only for now)
```

Example variables in `construculator_qa`:

```
ENVIRONMENT=qa
SENTRY_DSN=https://...@sentry.io/...
API_URL=https://qa-api.construculator.com/api
SUPABASE_URL=https://qa-project.supabase.co
DEBUG_MODE=false
ANALYTICS_ENABLED=false
POSTHOG_API_KEY=      (empty - PostHog is dev-only for now)
POSTHOG_HOST=         (empty - PostHog is dev-only for now)
```

`ANALYTICS_ENABLED` is the single kill switch for analytics — it currently gates PostHog and is reused rather than adding a parallel `POSTHOG_ENABLED` flag. `POSTHOG_DEBUG` follows `DEBUG_MODE` per environment (`true` in dev, `false` in qa/prod) and doesn't need to be set explicitly in Codemagic; the script defaults it per `ENVIRONMENT`.

`KEPT_DATA_DAYS` is optional. It sets how many days kept data may stay on the phone after a sign-out. When the variable is unset or empty the script writes an empty value and the app uses 30 days. A value that is not a whole number from 1 to 3650 also means 30.

### Common environment variables

- `ARC_CODE_COVERAGE_TARGET`: standard required coverage.
- `CODE_COVERAGE_MINIMUM`: fallback target used in specific commit-message scenarios (`#DeltaCoverageLow` or `DCL` in CI).
- `TARGET_BRANCH`: local script compare/rebase target (default `main`).
- `BASE_BRANCH`, `CM_PULL_REQUEST_DEST`: CI branch context.
- `FORCE_FAIL`: optional CI hard fail switch in selected workflows.

### Variable precedence notes

- Local `run_check.sh` uses shell environment values when provided.
- If not set, script-level defaults apply (for example `TARGET_BRANCH=main`).
- CI values are injected by Codemagic runtime and workflow groups.

### Caching

Codemagic caches key paths to speed builds:

- `.fvm/`
- Pub cache(s)
- Gradle cache
- `ios/Pods` (where applicable)

Caching improves run time but can hide stale-state problems. If behavior looks inconsistent:

**Local cache management:**
- Clear Flutter pub cache: `fvm flutter pub cache repair`
- Clean project build artifacts: `fvm flutter clean`
- Clear Gradle cache (Android): `rm -rf ~/.gradle/caches`
- Clean pods (iOS): `cd ios && rm -rf Pods Podfile.lock && pod install && cd ..`

**CI cache management:**
- Codemagic caches are managed automatically per workflow run
- Caches persist between builds to speed up dependency installation
- If CI shows stale behavior, you can trigger a clean build by clearing the cache through Codemagic UI or asking a team admin

Always verify Flutter version alignment through FVM (`fvm flutter --version`) to ensure local and CI environments match.

## Platform Considerations

- Local script iOS build runs only on macOS (`uname == Darwin`).
- Linux workflows use package managers like `apt-get` (and in one workflow `brew`) for `lcov` installation.
- iOS build/pod steps require macOS runners (`ios-debug-build`).
- Android build targets `fishfood` flavor in both local comprehensive checks and CI (when product flavors are configured); flavor and `ENVIRONMENT` are asserted to agree before each build (CA-926).
- **Golden/screenshot tests**: Run comprehensive checks inside Docker container to ensure golden files match CI environment exactly. Font rendering and UI differences between host systems can cause false mismatches.

## Test Discovery Paths (Important)

These paths are assumed by script and workflow logic. Tests outside these patterns may not run:

- `test/features/**/units/*.dart`
- `test/features/**/widgets/*.dart`
- `test/features/**/screenshots/*.dart`
- `test/features/**/mutations/*.xml`
- `test/libraries/**/units/*.dart`
- `test/libraries/**/widgets/*.dart`
- `test/libraries/**/mutations/*.xml`
- `test/app/**/units/*.dart`
- `test/app/**/widgets/*.dart`
- `test/tools/**/units/*.dart`
- `test/tools/**/widgets/*.dart`

When adding new test suites, keep naming and placement consistent with existing conventions.

`test/tools/**` holds tests for repository tooling that ships outside `lib/` —
for example the performance report builder under `scripts/perf/`. Tooling tests
live here rather than under `test/libraries/**` so they are not mistaken for
tests of shipped application code.

Performance journeys under `integration_test/` are deliberately **not** covered
by these paths. They need a device and are run by the weekly performance
harness, not by the per-PR unit test steps.

## Failure Modes and Troubleshooting

### 1) Rebase conflict during checks

Symptoms:

- Script fails after rebase step.
- Conflict file list is printed.

Actions:

1. Rebase manually onto target branch.
2. Resolve conflicts and run local tests for touched areas.
3. Re-run `./scripts/run_check.sh --pre  `.

### 2) Coverage below threshold

Symptoms:

- Coverage percent printed below `ARC_CODE_COVERAGE_TARGET`.

Actions:

1. Add/expand unit or widget tests for changed logic paths.
2. Confirm test files are under supported discovery paths.
3. Re-run coverage-producing command.

### 3) Missing coverage file

Symptoms:

- `coverage/lcov.info` missing or empty.

Actions:

1. Ensure tests actually executed.
2. Check for early test aborts.
3. Re-run with clean state and verify `fvm flutter test ... --coverage` output.

### 4) iOS build fails locally

Symptoms:

- Pod resolution/build failure on macOS.

Actions:

1. Run `fvm flutter precache --ios`.
2. Run `cd ios && pod install && cd ..`.
3. Re-run iOS debug build command.

### 5) Mutation tests unexpectedly skipped

Symptoms:

- Mutation step reports no changed mutation configs.

Actions:

1. Confirm XML files are under supported mutation directories.
2. Ensure branch diff includes those files.
3. Use explicit `--mutations` mode if validating mutation scope intentionally.

## Practical Guidance for Team Members

### Cost-Aware Development

Each CI run is expensive. Respect that cost by validating locally after pushing.

**Step 1: After pushing (quick check on changed files)**:

```bash
# Fast check on your changes only
./scripts/run_check.sh --pre --target main
```

**Step 2: If `--pre` passes, run full validation**:

```bash
# Full codebase validation (use Docker for golden test consistency)
docker exec -it construculator-app-flutter-1 bash
./scripts/run_check.sh --all --target main
```

**Step 3: After both pass, create PR**

- If `--all` or `--comp` passes locally, the CI run should also pass.
- Only create PR after full validation passes locally.

**If CI still fails after local success**:

- It likely means either a timing issue, a stale cache, or an environment difference.
- Verify file placement matches supported test paths.
- If the failure is reproducible locally, debug and fix locally.
- If failure appears CI-specific, report it and run a retry:
