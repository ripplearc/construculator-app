import 'dart:async';

import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/data/models/auth_user.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/errors/exceptions.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:stack_trace/stack_trace.dart';

/// A fake implementation of AuthRepository for testing purposes.
class FakeAuthRepository implements AuthRepository {
  // Currently authenticated user
  UserCredential? _currentUser;

  // Map of user profiles, keyed by credentialId
  final Map<String, User> _userProfiles = {};

  // Error message to be returned on exceptions
  String? _errorMessage;

  // Flag to control if the auth should succeed
  bool _authShouldSucceed = true;

  /// Flag to control if a null user profile should be returned
  bool returnNullUserProfile = false;

  /// Flag to control if reading the current credentials should throw
  bool shouldThrowOnGetCurrentCredentials = false;

  /// Flag to control if a get user profile should throw an exception
  bool shouldThrowOnGetUserProfile = false;

  /// Exception message to be returned on exceptions
  String exceptionMessage = 'Test exception';

  /// When set, [getUserProfile] reads the profile, then waits for this to
  /// complete before answering, so a test can change the profile while a
  /// fetch is in flight and get back the profile as it was read.
  Completer<void>? getUserProfileGate;

  /// When set, [updateUserProfile] waits for this to complete before it
  /// writes, so a test can hold one or more saves in flight; the held
  /// saves then land in the order they were made.
  Completer<void>? updateUserProfileGate;

  final _profileUpdates = StreamController<User>.broadcast(sync: true);

  /// Every profile written by [updateUserProfile], as it lands.
  Stream<User> get profileUpdates => _profileUpdates.stream;

  /// List of get user profile calls
  final List<String> getUserProfileCalls = [];

  /// List of create profile calls
  final List<User> createProfileCalls = [];

  /// List of update profile calls
  final List<User> updateProfileCalls = [];

  /// List of merge preference calls, each with the credential it ran for
  final List<({String? credentialId, String key, Map<String, dynamic> value})>
  mergePreferenceCalls = [];

  /// List of update email calls
  final List<String> updateEmailCalls = [];

  /// List of update password calls
  final List<String> updatePasswordCalls = [];

  /// Count of get current user calls
  int getCurrentUserCallCount = 0;

  final Clock _clock;

  /// Constructor for fake auth repository
  FakeAuthRepository({required this._clock});

  /// Resets all fake state and recorded calls
  void reset() {
    _currentUser = null;
    _userProfiles.clear();
    _errorMessage = null;
    _authShouldSucceed = true;
    returnNullUserProfile = false;
    shouldThrowOnGetCurrentCredentials = false;
    shouldThrowOnGetUserProfile = false;
    exceptionMessage = 'Test exception';
    getUserProfileGate = null;
    updateUserProfileGate = null;
    getUserProfileCalls.clear();
    createProfileCalls.clear();
    updateProfileCalls.clear();
    mergePreferenceCalls.clear();
    updateEmailCalls.clear();
    updatePasswordCalls.clear();
    getCurrentUserCallCount = 0;
  }

  /// Sets the current user credentials for testing
  void setCurrentCredentials(UserCredential credentials) {
    _currentUser = credentials;
  }

  /// Configures the response behavior for the auth operations
  void setAuthResponse({bool succeed = true, String? errorMessage}) {
    _authShouldSucceed = succeed;
    _errorMessage = errorMessage;
  }

  /// The profile the fake server holds for [credentialId], without recording
  /// a read
  User? storedProfileOf(String credentialId) => _userProfiles[credentialId];

  /// Sets up fake user profiles for testing
  void setUserProfile(User user) {
    final credentialId = user.credentialId;
    if (credentialId == null) {
      throw ServerException(
        Trace.current(),
        Exception('Credential ID is required'),
      );
    }
    _userProfiles[credentialId] = user;
  }

  /// Removes the profile stored under [credentialId], as when its row is
  /// gone by the time it is updated: [updateUserProfile] then answers null.
  void removeUserProfile(String credentialId) {
    _userProfiles.remove(credentialId);
  }

  @override
  UserCredential? getCurrentCredentials() {
    if (shouldThrowOnGetCurrentCredentials) {
      throw ServerException(Trace.current(), Exception(exceptionMessage));
    }
    if (!_authShouldSucceed) {
      throw ServerException(Trace.current(), Exception(exceptionMessage));
    }
    getCurrentUserCallCount++;
    return _currentUser;
  }

