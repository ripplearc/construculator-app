import 'package:construculator/libraries/config/env_constants.dart';

/// Interface that abstracts configuration operations.
abstract class Config {
  /// Used to initialize any important services the app requires to run.
  ///
  /// [env] is the environment to initialize the app for.
  Future<void> initialize(Environment env);

  /// Returns the name(eg. dev, qa, prod, etc) or alias(eg. fishfood, dogfood, etc) of the environment.
  ///
  /// [env] is the environment to get the name or alias for.
  ///
  /// [isAlias] is a flag to determine whether to return the name or alias of the environment.
  String getEnvironmentName(Environment env, {bool isAlias = false});

  /// Whether the current environment is development
  bool get isDev;

  /// Whether the current environment is quality assurance
  bool get isQa;

  /// Whether the current environment is production
  bool get isProd;

  /// Represents the current environment of the application
  Environment get environment;

  /// This is the app name with the environement appened to it, eg. Contruculator - Fishfood
  /// It is the same as [baseAppName] in production
  String get appName;

  /// This is the app name without the appended environment
  String get baseAppName;

  /// Indicates whether debug features are enabled or not.
  bool get debugFeaturesEnabled;

  /// How many days after a sign-out that kept data may stay on the phone.
  ///
  /// It is [keptDataDaysKey] from the env file, or [defaultKeptDataDays] when
  /// that value is missing or not between 1 and [maxKeptDataDays].
  int get keptDataDays;
}
