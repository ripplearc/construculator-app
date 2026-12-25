import 'package:construculator/libraries/config/interfaces/env_loader.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Default implementation of EnvLoader using the flutter_dotenv package
///
/// flutter_dotenv keeps the quotes of an empty quoted value, so `KEY=""` reads
/// as two quote characters. [get] returns an empty string for it, because
/// `scripts/ci/generate_env_file.sh` writes a missing variable that way.
class EnvLoaderImpl implements EnvLoader {
  static const Set<String> _emptyQuotedValues = {'""', "''"};

  @override
  Future<void> load({String? fileName}) async {
    if (fileName == null) {
      await dotenv.load();
    } else {
      await dotenv.load(fileName: fileName);
    }
  }

  @override
  String? get(String key) {
    final value = dotenv.env[key];
    return _emptyQuotedValues.contains(value) ? '' : value;
  }
}
