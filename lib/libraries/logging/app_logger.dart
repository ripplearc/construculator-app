import 'package:construculator/libraries/config/interfaces/config.dart';
import 'package:construculator/libraries/sentry/interfaces/sentry_wrapper.dart';
import 'package:flutter/foundation.dart' show kDebugMode, visibleForTesting;
import 'package:logger/logger.dart';

/// Stands in for a caught error when [AppLogger] reports to Sentry.
///
/// Exception text from Supabase, Postgres and the network can quote what the
/// user sent, so Sentry gets only the error's type name, [type].
class LoggedErrorType implements Exception {
  /// Type name of the error that was caught, such as `PostgrestException`.
  final String type;

  /// Creates a report for an error of type [type].
  const LoggedErrorType(this.type);

  /// Names the type of [error].
  ///
  /// A [String] or a [Type] passed in place of an error is the name the caller
  /// already chose, and is kept as it is.
  factory LoggedErrorType.of(Object error) => LoggedErrorType(
    error is String
        ? error
        : (error is Type ? error : error.runtimeType).toString(),
  );

  @override
  String toString() => type;
}

/// Global Logger For The App
///
/// Sentry receives the type of an error and never its text. The console
/// receives the full error.
class AppLogger {
  final String _tag;
  final String _emojiPrefix;
  final Logger _internalLogger;
  final SentryWrapper? _sentryOverride;

  /// Static default SentryWrapper instance used when none is provided
  static SentryWrapper? _defaultSentryWrapper;

  /// Static default Config instance used when none is provided
  static Config? _defaultConfig;

  /// Set the default SentryWrapper to be used by all AppLogger instances
  /// This should be called once during app initialization
  static void setSentryWrapper(SentryWrapper? wrapper) {
    _defaultSentryWrapper = wrapper;
  }

  /// Set the default Config to be used by all AppLogger instances
  /// This should be called once during app initialization
  static void setConfig(Config? config) {
    _defaultConfig = config;
  }

  /// Private constructor for internal instantiation by tag() and emoji()
  AppLogger._private(
    this._tag,
    this._emojiPrefix,
    this._internalLogger,
    this._sentryOverride,
  );

  SentryWrapper? get _sentryWrapper => _sentryOverride ?? _defaultSentryWrapper;

  /// Creates an [AppLogger] with optional [sentryWrapper] and [config] overrides.
  ///
  /// Without [sentryWrapper], each log call uses the wrapper set via
  /// [setSentryWrapper] at that moment, so a logger built before the wrapper is
  /// set still reaches Sentry afterwards. Without [config], the console filter
  /// uses the config set via [setConfig] at the moment each message is logged.
  /// [debugMode] replaces [kDebugMode] in the console filter for tests.
  AppLogger({
    SentryWrapper? sentryWrapper,
    Config? config,
    @visibleForTesting bool? debugMode,
  }) : _tag = 'Construculator',
       _emojiPrefix = '',
       _sentryOverride = sentryWrapper,
       _internalLogger = Logger(
         filter: AppLogFilter(
           config: config,
           defaultConfig: () => _defaultConfig,
           debugMode: debugMode,
         ),
         printer: PrettyPrinter(
           methodCount: 1,
           errorMethodCount: 5,
           lineLength: 80,
           colors: true,
           printEmojis: true,
         ),
         output: ConsoleOutput(),
       );

  String _formatMessage(String message) {
    String prefix = '';
    if (_emojiPrefix.isNotEmpty) {
      prefix += '$_emojiPrefix ';
    }
    prefix += '[$_tag]';
    return '$prefix $message';
  }

  StackTrace? _stackTraceOf(dynamic error) =>
      error is Error ? error.stackTrace : null;

  /// Return a new instance with the default tag and emoji prefix,
  /// and sharing the same internal logger
  AppLogger fresh() {
    return AppLogger._private(
      'Construculator',
      '',
      _internalLogger,
      _sentryOverride,
    );
  }

  /// Return a new instance with the new tag, preserving the current emojiPrefix
  /// and sharing the same internal logger
  AppLogger tag(String newTag) {
    return AppLogger._private(
      newTag,
      _emojiPrefix,
      _internalLogger,
      _sentryOverride,
    );
  }

