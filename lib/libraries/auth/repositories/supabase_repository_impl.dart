import 'dart:async';

import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/data/models/auth_user.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/remote_failure_classifier.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

class SupabaseRepositoryImpl implements AuthRepository {
  final SupabaseWrapper supabaseWrapper;
  final _logger = AppLogger().tag('SupabaseRepositoryImpl');

  SupabaseRepositoryImpl({required this.supabaseWrapper});

  UserCredential _mapSupabaseUserToCredential(supabase.User user) {
    return UserCredential(
      id: user.id,
      email: user.email ?? '',
      metadata: {...user.appMetadata, ...user.userMetadata ?? {}},
      createdAt: DateTime.parse(user.createdAt),
    );
  }

  /// Reads the Supabase user directly: sign-in needs it before the sign-in
  /// check has finished, so it cannot wait on the active-user provider.
  @override
  UserCredential? getCurrentCredentials() {
    final supaUser = supabaseWrapper.currentUser;
    if (supaUser == null) return null;
    return _mapSupabaseUserToCredential(supaUser);
  }

  @override
  Future<User?> getUserProfile(String credentialId) async {
    _logger.debug('Fetching user profile for credential ID: $credentialId');
    try {
      final response = await supabaseWrapper.selectSingle(
        table: 'users',
        filterColumn: 'credential_id',
        filterValue: credentialId,
      );

      if (response == null) {
        _logger.warning(
          'No user profile found for credential ID: $credentialId',
        );
        return null;
      }

      _logger.debug('Successfully retrieved user profile');
      final user = User.fromJson(response);

      return user;
    } catch (e, stackTrace) {
      _logger.remoteFailure(
        'Error getting user profile: ${e.runtimeType}',
        e,
        stackTrace,
      );
      rethrow;
    }
  }

  @override
  Future<User?> createUserProfile(User user) async {
    _logger.info('Creating user profile');
    try {
      final response = await supabaseWrapper.insert(
        table: 'users',
        data: user.toJson(),
      );

      _logger.info('User profile created successfully');

      final createdUser = User.fromJson(response);

      return createdUser;
    } catch (e, stackTrace) {
      _logger.remoteFailure(
        'Error creating user profile: ${e.runtimeType}',
        e,
        stackTrace,
      );
      rethrow;
    }
  }

  @override
  Future<User?> updateUserProfile(User user) async {
    _logger.info('Updating user profile');
    try {
      final response = await supabaseWrapper.update(
        table: 'users',
        data: user.toJson(),
        filterColumn: 'credential_id',
        filterValue: user.credentialId,
      );

      _logger.info('User profile updated successfully');

      return User.fromJson(response);
    } catch (e, stackTrace) {
      _logger.remoteFailure(
        'Error updating user profile: ${e.runtimeType}',
        e,
        stackTrace,
      );
      rethrow;
    }
  }

  @override
  Future<User?> mergeUserPreference(
    String key,
    Map<String, dynamic> value,
  ) async {
    _logger.info('Merging user preference');
    final rows = await supabaseWrapper.rpc<List<dynamic>>(
      DatabaseConstants.mergeUserPreferencesRpcFunction,
      params: {'p_key': key, 'p_value': value},
    );
    if (rows.isEmpty) {
      _logger.warning('No user profile to merge the preference into');
      return null;
    }

    _logger.info('User preference merged successfully');
    return User.fromJson(rows.first as Map<String, dynamic>);
  }

  @override
  Future<UserCredential?> updateUserEmail(String email) async {
    _logger.info('Updating user email');
    try {
      final response = await supabaseWrapper.updateUser(
        supabase.UserAttributes(email: email),
      );
      final user = response.user;
      if (user == null) {
        _logger.warning('No user found for email update');
        return null;
      }
      return _mapSupabaseUserToCredential(user);
    } catch (e, stackTrace) {
      _logger.remoteFailure(
        'Error updating user email: ${e.runtimeType}',
        e,
        stackTrace,
      );
      rethrow;
    }
  }

  @override
  Future<UserCredential?> updateUserPassword(String password) async {
    _logger.info('Updating user password');
    try {
      final response = await supabaseWrapper.updateUser(
        supabase.UserAttributes(password: password),
      );
      final user = response.user;
      if (user == null) {
        _logger.warning('No user found for password update');
        return null;
      }
      return _mapSupabaseUserToCredential(user);
    } catch (e, stackTrace) {
      _logger.remoteFailure(
        'Error updating user password: ${e.runtimeType}',
        e,
        stackTrace,
      );
      rethrow;
    }
  }
}
