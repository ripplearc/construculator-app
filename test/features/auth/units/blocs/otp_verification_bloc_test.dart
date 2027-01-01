import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/auth/presentation/bloc/otp_verification_bloc/otp_verification_bloc.dart';
import 'package:construculator/features/auth/testing/auth_test_module.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('OtpVerificationBloc Tests', () {
    late FakeSupabaseWrapper fakeSupabase;
    late OtpVerificationBloc bloc;
    const testEmail = 'test@example.com';

    setUp(() {
      Modular.init(AuthTestModule());
      fakeSupabase = Modular.get<SupabaseWrapper>() as FakeSupabaseWrapper;
      bloc = Modular.get<OtpVerificationBloc>();
    });

    tearDown(() {
      fakeSupabase.reset();
      Modular.destroy();
    });

    group('OtpVerificationSubmitted', () {
      blocTest<OtpVerificationBloc, OtpVerificationState>(
        'emits [OtpVerificationLoading, OtpVerificationSuccess] when OTP verification succeeds',
        build: () {
          fakeSupabase.shouldThrowOnVerifyOtp = false;
          return bloc;
        },
        act: (bloc) => bloc.add(
          OtpVerificationSubmitted(contact: testEmail, otp: '123456'),
        ),
        expect: () => [
          OtpVerificationLoading(),
          OtpVerificationSuccess(email: testEmail),
        ],
      );

      blocTest<OtpVerificationBloc, OtpVerificationState>(
        'emits [OtpVerificationLoading, OtpVerificationFailure] when OTP is invalid',
        build: () {
          return bloc;
        },
        act: (bloc) =>
            bloc.add(OtpVerificationSubmitted(contact: testEmail, otp: '000')),
        expect: () => [OtpVerificationLoading(), isA<OtpVerificationFailure>()],
      );
    });

    group('OtpVerificationResendRequested', () {
      blocTest<OtpVerificationBloc, OtpVerificationState>(
        'emits [OtpVerificationResendLoading, OtpVerificationOtpResent] when OTP resend succeeds',
        build: () {
          return bloc;
        },
        act: (bloc) =>
            bloc.add(OtpVerificationResendRequested(contact: testEmail)),
        expect: () => [
          OtpVerificationResendLoading(),
          OtpVerificationOtpResendSuccess(),
        ],
        verify: (_) {
          expect(
            fakeSupabase
                .getMethodCallsFor('signInWithOtp')
                .map((call) => call['email']),
            [testEmail],
          );
          expect(
            fakeSupabase.getMethodCallsFor('resetPasswordForEmail'),
            isEmpty,
          );
        },
      );

      blocTest<OtpVerificationBloc, OtpVerificationState>(
        'emits [OtpVerificationResendLoading, OtpVerificationResendFailure] when OTP resend fails',
        build: () {
          fakeSupabase.shouldThrowOnOtp = true;
          return bloc;
        },
        act: (bloc) =>
            bloc.add(OtpVerificationResendRequested(contact: testEmail)),
        expect: () => [
          OtpVerificationResendLoading(),
          isA<OtpVerificationResendFailure>(),
        ],
      );
    });

    group('OtpVerificationRecoveryResendRequested', () {
      blocTest<OtpVerificationBloc, OtpVerificationState>(
        'asks for a password recovery email and no one-time code email',
        build: () => bloc,
        act: (bloc) => bloc.add(
          const OtpVerificationRecoveryResendRequested(contact: testEmail),
        ),
        expect: () => [
          OtpVerificationResendLoading(),
          OtpVerificationOtpResendSuccess(),
        ],
        verify: (_) {
          expect(
            fakeSupabase
                .getMethodCallsFor('resetPasswordForEmail')
                .map((call) => call['email']),
            [testEmail],
          );
          expect(fakeSupabase.getMethodCallsFor('signInWithOtp'), isEmpty);
        },
      );

      blocTest<OtpVerificationBloc, OtpVerificationState>(
        'emits the rate limit failure when the recovery email is refused',
        build: () {
          fakeSupabase.shouldThrowOnResetPassword = true;
          fakeSupabase.authErrorCode = SupabaseAuthErrorCode.rateLimited;
          return bloc;
        },
        act: (bloc) => bloc.add(
          const OtpVerificationRecoveryResendRequested(contact: testEmail),
        ),
        expect: () => [
          OtpVerificationResendLoading(),
          OtpVerificationResendFailure(
            AuthFailure(errorType: AuthErrorType.rateLimited),
          ),
        ],
      );
    });

    group('OtpVerificationOtpChanged', () {
      blocTest<OtpVerificationBloc, OtpVerificationState>(
        'emits [OtpVerificationOtpChangeUpdated] when OTP input changes',
        build: () {
          return bloc;
        },
        act: (bloc) => bloc.add(OtpVerificationOtpChanged(otp: '123456')),
        expect: () => [
          OtpVerificationOtpChangeSuccess(otp: '123456', otpInvalid: false),
        ],
      );

      blocTest<OtpVerificationBloc, OtpVerificationState>(
        'emits [OtpVerificationOtpChangeUpdated] when OTP input changes to empty string',
        build: () {
          return bloc;
        },
        act: (bloc) => bloc.add(OtpVerificationOtpChanged(otp: '')),
        expect: () => [
          OtpVerificationOtpChangeSuccess(otp: '', otpInvalid: true),
        ],
      );

      blocTest<OtpVerificationBloc, OtpVerificationState>(
        'emits [OtpVerificationOtpChangeUpdated] when OTP input changes to partial value',
        build: () {
          return bloc;
        },
        act: (bloc) => bloc.add(OtpVerificationOtpChanged(otp: '123')),
        expect: () => [
          OtpVerificationOtpChangeSuccess(otp: '123', otpInvalid: true),
        ],
      );
    });
  });
}
