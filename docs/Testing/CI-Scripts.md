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
- Test naming issues (a test file whose name does not end in `_test.dart` does not run).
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
6. Runs custom lint rules via `ripplearc_linter`:
   - Both checks: non-generated changed files. This linter does not find every problem (see "Custom lint scope").
   - Comprehensive: also the full project. Only new problems fail.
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

Custom lint runs in two places. The first one runs only on changed Dart files in `lib` and `test`, excluding generated files:

- `lib/generated/`
- `*.g.dart`
- `*.freezed.dart`
- `lib/l10n/generated/`

This keeps pre-checks faster while preserving quality on authored code. It uses `ripplearc_linter:standalone_checker`, which misses problems that `custom_lint` finds: on the files with the 77 known problems of 2026-12-29, it found 1 of them.

The second one, `scripts/ci/custom_lint_check.py`, is part of the comprehensive check. It runs `custom_lint` on the whole app and fails only on problems that are not in `scripts/ci/custom_lint_baseline.tsv`.

The pre-check does not run the second one. So it does not report `feature_module_isolation` and `forbid_modular_get_outside_module`. The comprehensive check does.

- A known problem is matched by rule, file and the text of its line. It stays known when it moves to another line. It counts as new when the line itself changes or the file is renamed.
- When you correct a known problem, remove its line from the baseline. The check fails and names the line until you do, so that the problem cannot come back unseen.
- To write the whole baseline again, run `python3 scripts/ci/custom_lint_check.py --update` and read the diff. Do not use this to hide a new problem.
- Files that git ignores, and other checkouts inside this one (for example worktrees), do not count.
- The check fails when `custom_lint` crashes, does not finish in 15 minutes, gives no readable result, or finds nothing although the baseline has entries.

`flutter analyze` runs without the `custom_lint` plugin (`scripts/ci/flutter_analyze.sh`). It does not wait for the results of the plugin, so the same commit could pass or fail. The script takes the plugin out of `analysis_options.yaml` while the analysis runs, and then puts the file back. If the script is killed in the middle, the next run puts the entry back and keeps your other changes. Only one analysis can run at a time in a folder. Do not run it together with `custom_lint_check.py` in the same folder: that check then stops and asks for a new run. The entry must stay in the repository: the editor uses it, and `custom_lint` checks nothing without it.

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
- If configs changed, the script runs `scripts/ci/run_mutation_tests.sh <merge-base>`. The Comprehensive Check on Codemagic runs the same script.
- Only the rules that the branch added or changed run. The script compares each XML with the same file on the base, rule by rule (tag, attributes and `<mutation>` children). Comments and layout do not count.
- It writes a smaller XML under `build/mutation-plan/` with the same `<files>` and `<commands>`, and only the new or changed rules. Then it runs `dart run mutation_test <xml files> --no-builtin`.
- The log says how many rules run and how many are skipped, for each XML.
- A new XML runs in full.
- A source file that is new in `<files>` runs with every rule (`*.new-files.xml`).
- The whole XML runs when anything outside `<rules>` and `<files>` changed (commands, exclude, threshold, directories), or when the XML cannot be read. This is the safe default.
- The whole XML also runs when its layout is unusual: more than one `<rules>` or `<files>`, a nested one, or an unknown element inside them. `mutation_test` reads these elements at any depth.
- The threshold applies to the new and changed rules only, not to the whole XML. So a new rule must reach the threshold on its own. A rule whose mutant no test can kill should be removed or fixed, not added.
- The log warns when `mutation_test` finds 0 mutations. Then the rules that ran match no code.
- `./scripts/run_check.sh --mutations` fails when the mutation run fails. It uses `MUTATION_DART` if set, else `fvm dart` when fvm is installed, else `dart`.
- A removed rule runs nothing.
- When the branch changes a source file that an XML lists, but not the XML, nothing runs on the PR. The log lists these XML files.
- A PR runs only the rules it added or changed. The full mutation run of main runs every Friday night on a team Mac, outside Codemagic. A change to app code with no rule change is checked only by that Friday run.
- `mutation_test` 1.8.0 has no option to pick rules or ids. It only has `<lines>` inside a `<file>`. So the script builds the smaller XML itself.
- To run whole files by hand: `dart run mutation_test <xml files> --no-builtin`.
- Set `MUTATION_DRY_RUN=true` to print the plan without running `mutation_test`.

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
- `#RunCheck --avis` starts nothing on Codemagic. It asks for a run on our own build machine, which saves budget. The number of spaces does not matter. The merge needs the check from this run, "Avis: Comprehensive Check". The "Comprehensive Check" of a normal `#RunCheck` does not count for the merge. When a comment has `--avis` anywhere, Codemagic does not start.

