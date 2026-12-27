# Storage library

The storage library (`lib/libraries/storage/`) is where the app keeps preferences, small files and the database path. Three other files may use the platform packages directly, each for its own reason (see The lint rule). A feature that stores data on the phone goes through it, so that sign-out can find and delete that data.

## Two spaces

- **User space** (`StorageService`). The default. It holds data that belongs to the signed-in user. The shared delete routine (`LocalDataDeleteService`) empties the whole space. The sign-in check, start-up recovery and the sign-out handler call it: when the user changes, on a logout, on a sign-out with no owner record, when the kept-data limit runs out and when a delete was left unfinished. Keys are stored under the prefix `user.`.
- **Device space** (`DeviceSpaceStorageService`). It holds settings of the phone that carry no user data, such as "onboarding seen" and the three counts of `SignOutCountsService` (owner changes, sign-outs with no owner record, unsent edits deleted) with the unsent-edits number it holds while a delete runs. Nothing deletes it on sign-out. It accepts only the values of the `DeviceSetting` enum, so a reviewer checks every new entry. Anything tied to an account belongs in the user space. Keys are stored under the prefix `device.`.

The owner record is a third, reserved part. It is one file that the user space never touches (see `OwnerRecordStorageService`).

## Using it from a feature

The library knows no feature. It offers `getData`, `saveData` and `removeData`, and the value is a string, int, double, bool or list of strings. A feature keeps its keys in one named group of its own, for example `last_used_unit.<account id>.<category>`. A method that names a feature, such as `saveCalculatorTape()`, is rejected in review.

## The database file

`resolveDatabaseFilePath()` gives the path of the PowerSync database file. Open the database through it, not through `path_provider`.

## The lint rule

`forbid_direct_storage_access` (package `ripplearc_linter`) fails the check when code imports `shared_preferences`, `path_provider` or `flutter_secure_storage` outside `lib/libraries/storage/`, `test/libraries/storage/` and the exact files listed under `forbid_direct_storage_access: allowed_files` in `analysis_options.yaml`. It is listed in `scripts/run_check.sh` and in the CI code analysis step, and it runs in `fvm dart run custom_lint`. All three need `ripplearc_linter` 0.8.0.

The listed files, and why each one is allowed:

- `stale_secure_storage_service.dart` keeps the first-run flag outside the user space. Emptying the user space must not make the next launch empty secure storage again.
- `secure_storage_wrapper_impl.dart` is the secure storage (Keychain or Keystore) itself.
- `secure_session_local_storage.dart` moves a login session saved by an older app version from `shared_preferences` into secure storage.
- The tests of those three files and of the Supabase session may use the packages to set up and check them.

Do not add a file to the list without a reason that a reviewer accepts.
