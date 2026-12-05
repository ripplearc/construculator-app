import 'package:construculator/libraries/storage/shared_pref_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Starts the real [SharedPrefService] of a widget test with [values], keyed
/// as the service is called, without the user space's prefix.
///
/// For tests whose module builds the real service, so a `FakeStorageService`
/// cannot be put in its place. Call it before the first read; it replaces
/// every stored value, so `setUserSpaceTestValues({})` clears the space.
void setUserSpaceTestValues(Map<String, Object> values) =>
    SharedPreferences.setMockInitialValues({
      for (final entry in values.entries)
        '${SharedPrefService.keyPrefix}${entry.key}': entry.value,
    });