When triggered, the workflow starts these Codemagic pipelines for the PR source branch:

- `pre-check`
- `comprehensive-check`

`#RunCheck` also starts `ios-debug-build`, but only when the pull request changes an iOS-related file (see "Deciding on the iOS build in GitHub" below). No Codemagic build starts, waits for or reads the result of another one, so one build slot is enough.

The Comprehensive Check also runs everything the Pre-check runs (see below), so a separate Pre-check build only repeats machine start-up, analysis and the changed-test run. The Pre-check is skipped when the repository variable `RUNCHECK_SKIP_PRECHECK` is `true`. Check it with `gh variable list`. The job summary of the `#RunCheck` run says which builds were started. The ruleset "Merge to Main Branch" has no required status checks. The only required check today is "Comprehensive Check" (ruleset 4525023). Check them with `gh api repos/ripplearc/construculator-app/rules/branches/main`. To change the variable:

1. To run the Pre-check on `#RunCheck` again, delete it: `gh variable delete RUNCHECK_SKIP_PRECHECK`.
2. To skip the Pre-check again, set it: `gh variable set RUNCHECK_SKIP_PRECHECK --body true`.

`#RunCheck ios` makes the decision "run" whatever the pull request changes. A Mac build that already has a result on the commit is not started again, so use `#RunCheck force` to run it again.

The `pre-check` workflow stays in `codemagic.yaml` for manual runs.

The pipelines start independently through `scripts/ci/trigger_codemagic_builds.sh`. A failure in one does not stop the others from starting. If Codemagic rejects a request, or answers without a `buildId`, the workflow run turns red instead of reporting success.

### Deciding on the iOS build in GitHub

Codemagic has to start a Mac before the first step of `ios-debug-build` can run, even when the step then does nothing, and Codemagic runs one build at a time on this account. A build that waits for another build would block the slot it waits for, so the `#RunCheck` workflow (`run_c_check.yml`) decides, and no Codemagic build does.

1. **Decide:** `scripts/ci/decide_build_for_pr.sh ios` reads the names of the changed files from `GET /repos/{repo}/pulls/{number}/files`, including the old name of a renamed file, and gives them to `scripts/ci/build_needed.sh ios`. No code of the pull request is checked out or run. The workflow runs from `main` for a comment, so the rules (`build_needed.sh` and `ios_build_paths.conf`) are the ones on `main`, and a pull request cannot loosen them for its own files. The answer is one line, `run: <reason>` or `skip: <reason>`. It is `run` when a file matches an `ios` line, when a file is not listed, when the list is empty, when the comment says `#RunCheck ios`, when the list cannot be read or GitHub cuts it off at 3000 files, when the stack of a pull request that targets another branch has 300 or more changed files, and when the head commit changed after the workflow read it (checked when the pull request is first read and again just before the answer). A pull request that targets a branch other than `main` (a stacked pull request) is measured with `GET /repos/{repo}/compare/main...{head}` instead, because its own file list leaves out the branches below it. The compare call lists at most 300 files. The list covers `ios/`, `pubspec.yaml`, `pubspec.lock`, `pubspec_overrides.yaml`, `.fvmrc`, `codemagic.yaml`, `.github/workflows/run_c_check.yml`, `assets/`, `config/`, `scripts/ci/`, `l10n.yaml`, `build.yaml` and `flutter_launcher_icons-*.yaml`.
2. **Run:** the workflow starts `ios-debug-build` first, then `pre-check` and `comprehensive-check`, and does not wait for any of them. `plan_runcheck.sh` does not start the Mac build again while one is queued or running on the commit, or after it has passed or failed, unless the comment says `#RunCheck force`. Codemagic posts the check "Ios Debug Build". It is red when the iOS build fails, and the required check then blocks the merge.
3. **Skip:** the workflow posts a commit status named "Ios Debug Build" with the state success (`scripts/ci/post_ios_skip_status.sh`, `POST /repos/{repo}/statuses/{sha}`), so the required check has a result and no Mac build costs anything. It posts nothing for any other answer, so a "run" decision leaves the Codemagic check alone to gate the merge. If an earlier "skip" status is already on the commit (for example `#RunCheck ios` on a commit that was skipped), the commit has both the status and the Codemagic check with this name, and GitHub needs both to pass.

