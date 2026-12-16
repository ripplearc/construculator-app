import 'dart:math' as math;

import 'package:construculator/features/estimation/presentation/widgets/confirmation_dialog.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:construculator/libraries/formatting/display_formatter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Guards a cost form sheet against closing by accident.
///
/// A tap on the dimmed background, the back arrow, a swipe down and the
/// phone's back gesture all arrive here as a blocked pop. The sheet turns off
/// its built-in swipe, which closes without asking, and this widget turns a
/// downward swipe into the same pop. A swipe counts when it starts on the sheet
/// above a form that does not scroll, or when it pulls a scrolling form down
/// past its top.
///
/// While the keyboard, or the app's own number pad, is up, the first of these
/// only closes it and keeps what was typed, even when nothing was typed (the
/// storyboard's CUJ 4 closing rules). After that, a sheet with something typed
/// in it asks "Discard this line?". Tapping outside the dialog, or the back
/// gesture on it, means keep editing.
///
/// While a save runs ([isSaveRunning]), a close that only closes the keyboard
/// or pad still does so at once. Any other close waits for the save to end and
/// then asks as above, so the user sees how the save ended first. If a dialog
/// of the form, such as the label prompt, is open by then, nothing more is
/// asked.
///
/// [B] is the form's bloc and [S] its state.
class DiscardLineGuard<B extends StateStreamable<S>, S> extends StatefulWidget {
  /// Whether [state] has something typed in it that closing would lose.
  final bool Function(S state) hasUnsavedChanges;

  /// The name the dialog shows for [state], empty when nothing was named yet.
  final String Function(S state) itemNameOf;

  /// Whether a save started from the form is still running in [state].
  final bool Function(S state) isSaveRunning;

  /// The total the line [state] edits has on the estimate, or null for a line
  /// that was never added. A total makes the question read "Discard changes?"
  /// and say the line stays at that total. Left out, the question is the one
  /// for a line that was never added.
  final double? Function(S state)? savedLineTotalOf;

  /// The default the user saved on this form in [state], or null when none
  /// was saved here. A default adds a second sentence that names it, such as
  /// "Your default is now $450.00." Left out, the body has one sentence.
  final double? Function(S state)? keptDefaultOf;

  /// Whether the app's own number pad is up. The phone's keyboard is read
  /// from the view insets; the pad leaves them at zero.
  final bool isOwnKeyboardUp;

  /// Called when the user answers Discard, just before the sheet closes.
  final VoidCallback? onDiscarded;

  final Widget child;

  const DiscardLineGuard({
    super.key,
    required this.hasUnsavedChanges,
    required this.itemNameOf,
    this.isSaveRunning = _neverRunning,
    this.savedLineTotalOf,
    this.keptDefaultOf,
    this.isOwnKeyboardUp = false,
    this.onDiscarded,
    required this.child,
  });

  static bool _neverRunning(Object? state) => false;

  @override
  State<DiscardLineGuard<B, S>> createState() => _DiscardLineGuardState<B, S>();
}

class _DiscardLineGuardState<B extends StateStreamable<S>, S>
    extends State<DiscardLineGuard<B, S>> {
  static const double _swipeDownVelocity = 700;
  static const double _pullDownDistance = 64;

  double _pulledDown = 0;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<B, S>(
      buildWhen: (previous, current) =>
          widget.hasUnsavedChanges(previous) !=
              widget.hasUnsavedChanges(current) ||
          widget.isSaveRunning(previous) != widget.isSaveRunning(current),
      builder: (context, state) {
        final isKeyboardUp = _isKeyboardUp(context);
        final isSaving = widget.isSaveRunning(state);
        return PopScope(
          canPop:
              !widget.hasUnsavedChanges(state) && !isKeyboardUp && !isSaving,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (isKeyboardUp) {
              FocusManager.instance.primaryFocus?.unfocus();
            } else if (isSaving) {
              _askAfterSave(context);
            } else {
              _askBeforeClosing(context, false);
            }
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: _onFormScrolled,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onVerticalDragEnd: (details) {
                if ((details.primaryVelocity ?? 0) > _swipeDownVelocity) {
                  Navigator.of(context).maybePop();
                }
              },
              child: widget.child,
            ),
          ),
        );
      },
    );
  }

  bool _onFormScrolled(ScrollNotification notification) {
    final isDragging = notification is ScrollUpdateNotification
        ? notification.dragDetails != null
        : notification is OverscrollNotification &&
              notification.dragDetails != null;
    final isClampedPullPastTop =
        notification is OverscrollNotification &&
        isDragging &&
        notification.overscroll < 0;
    final isBouncingPullPastTop =
        notification is ScrollUpdateNotification &&
        isDragging &&
        notification.metrics.pixels < 0;
    if (isClampedPullPastTop) {
      _pulledDown -= notification.overscroll;
    } else if (isBouncingPullPastTop) {
      _pulledDown = math.max(_pulledDown, -notification.metrics.pixels);
    } else if (notification is ScrollEndNotification) {
      final pulledPastTop = _pulledDown >= _pullDownDistance;
      _pulledDown = 0;
      if (pulledPastTop) Navigator.of(context).maybePop();
    }
    return false;
  }

  bool _isKeyboardUp(BuildContext context) =>
      MediaQuery.viewInsetsOf(context).bottom > 0 || widget.isOwnKeyboardUp;

  Future<void> _askAfterSave(BuildContext context) async {
    final bloc = context.read<B>();
    if (widget.isSaveRunning(bloc.state)) {
      await bloc.stream.firstWhere(
        (state) => !widget.isSaveRunning(state),
        orElse: () => bloc.state,
      );
    }
    if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) return;
    await _askBeforeClosing(context, _isKeyboardUp(context));
  }

  Future<void> _askBeforeClosing(
    BuildContext context,
    bool isKeyboardUp,
  ) async {
    if (isKeyboardUp) {
      FocusManager.instance.primaryFocus?.unfocus();
      return;
    }
    if (!widget.hasUnsavedChanges(context.read<B>().state)) {
      Navigator.of(context).pop();
      return;
    }
    final l10n = context.l10n;
    final state = context.read<B>().state;
    final name = widget.itemNameOf(state).trim();
    final savedTotal = widget.savedLineTotalOf?.call(state);
    final isEditing = savedTotal != null;
    final keptDefault = widget.keptDefaultOf?.call(state);
    final question = isEditing
        ? l10n.discardChangesDialogBody(
            name,
            DisplayFormatter.formatCurrency(savedTotal),
          )
        : name.isEmpty
        ? l10n.discardLineDialogBodyUnnamed
        : l10n.discardLineDialogBody(name);
    final keepEditing = await ConfirmationDialog.show(
      context,
      title: isEditing
          ? l10n.discardChangesDialogTitle
          : l10n.discardLineDialogTitle,
      body: TextSpan(
        text: switch (keptDefault) {
          null => question,
          final rate =>
            '$question ${l10n.discardLineKeptDefaultSentence(DisplayFormatter.formatCurrency(rate))}',
        },
      ),
      secondaryLabel: l10n.discardLineDiscardButton,
      primaryLabel: l10n.discardLineKeepEditingButton,
    );
    if (keepEditing == false && context.mounted) {
      widget.onDiscarded?.call();
      Navigator.of(context).pop();
    }
  }
}