  /// Return a new instance with the new emojiPrefix, preserving the current tag
  /// and sharing the same internal logger
  AppLogger emoji(String newEmojiPrefix) {
    return AppLogger._private(
      _tag,
      newEmojiPrefix,
      _internalLogger,
      _sentryOverride,
    );
  }

  /// Logs an informational message.
  /// Writes to console (filtered by environment) and adds a Sentry breadcrumb.
  void info(String message, [dynamic error, StackTrace? stackTrace]) {
    _internalLogger.i(
      _formatMessage(message),
      error: error,
      stackTrace: stackTrace,
    );

    _sentryWrapper?.addBreadcrumb(
      message: _formatMessage(message),
      level: SentryEventLevel.info,
      category: _tag,
    );
  }

  /// Logs a warning message.
  /// Writes to console and adds a Sentry breadcrumb that names the type of the
  /// optional error.
  void warning(String message, [dynamic error, StackTrace? stackTrace]) {
    _internalLogger.w(
      _formatMessage(message),
      error: error,
      stackTrace: stackTrace,
    );

    _sentryWrapper?.addBreadcrumb(
      message: _formatMessage(message),
      level: SentryEventLevel.warning,
      category: _tag,
      data: error != null ? {'error': LoggedErrorType.of(error).type} : null,
    );
  }

  /// Logs an error message.
  /// Writes to console and captures to Sentry either the type of the error or
  /// the message.
  void error(String message, [dynamic error, StackTrace? stackTrace]) {
    _internalLogger.e(
      _formatMessage(message),
      error: error,
      stackTrace: stackTrace,
    );

    if (error != null) {
      _sentryWrapper?.captureException(
        LoggedErrorType.of(error),
        stackTrace: stackTrace ?? _stackTraceOf(error),
        tags: {
          'logger_tag': _tag,
          'error_type': LoggedErrorType.of(error).type,
        },
        contexts: {
          'log': {'message': _formatMessage(message)},
        },
      );
    } else {
      _sentryWrapper?.captureMessage(
        _formatMessage(message),
        level: SentryEventLevel.error,
        tags: {'logger_tag': _tag},
      );
    }
  }

  /// Logs a debug message.
  /// Only writes to console (filtered by environment); no Sentry tracking.
  void debug(String message, [dynamic error, StackTrace? stackTrace]) {
    _internalLogger.d(
      _formatMessage(message),
      error: error,
      stackTrace: stackTrace,
    );
  }

  /// Logs a fatal error message.
  /// Writes to console and always captures to Sentry with 'fatal' severity,
  /// reporting the type of the error, or the message when there is no error.
  void omg(String message, [dynamic error, StackTrace? stackTrace]) {
    _internalLogger.f(
      _formatMessage(message),
      error: error,
      stackTrace: stackTrace,
    );

    _sentryWrapper?.captureException(
      error == null ? Exception(message) : LoggedErrorType.of(error),
      stackTrace: stackTrace ?? _stackTraceOf(error),
      tags: {
        'logger_tag': _tag,
        'severity': 'fatal',
        if (error != null) 'error_type': LoggedErrorType.of(error).type,
      },
      contexts: {
        'log': {'message': _formatMessage(message)},
      },
    );
  }
}

@visibleForTesting
class AppLogFilter extends LogFilter {
  final Config? config;

  /// Looked up on every message when [config] is null.
  final Config? Function()? defaultConfig;
  final bool isDebugMode;

  AppLogFilter({this.config, this.defaultConfig, bool? debugMode})
    : isDebugMode = debugMode ?? kDebugMode;

  @override
  bool shouldLog(LogEvent event) {
    final activeConfig = config ?? defaultConfig?.call();
    if (activeConfig == null) {
      return true;
    }

    if (activeConfig.isProd && !isDebugMode) {
      return event.level.index >= Level.warning.index;
    }

    if (activeConfig.isQa && !isDebugMode) {
      return event.level.index >= Level.info.index;
    }

    return true;
  }
}
