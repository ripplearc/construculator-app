import 'package:construculator/libraries/auth/data/models/auth_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';

/// Signs a user in on [wrapper] and adds their `users` row.
///
/// [signInId] and [profileId] are separate on purpose: the server gives them
/// different values, so a test that mixes them up fails.
void signInWithProfile(
  FakeSupabaseWrapper wrapper, {
  required String signInId,
  required String profileId,
}) {
  final createdAt = DateTime(2025, 1, 1);
  wrapper.setCurrentUser(
    FakeUser(
      id: signInId,
      email: '$signInId@example.com',
      createdAt: createdAt.toIso8601String(),
      appMetadata: const {},
      userMetadata: const {},
    ),
  );
  wrapper.addTableData('users', [
    User.empty(
      createdAt: createdAt,
      updatedAt: createdAt,
    ).copyWith(id: profileId, credentialId: signInId).toJson(),
  ]);
}
