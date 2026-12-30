# Construculator App

> A construction cost estimation and collaboration platform built with Flutter and Supabase

**Version:** 1.0.0+1
**Flutter:** 3.44.4 (via FVM)
**Platform:** iOS & Android

---

## Table of Contents

- [Overview](#overview)
- [Architecture](#architecture)
- [Prerequisites](#prerequisites)
- [Backend Setup](#backend-setup)
- [Frontend Setup (Flutter)](#frontend-setup-flutter)
- [Testing](#testing)
- [Scripts & Automation](#scripts--automation)
- [CI/CD](#cicd)
- [Trend Dashboard Host](#trend-dashboard-host)
- [Troubleshooting](#troubleshooting)

---

## Overview

Construculator is a mobile application designed for construction professionals to:
- Create quick cost estimates (materials, labor, equipment)
- Collaborate with team members on cost estimation
- Track calculations and project data
- Export estimates to cloud storage (Google Drive, OneDrive, Dropbox)

### Tech Stack

- **Flutter 3.44.4** (managed via FVM)
- **Supabase** - Backend as a Service (PostgreSQL + Auth + API)
- **BLoC Pattern** - State management with flutter_bloc
- **Clean Architecture** - Feature-based modules with clear layer separation
- **flutter_modular** - Dependency Injection and Routing


## Architecture

**Design Documentation:** [RippleArc Engineering Best Practice](https://docs.google.com/document/d/1gJKQ_9kEZaQfbFBDHxrS7zQct9ubsc37EcdqPpsXURk/edit?tab=t.cftu3k9in6u#heading=h.sxep7l3m4lxv)

**Wiki Documentation:** [construculator-app Wiki](https://github.com/ripplearc/construculator-app/wiki)

### Project Structure

```
lib/
├── app/                    # Application bootstrap & module setup
├── features/               # Feature modules (auth, dashboard, estimation)
│   ├── {feature}/
│   │   ├── domain/        # Business logic & use cases
│   │   ├── data/          # Data sources, repositories, models
│   │   ├── presentation/  # BLoC, pages, widgets
│   │   └── testing/       # Test doubles (fakes, no mocks)
└── libraries/             # Shared infrastructure
    ├── auth/             # Authentication management
    ├── config/           # Environment configuration
    ├── router/           # Navigation
    ├── supabase/         # Supabase client wrapper
    └── ...               # Other shared utilities
```

### Architecture Patterns

**Clean Architecture + BLoC:**
```
Presentation (BLoC, Widgets)
        ↓
Domain (Use Cases, Entities)
        ↓
Data (Repositories, Data Sources)
        ↓
External (Supabase, Storage)
```

**Key Principles:**
- [Feature-based modules with clear boundaries](https://docs.google.com/document/d/1gJKQ_9kEZaQfbFBDHxrS7zQct9ubsc37EcdqPpsXURk/edit?tab=t.cftu3k9in6u#heading=h.n6s05wrc5vaw)
- [BLoC for state management](https://docs.google.com/document/d/1gJKQ_9kEZaQfbFBDHxrS7zQct9ubsc37EcdqPpsXURk/edit?tab=t.twe1ifcyor7p) (flutter_bloc 9.1.0)
- [Use Case pattern for business operations](https://docs.google.com/document/d/1gJKQ_9kEZaQfbFBDHxrS7zQct9ubsc37EcdqPpsXURk/edit?tab=t.avq0hrlnmvs5#bookmark=id.9zm4c91a7nf1)
- [Repository pattern for data abstraction](https://docs.google.com/document/d/1gJKQ_9kEZaQfbFBDHxrS7zQct9ubsc37EcdqPpsXURk/edit?tab=t.avq0hrlnmvs5#bookmark=id.9zv9ppub7lzj)
- [Test Double pattern](https://docs.google.com/document/d/1gJKQ_9kEZaQfbFBDHxrS7zQct9ubsc37EcdqPpsXURk/edit?tab=t.781ppv45x6si) (real implementations, fake externals only - no mocks)

---

## Prerequisites

Before starting, ensure you have the following installed:

| Tool | Purpose | Installation |
|------|---------|--------------|
| **Docker** | Runs Supabase local services | [Get Docker](https://docs.docker.com/get-docker/) |
| **FVM** | Flutter Version Manager | `dart pub global activate fvm` |
| **Flutter 3.44.4** | Via FVM | `fvm install 3.44.4` |

---

## Backend Setup

Before running the application, you must set up the local backend services:

1.  **Clone the Backend Repository:**
    ```bash
    git clone https://github.com/ripplearc/construculator-backend
    ```
2.  **Start the Services:** Follow the instructions in the [construculator-backend README](https://github.com/ripplearc/construculator-backend) to run the server locally using Docker.
3.  **Verify Services:** Ensure Supabase and the API are running before proceeding to the frontend setup.

End-to-end tests run against a Supabase project meant to be dedicated to
them, driven by the scripts in `scripts/e2e/`. See
[E2E Environment](docs/Testing/E2E-Environment.md) for what it takes to
actually keep that separate from the local development stack set up here
(it isn't separate by default), and what its reset and purge commands do.

---

## Frontend Setup (Flutter)

### 1. Clone the Flutter Repository

```bash
git clone https://github.com/ripplearc/construculator-app
cd construculator-app
```

### 2. Install FVM and Flutter

Refer to the [Prerequisites](#prerequisites) section to install **FVM** and the correct **Flutter version**.

```bash
# Install FVM globally (if not already installed)
dart pub global activate fvm

# Install Flutter 3.44.4 via FVM
fvm install 3.44.4

# Set as global default (optional)
fvm global 3.44.4

# Verify installation
fvm flutter --version
```

### 3. Configure Environment Variables

The app uses environment-specific configuration files located in `assets/env/`.

#### Create .env.dev

```bash
# Copy the template
cp assets/env/.env.template assets/env/.env.dev
```

#### Edit .env.dev (Values obtained from running supabase start)

```env
APP_ENV="dev"
APP_NAME=Construculator
API_URL=http://localhost:8000/api
SUPABASE_URL=http://localhost:54321
SUPABASE_ANON_KEY=eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...
DEBUG_MODE=true
ANALYTICS_ENABLED=true
SENTRY_DSN=
POSTHOG_API_KEY=
POSTHOG_HOST=
POSTHOG_DEBUG=true
```

**Environment Variable Details:**

| Variable | Description | How to Get It |
|----------|-------------|---------------|
| `APP_ENV` | Environment name | `dev` for local development |
| `APP_NAME` | App display name | `Construculator` |
| `API_URL` | Backend API endpoint | Use `http://localhost:8000/api` or your backend URL |
| `SUPABASE_URL` | Supabase API URL | `http://localhost:54321` (from `supabase start` output) |
| `SUPABASE_ANON_KEY` | Supabase anonymous key | Copy the ` Publishable key` from `supabase start` output |
| `DEBUG_MODE` | Enable debug logging | `true` for development, `false` for production |
| `ANALYTICS_ENABLED` | Enable analytics (single kill switch, currently gates PostHog) | `true` for local development, `false` for qa/prod |
| `KEPT_DATA_DAYS` | Days kept data may stay on the phone after a sign-out (optional) | Leave unset for 30. A missing, empty or invalid value, or one outside 1 to 3650, means 30 |
| `SENTRY_DSN` | Sentry error tracking DSN | Leave empty for local dev |
| `POSTHOG_API_KEY` | PostHog project API key (dev only for now) | Leave empty for local dev, or use your PostHog project key |
| `POSTHOG_HOST` | PostHog ingestion host (dev only for now) | Leave empty for local dev, or use your PostHog instance URL |
| `POSTHOG_DEBUG` | Enable PostHog debug logging | `true` for local development, `false` for qa/prod |

#### Important: Emulator Network Configuration

**Problem:** Emulators may not be able to access `localhost` on the host machine.

**Solution:** Replace `localhost` with your local IP address:

**Find your local IP:**

```bash
# macOS/Linux
ifconfig | grep "inet " | grep -v 127.0.0.1

# Windows
ipconfig
```

**Example IP:** `192.168.1.10`

**Updated .env.dev:**
```env
API_URL=http://192.168.1.10:8000/api
SUPABASE_URL=http://192.168.1.10:54321
```

### 4. Install Dependencies

```bash
# Install Flutter dependencies
fvm flutter pub get

# Generate code (Freezed, JSON serialization)
fvm flutter pub run build_runner build --delete-conflicting-outputs

# Generate Localization Files
fvm flutter gen-l10n
```

### 5. Run the Application

```bash
# Run with a specific flavor
fvm flutter run --flavor dogfood -t lib/main.dart

# Or use fishfood flavor
fvm flutter run --flavor fishfood -t lib/main.dart
```

**Available Flavors:**
- `dogfood` - Internal testing environment (uses `.env.dev`)
- `fishfood` - QA (Quality Assurance) environment (uses `.env.qa`)
- `prod` - Production environment (uses `.env.prod`)


### 6. Verify Setup

1. **Check Supabase connection:**
   - Open the app
   - Try to sign up with a new user
   - Check Inbucket (`http://localhost:54324`) for the OTP email
   - Complete signup with the OTP code

2. **Check database connection:**
   - After signup, open Supabase Studio (`http://localhost:54323`)
   - Navigate to **Table Editor** → `users` table
   - Verify your new user appears in the table

3. **Check authentication:**
   - Try to log in with your credentials
   - You should see the dashboard

---

## Testing

### Test Structure

```
test/
├── features/
│   └── <feature_name>/
│       ├── units/          # Unit tests (blocs, providers, etc.)
│       ├── widgets/        # Widget tests
│       ├── screenshots/    # Golden/screenshot tests
│       └── mutations/      # Mutation test configs (.xml)
└── libraries/
    └── <library_name>/
        ├── units/          # Unit tests
        └── mutations/      # Mutation test configs (.xml)
```

You can read further from our [Directories Wiki](https://github.com/ripplearc/construculator-app/wiki/Directories)

### Running Tests Locally

```bash
# Run all tests
fvm flutter test

# Run specific test file
fvm flutter test test/libraries/auth/units/auth_notifier_test.dart

# Run tests with coverage
fvm flutter test --coverage

# Run golden tests (inside the docker container)
# Example: fvm flutter test test/features/auth/screenshots --update-goldens
fvm flutter test [PATH-TO-SCREENSHOTS] --update-goldens
```

### Coverage Requirements

- **Target:** 95% code coverage on the full codebase (enforced by `--comp` / CI comprehensive-check)
- **Delta coverage** (changed files only) is measured by `--pre` but does not have a hard threshold — open the HTML report to review
- **Exclusions:** Generated files (`*.g.dart`, `*.freezed.dart`, `l10n/**`)
- **Tool:** lcov

**Generate coverage report:**
```bash
# Run tests with coverage
fvm flutter test --coverage

# Remove generated files from coverage
lcov --remove coverage/lcov.info '**/*.g.dart' '**/*.freezed.dart' '**/l10n/**' \
  -o coverage/lcov.info --ignore-errors unused

# Generate HTML coverage report
genhtml coverage/lcov.info -o coverage/html

# Open coverage report (OS-specific), or open the file in any browser manually
# macOS:
open coverage/html/index.html
# Linux:
xdg-open coverage/html/index.html
# Windows:
start coverage/html/index.html
```

**Or after running `scripts/run_check.sh`** (`--pre` or `--comp` already generates `coverage/lcov.info`):

```bash
genhtml coverage/lcov.info -o coverage/html

# Open coverage report (OS-specific), or open the file in any browser manually
# macOS:
open coverage/html/index.html
# Linux:
xdg-open coverage/html/index.html
# Windows:
start coverage/html/index.html
```

### Golden Tests with Docker

**Why Docker?** Golden test screenshots vary between platforms (macOS, Linux, Windows). The Docker container matches the CI environment (Linux) to ensure consistent screenshots.

#### Setup

1. **Start Docker container:**
   ```bash
   docker-compose up -d
   ```

2. **Get container name:**
   ```bash
   docker container ps
   ```
   The container name will be `<your-directory-name>-flutter-1` (e.g. `construculator-app-flutter-1` if the repo is cloned into a directory named `construculator-app`). Use `docker container ps` to find the exact name.

3. **Open shell in container:**
   ```bash
   docker exec -it [CONTAINER-ID] bash
   ```

4. **Run golden tests inside container:**
   ```bash
   # Verify golden tests
   flutter test $(scripts/ci/list_test_files.sh screenshot)

   # Update golden images ( Only run when a visual change is intended in a specific directory )
   flutter test <PATH-TO-TEST> --update-goldens
   ```

5. **Exit container:**
   ```bash
   exit
   ```

**Note:** The `test/` and `lib/` directories are volume-mounted, so updated golden files automatically sync to your host machine. No need to copy files manually.

#### Rebuilding Docker Image

Rebuild the Docker image only when switching to a branch that changes underlying dependencies (for example when pubspec.yaml or pubspec.lock — or any other dependency files — differ). If those files did not change, you can skip the rebuild and just restart the containers.

```bash
# Stop container
docker-compose down

# Rebuild and restart
docker-compose up -d --build
```

---

## Scripts & Automation

The project includes automated scripts for quality assurance and code review.

### run_check.sh

Comprehensive quality assurance script that runs analysis, tests, and builds. Scripts require FVM to be installed and configured.

**Location:** `scripts/run_check.sh`

**Usage:**

```bash
# Pre-check (fast, changed files only)
./scripts/run_check.sh --pre

# Comprehensive check (full codebase)
./scripts/run_check.sh --comp

# Both pre-check and comprehensive
./scripts/run_check.sh --all

# Mutation tests only
./scripts/run_check.sh --mutations

# Set the base branch for diff and rebase checks (default: main)
./scripts/run_check.sh --pre --target develop
```

**What Each Mode Does:**

#### Pre-check (`--pre`)
- **Purpose:** Fast feedback for PRs
- **Checks:**
  - Validates no `[skip ci]` in commit messages
  - Analyzes changed Dart files only
  - Runs tests for changed files
  - Runs coverage on changed source files and generates an HTML report (does not fail on low coverage — open the report to review)
  - Excludes generated files from coverage
- **Time:** ~5-10 minutes

#### Comprehensive Check (`--comp`)
- **Purpose:** Full validation before merge
- **Checks:**
  - Full codebase analysis (`flutter analyze --fatal-infos --fatal-warnings`)
  - `ripplearc_linter` rules on the full codebase (only new problems fail)
  - All unit + widget tests with coverage
  - Screenshot/golden tests with `--update-goldens`
  - Android APK build (fishfood flavor)
  - Mutation testing (if configs changed)
- **Time:** ~5-15 minutes
- **Artifacts:** APK, coverage reports, mutation reports

#### Both (`--all`)
- **Purpose:** Runs `--pre` immediately followed by `--comp`
- **Use when:** You want a single command to cover both fast and full validation locally

#### Mutation Tests (`--mutations`)
- **Purpose:** Validate test effectiveness
- **Checks:**
  - Runs mutation tests for changed config files (`test/mutations/*.xml`)
  - Introduces code mutations to verify tests catch them
- **Time:** Varies (can be slow)

**Dependencies:**

The script requires:
- FVM and Flutter (See [Prerequisites](#prerequisites))
- `git`, `flutter`, `dart` (via FVM)
- `lcov`
- `bc` (calculator - usually pre-installed on Unix systems)
- `python3` (for `--comp` and `--mutations`)

**Coverage Configuration:**

```bash
# Set custom coverage target for --comp (default: 95%)
# Note: --pre does not enforce a coverage threshold
export ARC_CODE_COVERAGE_TARGET=90

./scripts/run_check.sh --comp
```

### review_pr.sh

Generates AI-friendly code review documents for use with Claude/Cursor.

**Location:** `scripts/review_pr.sh`

**Usage:**

```bash
./scripts/review_pr.sh <pr_branch> <base_branch> [output_file]

# Example
./scripts/review_pr.sh feat/auth main
```

**Output:** `reviews/pr_review_for_cursor.txt`

**Generated Review Includes:**
- Change statistics table (files modified, lines added/removed)
- GitHub-style diffs with 3 lines of context
- Filters out generated files and binaries
- Review instructions based on 4 coding standards (This can change overtime)

**Workflow:**
1. Run the script to generate review document
2. Copy the content from `reviews/pr_review_for_cursor.txt`
3. Paste into Claude/Cursor/Antigravity for AI-assisted code review
4. Address feedback and update PR

---

## CI/CD

The project uses **CodeMagic** for continuous integration and deployment.

### Workflows

#### 1. pre-check (Pull Request Validation)

**Trigger:** Manual via `#RunCheck` comment (left out when the repository variable `RUNCHECK_SKIP_PRECHECK` is `true`, see `docs/Testing/CI-Scripts.md`)
**Instance:** linux_x2
**Purpose:** Fast feedback for PRs

**Checks:**
- Block `[skip ci]` commits
- Analyze changed Dart files
- Run changed tests with coverage. A new `lib/` file with no covering test fails, and new files must meet the coverage target (`scripts/ci/run_changed_tests_with_coverage.sh`)
- No iOS step. The `#RunCheck` workflow decides and starts `ios-debug-build` (see `docs/Testing/CI-Scripts.md`)
- Fast feedback (~5-10 min)

**Notifications:** Email + Slack (#build-notifications)

#### 2. comprehensive-check (Full Validation)

**Trigger:** Manual via `#RunCheck` comment or merge to main
**Instance:** linux_x2
**Purpose:** Full validation before merge

**Checks:**
- Block `[skip ci]` commits
- Full codebase analysis
- All unit + widget tests with coverage
- Changed tests with coverage (same rules as pre-check)
- CI script self-tests
- Screenshot tests
- Mutation testing (changed configs only)
- Android APK build (fishfood flavor), only when the pull request changes an Android-related file. GitHub decides and sends `ANDROID_BUILD_NEEDED`. `#RunCheck android` forces the build

**Artifacts:** APK (when it was built), coverage reports, test results, mutation reports
**Notifications:** Email + Slack

#### 3. ios-debug-build

**Trigger:** Started by the `pre-check` workflow, and by the nightly build, not by `#RunCheck` itself. The Pre-check starts it only when the commit changes an iOS-related file compared with `main`; `#RunCheck ios` forces it (`docs/Testing/CI-Scripts.md`)
**Instance:** mac_mini_m2
**Purpose:** iOS build validation

**Checks:**
- iOS pod installation
- iOS debug build (no codesign)

**Artifacts:** .app file

#### 4. Nightly iOS debug build

**Trigger:** Daily at 01:17 UTC (`.github/workflows/nightly_ios_build.yml`), only when the tip of `main` has no iOS build result yet
**Purpose:** Catch iOS breakage on `main` that no pull request check ran for. Details in `docs/Testing/CI-Scripts.md`.

#### 5. android-debug-build

**Trigger:** Started by the nightly Android build only
**Instance:** linux_x2
**Purpose:** Build the fishfood debug APK, with the same command as the Comprehensive Check

**Artifacts:** APK

#### 6. Nightly Android debug build

**Trigger:** Daily at 01:47 UTC (`.github/workflows/nightly_android_build.yml`), only when the tip of `main` has no `Android Debug Build` result yet
**Purpose:** Catch Android breakage on `main` that no pull request built. Details in `docs/Testing/CI-Scripts.md`.

### Triggering Manual Checks

To manually trigger CI checks on a PR, add a comment with:

```
#runcheck
```

This will trigger the `comprehensive-check` and `pre-check` workflows. `pre-check` is left out when `RUNCHECK_SKIP_PRECHECK` is `true`. The workflow also decides from the names of the changed files whether an iOS file changed. When one did, it starts `ios-debug-build`. Otherwise it posts a passing "Ios Debug Build" status itself, so no Mac build runs.

The workflow decides the Android build in the same way. When no Android-related file changed, the Comprehensive Check skips its Android build. Write `#RunCheck android` to build it anyway. To force both platforms, write `#RunCheck ios #RunCheck android`. `#RunCheck ios android` forces only iOS. `#RunCheck force` does not force the Android build.

A second `#RunCheck` on a commit that already has results starts nothing and says so in a pull request comment, and `#RunCheck force` runs it again. A new `#RunCheck` cancels builds still running on older commits of the pull request. Both are off until the repository variable `RUNCHECK_DEDUPE` is `true` (`docs/Testing/CI-Scripts.md`).

---

## Trend Dashboard Host

The system-health and E2E trend dashboard is published as a static site on
GitHub Pages. Pages is configured with the **GitHub Actions** build type, not
"Deploy from a branch" — a push alone does not publish anything; a workflow
job explicitly deploys via `actions/deploy-pages`. This keeps every publish
outside GitHub's legacy Pages build queue (10 builds/hour), which still
applies to the branch-watcher regardless of Jekyll processing.

**URL:** https://ripplearc.github.io/construculator-app/data/dashboard/index.html

Both views live on that one page and are reachable by anchor:

| View | URL |
|---|---|
| System health | …/data/dashboard/index.html**#system-health** |
| E2E suite | …/data/dashboard/index.html**#e2e** |

The page sits under `data/` because `publish_artifact.sh` writes everything it
publishes under that directory; the site root remains the placeholder CA-988
seeded. Pointing the root at the dashboard is a `gh-pages` content change, not
a source change, so it is deliberately not done here.

### What the dashboard shows

- **System health** — TTID (cold), TTID (warm), peak memory and jank,
  plotted per perf journey against a baseline when one has been recorded.
- **E2E suite** — pass rate, flake rate and run duration per suite, plus a
  per-CUJ table of failures, flakes and last status with a failures-per-run
  sparkline.

Pass rate counts a flaked case as a pass, because that is what CI reports when
a retry rescues a run; flake rate is what that number hides. The page says so
in its own footer, so the two are read together.

Charts render empty rather than guessing when there is no data. **No baselines
exist yet** — CA-476 defines the methodology but a baseline cannot be recorded
before a harness has produced one — so no threshold line is drawn until a
`baselines.json` appears in the perf store, keyed by journey and then by
metric id: `cold_start_ms` for TTID (cold), `warm_start_ms` for TTID (warm),
`memory` and `jank`.

### How the dashboard is built and published

`.github/workflows/publish-trend-dashboard.yml` rebuilds the page from the
current state of both raw stores and publishes it. It runs when either producer
workflow completes, on a Monday 05:00 UTC backstop, and on demand.

```bash
# Reads perf-data and e2e-data, renders, and stages the page (add --push to publish).
scripts/dashboard/build_and_publish_dashboard.sh
```

The raw stores are the archives; `gh-pages` holds only the rendered page. The
build reads `perf-data` and `e2e-data` through throwaway worktrees and never
writes to them. A store branch that does not exist yet renders as "nothing
recorded yet" rather than failing, so the page works before the first run lands.

This workflow reuses `publish_artifact.sh` directly rather than calling the
reusable `publish-dashboard-artifact.yml`: that workflow re-runs
`actions/checkout` in its own job, so it can only publish files already
committed to the repository, not a page built earlier in the same run.

### How a CI job publishes to the store

`gh-pages` holds a placeholder `index.html` plus an append-only `data/`
directory — this branch is the durable history CA-978 reads from, not the
thing GitHub Pages watches directly. Any CI job in this repo publishes a new
file by calling the reusable `.github/workflows/publish-dashboard-artifact.yml`
workflow (`workflow_call`, or `workflow_dispatch` to run it manually), which
does two things in order:

1. **`publish` job** — runs `scripts/dashboard/publish_artifact.sh`, which
   checks out `gh-pages` into a throwaway `git worktree`, copies the file
   under `data/<dest>`, commits, and pushes. It never touches the caller's own
   checkout or branch, and re-publishing identical content at the same
   destination is a no-op (no new commit). Needs only `contents: write`.
2. **`deploy` job** — checks out the now-updated `gh-pages` branch and
   deploys it through the Pages Actions API
   (`actions/configure-pages` → `actions/upload-pages-artifact` →
   `actions/deploy-pages`). This is the step that actually publishes; needs
   `pages: write` and `id-token: write`, plus the `github-pages` deployment
   environment.

Calling the script directly only updates the git history — it does not, by
itself, update the live site. Use the workflow (or run both steps) to publish.

```bash
scripts/dashboard/publish_artifact.sh \
  --file build/my-run.json \
  --dest system-health/2026-08-21.json \
  --push
```

### Size budget

GitHub Pages caps a published site at 1 GB. The store is append-only JSON, so
budget for pruning raw per-run files or rolling them up into periodic
summaries once `data/` approaches a few hundred MB — well before the 1 GB
ceiling, to leave headroom for the site's other assets. No pruning tooling
exists yet; this is a threshold to watch, not something built by CA-988.

### Cost

GitHub Pages and Actions minutes are both free for public repositories, and
`ripplearc/construculator-app` is public. No recurring cost, no trial period,
no card on file.

---

## Troubleshooting

### Golden Test Failures

**Symptom:** Golden tests fail with "pixel mismatch" errors.

**Fix:**
1. Use Docker container to generate platform-consistent screenshots:
   ```bash
   docker-compose up -d
   docker exec -it <your-directory-name>-flutter-1 bash
   flutter test $(scripts/ci/list_test_files.sh screenshot) --update-goldens
   exit
   ```
2. Commit the updated golden files

### Coverage Issues

#### Coverage Below 95%

**Symptom:** `run_check.sh --comp` fails with "Low coverage" error.

**Fix:**
1. Identify untested code:
   ```bash
   fvm flutter test --coverage
   genhtml coverage/lcov.info -o coverage/html
   open coverage/html/index.html
   ```
2. Add tests for uncovered code
3. Rerun: `./scripts/run_check.sh --comp`

**Alternative (Must get the approval of the code owner):** If coverage is temporarily low and intentional:
- Add `#DeltaCoverageLow` or `DCL` to commit message
- This lowers the coverage requirement for that commit

---

## Additional Resources

- **Flutter Documentation:** [https://docs.flutter.dev](https://docs.flutter.dev)
- **BLoC Pattern:** [https://bloclibrary.dev](https://bloclibrary.dev)
- **Jujutsu (jj):** [Migration from Graphite to Jujutsu (jj)](https://docs.google.com/document/d/1apOp9YNEAWjBPE1pFRu5chM96A9j_jZS0cm1yvdAG6g/edit?tab=t.0)
- **Flutter Modular:** [https://modular.flutterando.com.br/docs/flutter_modular/start](https://modular.flutterando.com.br/docs/flutter_modular/start)
- **Backend Repository:** [construculator-backend](https://github.com/ripplearc/construculator-backend)

---

## Contributing

1. Create a feature branch with naming convention: `[feat|chore|docs|refactor]_descriptive_name`
2. Keep PRs small; use stacked PRs via [Jujutsu (jj)](https://docs.jj-vcs.dev/latest/) 
3. Run `./scripts/run_check.sh --pre` before pushing
4. Run `./scripts/run_check.sh --comp` after pushing
5. Create a PR with descriptive title and summary
6. Generate PR review: `./scripts/review_pr.sh <branch> main`
7. Request code review from team
8. Address feedback and ensure CI passes

---

## Team

**Repository:** [construculator-app](https://github.com/ripplearc/construculator-app)
