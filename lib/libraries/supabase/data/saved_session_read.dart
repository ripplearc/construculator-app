import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

/// What a read of the saved Supabase session found.
sealed class SavedSessionRead {
  const SavedSessionRead();
}

/// A value is saved.
final class SavedSessionFound extends SavedSessionRead with Equatable {
  /// The saved text, as Supabase wrote it.
  final String value;

  /// A read that found [value].
  const SavedSessionFound(this.value);

  @override
  List<Object?> get props => [value];

  @override
  bool? get stringify => false;

  /// Whether Supabase can load [value] as a session. Any error while parsing
  /// counts as "not a session", because Supabase treats a value that throws
  /// anything while loading as no session.
  ///
  /// This is Supabase's own test: the text is JSON and holds an access token
  /// and a user. A value that is not JSON, or has a bad user, gives a first
  /// auth event with no session, and Supabase leaves the value saved. A JSON
  /// value with no access token makes Supabase end the session itself and
  /// remove the value.
  bool get isReadableSession => _session != null;

  /// The user the saved session belongs to, or null when [isReadableSession]
  /// is false.
  String? get userId => _session?.user.id;

  /// The access token of the saved session, or null when [isReadableSession]
  /// is false.
  String? get accessToken => _session?.accessToken;

  /// The names of the top-level keys of [value] when it is a JSON object,
  /// sorted; empty for any other text. Never the values behind the keys.
  List<String> get topLevelKeyNames {
    try {
      final decoded = json.decode(value);
      return decoded is Map
          ? (decoded.keys.cast<String>().toList()..sort())
          : [];
    } on FormatException {
      return [];
    }
  }

  /// The type name of the error thrown while reading [value] as a session, or
  /// null when nothing was thrown. Never the error text, which can quote part
  /// of [value].
  String? get readErrorTypeName => _read().error?.runtimeType.toString();

  supabase.Session? get _session => _read().session;

  ({supabase.Session? session, Object? error}) _read() {
    try {
      return (
        session: supabase.Session.fromJson(json.decode(value)),
        error: null,
      );
    } on Object catch (error) {
      return (session: null, error: error);
    }
  }
}

/// Nothing is saved.
final class SavedSessionAbsent extends SavedSessionRead {
  /// A read that found no value.
  const SavedSessionAbsent();
}

/// The read failed, for example because the iPhone keychain is locked.
///
/// This is not the same as [SavedSessionAbsent]: nothing may be deleted and no
/// sign-out date may be saved on an unknown read.
final class SavedSessionUnknown extends SavedSessionRead {
  /// A read that could not tell.
  const SavedSessionUnknown();
}