Neither Codemagic workflow decides anything. `codemagic.yaml` has no iOS step in the Pre-check or the Comprehensive Check, and neither imports the `codemagic_api` group, so the Codemagic token is no longer readable by the builds of a branch. The workflow needs the `statuses: write` permission, which `run_c_check.yml` sets.

**Rollout:** do not delete the `codemagic_api` group in Codemagic until open pull requests are rebased on `main`. After the merge, rebase open pull requests on `main`. The group is a Codemagic group, and this change only removes it from `codemagic.yaml`. Codemagic reads `codemagic.yaml` from the branch it builds. On a branch based on the old `main`, the Comprehensive Check still runs `decide_ios_build.sh`, which copies `ios_build_needed.sh` from `main`. That file is now `build_needed.sh`, so the old step cannot read it, answers `run` and starts a Mac build. If the group is deleted first, those old Comprehensive Check builds cannot start at all.

- **Who can post "Ios Debug Build":** the required check needs the source "Any source" once it is added (owner action below), because a commit status is not a Codemagic check run. Anyone with write access to the repository can post a status with that name. They can already push code, and `scripts/ci/` and the workflows need code-owner approval (`.github/CODEOWNERS`, ruleset "Protect Config Files") before they merge.
- **Manual runs:** `workflow_dispatch` uses the files of the branch it is started on, not those on `main`, so use it only on a branch you trust.
- **A run before the merge:** a `#RunCheck` comment runs `run_c_check.yml` from `main`, so a change to the workflow is shown with `gh workflow run run_c_check.yml --ref <branch> -f pr_number=<N> -f dry_run=false`. Codemagic reads `codemagic.yaml` from the branch it builds.
- **Safety net:** the nightly iOS build on `main` (see below). Code analysis and the tests in the Comprehensive Check still compile the Dart code on every comment.
- **New top-level paths:** `build_needed_test.sh` fails until every top-level path in the repository is classified in `ios_build_paths.conf` and in `android_build_paths.conf`, so a new directory cannot be forgotten.

**Owner action, after the merge:** "Ios Debug Build" is not a required check today, so a red Mac build does not block a merge yet. Add it to the required checks with the source "Any source". A Codemagic-only source does not count the status that the workflow posts, so a pull request with no iOS file could never merge. Delete the Codemagic variable `IOS_SKIP_ENABLED` if it is still set, because nothing reads it.

A change to a workflow file, to `.github/CODEOWNERS`, or to another protected file needs a code owner's approval in a pull request to `main` (ruleset "Protect Config Files"). `.github/CODEOWNERS` covers all of `.github/workflows/` and `scripts/ci/`.

### Deciding on the Android build in GitHub

The owner decided this on 2026-12-22. No test uses the APK. Most pull requests change only Dart code. Building the APK on those pull requests cost about $9.73 a week of Linux build time. The nightly Android build on `main` still builds every day that `main` changed (see "Nightly Android debug build").

