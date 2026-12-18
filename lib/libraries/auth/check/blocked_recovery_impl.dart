import 'package:construculator/libraries/auth/check/blocked_retry.dart';
import 'package:construculator/libraries/auth/check/blocked_sign_out.dart';
import 'package:construculator/libraries/auth/check/erase_all_data.dart';
import 'package:construculator/libraries/auth/check/interfaces/blocked_recovery.dart';

/// [BlockedRecovery] that hands each action to the class that owns it.
class BlockedRecoveryImpl implements BlockedRecovery {
  final BlockedRetry _retry;
  final BlockedSignOut _signOut;
  final EraseAllData _eraseAllData;

  /// A recovery made of [retry], [signOut] and [eraseAllData].
  BlockedRecoveryImpl({
    required this._retry,
    required this._signOut,
    required this._eraseAllData,
  });

  @override
  Future<bool> shouldOfferErase() => _retry.shouldOfferErase();

  @override
  Future<void> retry() => _retry.retry();

  @override
  Future<bool> signOut() => _signOut.signOut();

  @override
  Future<void> erase() => _eraseAllData.erase();
}
