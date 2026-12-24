import 'package:construculator/features/auth/presentation/bloc/enter_password_bloc/enter_password_bloc.dart';
import 'package:construculator/features/auth/presentation/extensions/auth_error_type_extension.dart';
import 'package:construculator/features/auth/presentation/widgets/auth_header.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:construculator/libraries/router/routes/auth_routes.dart';
import 'package:construculator/libraries/router/routes/shell_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

class EnterPasswordPage extends StatefulWidget {
  final AppRouter router;
  final String email;

  const EnterPasswordPage({
    super.key,
    required this.router,
    required this.email,
  });

  @override
  State<EnterPasswordPage> createState() => _EnterPasswordPageState();
}

class _EnterPasswordPageState extends State<EnterPasswordPage> {
  final TextEditingController _passwordController = TextEditingController();
  bool _isPasswordVisible = false;
  bool _canPressContinue = false;
  List<String>? _passwordErrorList;

  void _togglePasswordVisibility() {
    setState(() {
      _isPasswordVisible = !_isPasswordVisible;
    });
  }

  @override
  void initState() {
    _passwordController.addListener(() {
      setState(() {
        _canPressContinue = _passwordController.text.isNotEmpty;
        _passwordErrorList = _passwordController.text.isEmpty
            ? [context.l10n.passwordRequiredError]
            : null;
      });
    });
    super.initState();
  }

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  void _onLoginButtonPressed(BuildContext context) {
    BlocProvider.of<EnterPasswordBloc>(context).add(
      EnterPasswordSubmitted(
        email: widget.email,
        password: _passwordController.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final typography = context.textTheme;
    final colors = context.colorTheme;
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: colors.pageBackground,
      appBar: AppBar(backgroundColor: colors.pageBackground, elevation: 0),
      body: BlocConsumer<EnterPasswordBloc, EnterPasswordState>(
        listener: (context, state) {
          if (state is EnterPasswordSubmitFailure) {
            final failure = state.failure;
            if (failure is AuthFailure) {
              CoreToast.showError(
                context,
                failure.errorType.localizedMessage(context),
                l10n.continueButton,
              );
            } else {
              CoreToast.showError(
                context,
                l10n.unexpectedErrorMessage,
                l10n.continueButton,
              );
            }
          }
          if (state is EnterPasswordSubmitSuccess) {
            _passwordController.clear();
            _passwordErrorList = null;
            // TODO: [CA-1700] Button sits under the navigation bar until CoreUI is fixed
            // https://ripplearc.youtrack.cloud/issue/CA-1700
            SuccessModal.show(
              context,
              message: l10n.loginSuccessMessage,
              onPressed: () {
                widget.router.navigate(shellRoute);
              },
              buttonLabel: l10n.continueButton,
            );
          }
        },
        builder: (context, state) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: ListView(
              children: [
                const SizedBox(height: 16),
                AuthHeader(
                  title: l10n.enterPasswordTitle,
                  description: l10n.enterPasswordDescription,
                  contact: widget.email,
                  onContactPressed: () => widget.router.pop(),
                ),
                const SizedBox(height: 24),
                CoreTextField(
                  key: const Key('login_password_field'),
                  controller: _passwordController,
                  obscureText: !_isPasswordVisible,
                  label: l10n.passwordLabel,
                  hintText: l10n.passwordHint,
                  suffix: IconButton(
                    icon: CoreIconWidget(
                      icon: _isPasswordVisible
                          ? CoreIcons.eye
                          : CoreIcons.eyeOff,
                      size: CoreSpacing.space6,
                      color: colors.iconDark,
                    ),
                    onPressed: () => _togglePasswordVisibility(),
                    tooltip: _isPasswordVisible
                        ? l10n.hidePasswordLabel
                        : l10n.showPasswordLabel,
                  ),
                  errorTextList: _passwordErrorList,
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () {
                      widget.router.pushNamed(fullForgotPasswordRoute);
                    },
                    child: Text(
                      l10n.forgotPasswordTitle,
                      style: typography.bodyLargeSemiBold.copyWith(
                        color: colors.textLink,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                CoreButton(
                  key: const Key('login_password_continue_button'),
                  onPressed: () => _onLoginButtonPressed(context),
                  isDisabled:
                      !_canPressContinue || state is EnterPasswordSubmitLoading,
                  centerAlign: true,
                  label: state is EnterPasswordSubmitLoading
                      ? l10n.loggingInButton
                      : l10n.continueButton,
                ),
                const SizedBox(height: 16),
              ],
            ),
          );
        },
      ),
    );
  }
}