The Android build is a step inside the Comprehensive Check. It is not its own Codemagic build. So GitHub decides, and the Comprehensive Check reads the answer from one variable.

1. **Decide:** the `#RunCheck` workflow runs `scripts/ci/decide_build_for_pr.sh android`. This is the same script as for iOS, with the list `android_build_paths.conf`. All the iOS rules above apply: the names come from the GitHub API, the rules come from `main`, a stacked pull request is compared with `main`, and anything unclear answers `run`.
2. **Pass the answer:** only a `skip: ` answer makes `trigger_codemagic_builds.sh` send `ANDROID_BUILD_NEEDED=false` to Codemagic. Every other answer, an empty answer, or no variable at all sends `true`. It also sends `ANDROID_DECIDED_SHA`, the commit the answer is for. Without that commit it sends `true`.
3. **Build or skip:** in the Comprehensive Check, "Generate env file" and "Build Android Debug" first run `scripts/ci/android_build_step_should_skip.sh`. The steps end at once only when `ANDROID_BUILD_NEEDED` is exactly `false` and `CM_COMMIT` (the commit Codemagic builds) is exactly `ANDROID_DECIDED_SHA`. Every other case builds, and the log says why. No other step reads the env file or the flavor manifest. So a Comprehensive Check started by hand in Codemagic, or from a branch based on an older `main`, still builds.
4. **A push after the decision:** Codemagic is started by branch name, so it builds the newest commit of the branch. If a commit is pushed after GitHub decided, `CM_COMMIT` differs from `ANDROID_DECIDED_SHA`, and the Android build runs.

The list covers `android/`, `pubspec.yaml`, `pubspec.lock`, `pubspec_overrides.yaml`, `.fvmrc`, `.fvm/`, `codemagic.yaml`, `.github/workflows/run_c_check.yml`, `.github/workflows/nightly_android_build.yml`, `assets/`, `config/`, `scripts/ci/` (but not its files that only check the code or run tests, such as `custom_lint_baseline.tsv` and `*_test.sh`), `l10n.yaml`, `build.yaml`, `flutter_launcher_icons-*.yaml`, and the two Dart files that `resolve_build_features.dart` reads: `lib/libraries/config/feature_availability.dart` and `lib/libraries/config/build_features.dart`. Native plugins come from `pubspec.yaml` and `pubspec.lock`, so a plugin change builds. A file the list does not mention builds. When you are not sure, add a path as `android`. A missed build costs more than a spare one.

- **Force it:** `#RunCheck android` always builds Android. `plan_runcheck.sh` also starts a finished Comprehensive Check again for this word, because the finished one may have skipped the build. It never starts a second copy of a running one. To force both platforms, write `#RunCheck ios #RunCheck android`. `#RunCheck ios android` forces only iOS, because each word must follow its own `#RunCheck`.
- **Force does not build Android:** `#RunCheck force` starts the Comprehensive Check again, but it still skips the Android build when no Android-related file changed. Write `#RunCheck android` to build it.
- **No ruleset change:** the Comprehensive Check still posts one check. A skipped step lets it pass. No new status is posted for Android.
- **Where to read the reason:** the job summary of the GitHub run for the `#RunCheck` comment has a line "Android build in the Comprehensive Check". The Codemagic log says whether the build was skipped, and for which commit.
- **Tests:** `android_build_step_should_skip_test.sh` tests the script. It also checks that both Codemagic steps call it and stop only when it says skip, and that `run_c_check.yml` sends `false` only on a `skip: ` answer.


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

