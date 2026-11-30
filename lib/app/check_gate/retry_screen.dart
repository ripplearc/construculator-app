import 'package:construculator/app/check_gate/check_gate_bloc.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The screen the app shows while the sign-in check is blocked.
///
/// It offers Retry and Sign out, and after two failed retries or a hung run
/// also "Erase all data on this phone", which first asks for a confirmation
/// that names what is lost. Retry, Sign out and the confirmed Erase only send
/// an event, and the gate bloc decides what happens. Opening and cancelling the
/// confirmation is local to the screen.
class RetryScreen extends StatefulWidget {
  /// What the screen shows.
  final CheckGateBlocked state;

  /// A retry screen for [state].
  const RetryScreen({super.key, required this.state});

  @override
  State<RetryScreen> createState() => _RetryScreenState();
}

class _RetryScreenState extends State<RetryScreen> {
  bool _isConfirmingErase = false;

  void _setConfirmingErase({required bool value}) =>
      setState(() => _isConfirmingErase = value);

  @override
  void didUpdateWidget(RetryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.canErase && !widget.state.canErase) {
      _isConfirmingErase = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.colorTheme.pageBackground,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(CoreSpacing.space6),
            child: _body(),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (widget.state.isWorking) {
      return _content(
        title: context.l10n.retryScreenBusyTitle,
        children: const [CoreLoadingIndicator()],
      );
    }
    return _isConfirmingErase ? _eraseConfirmation() : _actions();
  }

  Widget _actions() {
    final bloc = context.read<CheckGateBloc>();
    return _content(
      title: context.l10n.retryScreenTitle,
      body: context.l10n.retryScreenBody,
      error: widget.state.hasSignOutError
          ? context.l10n.retryScreenSignOutError
          : null,
      children: [
        CoreButton(
          key: const Key('retry_button'),
          label: context.l10n.retryScreenRetryButton,
          fullWidth: true,
          onPressed: () => bloc.add(const CheckGateRetryPressed()),
        ),
        CoreButton(
          key: const Key('sign_out_button'),
          label: context.l10n.retryScreenSignOutButton,
          variant: CoreButtonVariant.secondary,
          fullWidth: true,
          onPressed: () => bloc.add(const CheckGateSignOutPressed()),
        ),
        if (widget.state.canErase)
          CoreButton(
            key: const Key('erase_button'),
            label: context.l10n.retryScreenEraseButton,
            variant: CoreButtonVariant.secondary,
            fullWidth: true,
            onPressed: () => _setConfirmingErase(value: true),
          ),
      ],
    );
  }

  Widget _eraseConfirmation() {
    final bloc = context.read<CheckGateBloc>();
    return _content(
      title: context.l10n.eraseConfirmTitle,
      body: context.l10n.eraseConfirmBody,
      children: [
        CoreButton(
          key: const Key('erase_confirm_button'),
          label: context.l10n.eraseConfirmButton,
          fullWidth: true,
          onPressed: () {
            _setConfirmingErase(value: false);
            bloc.add(const CheckGateErasePressed());
          },
        ),
        CoreButton(
          key: const Key('erase_cancel_button'),
          label: context.l10n.eraseCancelButton,
          variant: CoreButtonVariant.secondary,
          fullWidth: true,
          onPressed: () => _setConfirmingErase(value: false),
        ),
      ],
    );
  }

  Widget _content({
    required String title,
    String? body,
    String? error,
    required List<Widget> children,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: CoreSpacing.space3,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: context.textTheme.headlineMediumSemiBold.copyWith(
              color: context.colorTheme.textHeadline,
            ),
          ),
        ),
        if (body != null)
          Text(
            body,
            textAlign: TextAlign.center,
            style: context.textTheme.bodyMediumRegular.copyWith(
              color: context.colorTheme.textBody,
            ),
          ),
        if (error != null)
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              key: const Key('retry_screen_sign_out_error'),
              textAlign: TextAlign.center,
              style: context.textTheme.bodyMediumRegular.copyWith(
                color: context.colorTheme.textError,
              ),
            ),
          ),
        const SizedBox(height: CoreSpacing.space1),
        ...children,
      ],
    );
  }
}