  @override
  Future<UserCredential?> updateUserEmail(String email) async {
    updateEmailCalls.add(email);

    if (!_authShouldSucceed) {
      throw ServerException(Trace.current(), Exception(_errorMessage));
    }

    if (_currentUser == null) {
      return null;
    }

    final updatedCredential = UserCredential(
      id: _currentUser?.id ?? '',
      email: email,
      metadata: _currentUser?.metadata ?? {},
      createdAt: _currentUser?.createdAt ?? _clock.now(),
    );

    _currentUser = updatedCredential;
    return updatedCredential;
  }

  @override
  Future<UserCredential?> updateUserPassword(String password) async {
    updatePasswordCalls.add(password);

    if (!_authShouldSucceed) {
      throw ServerException(Trace.current(), Exception(_errorMessage));
    }

    if (_currentUser == null) {
      return null;
    }

    final metadata = Map<String, dynamic>.from(_currentUser?.metadata ?? {});
    metadata['password'] = password;

    final updatedCredential = UserCredential(
      id: _currentUser?.id ?? '',
      email: _currentUser?.email ?? '',
      metadata: metadata,
      createdAt: _currentUser?.createdAt ?? _clock.now(),
    );

    _currentUser = updatedCredential;
    return updatedCredential;
  }

  @override
  Future<User?> getUserProfile(String userId) async {
    getUserProfileCalls.add(userId);

    if (shouldThrowOnGetUserProfile) {
      throw ServerException(Trace.current(), Exception(exceptionMessage));
    }

    if (returnNullUserProfile) {
      return null;
    }

    final profile = _userProfiles[userId];
    if (getUserProfileGate case final gate?) await gate.future;
    return profile;
  }

  @override
  Future<User?> createUserProfile(User user) async {
    createProfileCalls.add(user);

    if (!_authShouldSucceed) {
      throw ServerException(Trace.current(), Exception(_errorMessage));
    }

    final createdUser = user.copyWith(
      id: 'profile-${user.email.split('@')[0]}',
      createdAt: _clock.now(),
      updatedAt: _clock.now(),
    );

    final credentialId = user.credentialId;
    if (credentialId == null) {
      throw ServerException(
        Trace.current(),
        Exception('Credential ID is required'),
      );
    }
    _userProfiles[credentialId] = createdUser;
    return createdUser;
  }

  @override
  Future<User?> updateUserProfile(User user) async {
    updateProfileCalls.add(user);

    if (!_authShouldSucceed && _errorMessage != null) {
      throw ServerException(Trace.current(), Exception(_errorMessage));
    }

    final credentialId = user.credentialId;
    if (credentialId == null) {
      throw ServerException(
        Trace.current(),
        Exception('Credential ID is required'),
      );
    }

    if (!_userProfiles.containsKey(credentialId)) {
      return null;
    }

    if (updateUserProfileGate case final gate?) await gate.future;
    final updatedUser = user.copyWith(updatedAt: _clock.now());
    _userProfiles[credentialId] = updatedUser;
    _profileUpdates.add(updatedUser);
    return updatedUser;
  }

  @override
  Future<User?> mergeUserPreference(
    String key,
    Map<String, dynamic> value,
  ) async {
    final credentialId = _currentUser?.id;
    mergePreferenceCalls.add((
      credentialId: credentialId,
      key: key,
      value: value,
    ));

    if (!_authShouldSucceed && _errorMessage != null) {
      throw ServerException(Trace.current(), Exception(_errorMessage));
    }

    if (key.trim().isEmpty) {
      throw ServerException(
        Trace.current(),
        Exception('merge_user_preferences: key must not be empty'),
      );
    }

    if (credentialId == null) {
      return null;
    }
    final stored = _userProfiles[credentialId];
    if (stored == null) {
      return null;
    }

    if (updateUserProfileGate case final gate?) await gate.future;
    final current = _userProfiles[credentialId] ?? stored;
    final merged = current.copyWith(
      userPreferences: {...current.userPreferences, key: Map.of(value)},
      updatedAt: _clock.now(),
    );
    _userProfiles[credentialId] = merged;
    _profileUpdates.add(merged);
    return merged;
  }
}