Neither the Pre-check nor the Comprehensive Check does anything for iOS. The `#RunCheck` workflow decides and starts the Mac build (see "Deciding on the iOS build in GitHub").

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
- Runs every test outside the `screenshots/` folders with comprehensive coverage validation.
- Runs the changed tests again with coverage (`scripts/ci/run_changed_tests_with_coverage.sh`, same rules as the Pre-check). It writes to `coverage/changed/`, so the full run's `coverage/lcov.info` is not overwritten.
- Runs every `scripts/ci/*_test.sh` and `scripts/perf/*_test.sh` self-test.
- Runs every test in a `screenshots/` folder (golden tests).
- Runs mutation tests when mutation XML files changed from base. Only the added or changed rules run (see "Mutation testing behavior").
- Asserts flavor/environment pairing, then builds Android debug APK (`--flavor fishfood`) to verify no build regressions. It skips these two steps when GitHub sends `ANDROID_BUILD_NEEDED=false` for the commit it builds (see "Deciding on the Android build in GitHub").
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

The `#RunCheck` workflow starts this workflow when an iOS-related file changed (see "Deciding on the iOS build in GitHub"). The workflow always builds when it starts.

Building every iOS flavor in CI is tracked separately in CA-934. `--no-codesign`
means no provisioning profile or certificate is selected, so there is nothing to
resolve per flavor here; that applies once a signed iOS workflow exists.

MacOS developers should always verify iOS builds pass locally before creating PR changes.

### `android-debug-build` workflow (Linux)

Builds the fishfood debug APK with the same command as the Comprehensive Check. It does not read `ANDROID_BUILD_NEEDED` and always builds. Only the nightly Android build starts it. It posts the `Android Debug Build` check.

### Nightly iOS debug build

`.github/workflows/nightly_ios_build.yml` runs at 01:17 UTC every day. It starts the `ios-debug-build` Codemagic workflow on `main` only when the tip of `main` has no `Ios Debug Build` result yet, so a day with no merge costs nothing.

- The decision lives in `scripts/ci/main_needs_build.sh ios`. It reads the check runs on the tip of `main`. Codemagic reports through GitHub check runs from the `codemagic-ci-cd` app, not through commit statuses.
- A queued, running, successful or failed run from Codemagic counts as a result. A canceled or timed-out run does not, and neither does a check run with the same name from another app.
- If GitHub cannot be read, the answer is "build". A lookup problem can cost one build, but it never hides a broken `main`.
- A failing nightly build reports through the normal Codemagic failure message to `#build-notifications`.
- If Codemagic does not start the build (for example, an expired API token), only the GitHub run turns red. GitHub emails the person who last changed the cron line. Check the Actions tab after a token change.
- Run it by hand with `gh workflow run nightly_ios_build.yml -f dry_run=false` (`dry_run` defaults to `true` for manual runs and prints the request without sending it).

### Nightly Android debug build

`.github/workflows/nightly_android_build.yml` runs at 01:47 UTC every day. It works like the nightly iOS build. It starts the `android-debug-build` Codemagic workflow on `main` only when the tip of `main` has no `Android Debug Build` result yet.

- The decision is `scripts/ci/main_needs_build.sh android`. It uses the same rules as for iOS, with the check name `Android Debug Build`. Codemagic names the check after the workflow's `name:` in `codemagic.yaml`.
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
- `pre-check` → uses `ripple_arc`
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

`scripts/ci/list_test_files.sh` decides which test files run. The CI steps in `codemagic.yaml`, `scripts/ci/run_changed_tests_with_coverage.sh` and `scripts/run_check.sh` all use it:

- **Unit test step** (`unit`): every `test/**/*_test.dart` file that is not in a `screenshots/` folder.
- **Screenshot test step** (`screenshot`): every `test/**/*_test.dart` file in a `screenshots/` folder.

No other folder name matters, so a test in a new folder runs too. A step fails when its list is empty. A Dart file whose name does not end in `_test.dart` is a helper and does not run.

Mutation configs have their own search, see "Mutation testing behavior".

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
2. Confirm the test files are under `test/` and end in `_test.dart` (see "Test Discovery Paths").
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
- Verify that the test file is under `test/` and ends in `_test.dart`.
- If the failure is reproducible locally, debug and fix locally.
- If failure appears CI-specific, report it and run a retry:
