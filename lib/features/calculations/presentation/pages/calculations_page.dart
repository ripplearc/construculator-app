import 'dart:async';

import 'package:construculator/features/calculations/presentation/bloc/calculation_sessions_bloc/calculation_sessions_bloc.dart';
import 'package:construculator/features/calculations/presentation/widgets/calculation_session_actions_sheet.dart';
import 'package:construculator/features/calculations/presentation/widgets/calculation_session_rename_sheet.dart';
// TODO: [CA-1315] import the dialog from CoreUI once it has moved there.
// https://ripplearc.youtrack.cloud/issue/CA-1315
import 'package:construculator/features/estimation/presentation/widgets/confirmation_dialog.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:construculator/libraries/formatting/display_formatter.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:construculator/libraries/router/routes/calculator_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The Calculations tab: the phone's sessions in one section per day,
/// newest first, headed Today or by the date, each row reading what the
/// bloc hands over — the session's name, beside "Not finished" when it was
/// banked unfinished, or "Not finished" alone when there is no name (UX
/// Design Doc Section 1.6, term 2.19; Full Design Doc, "Detailed
/// Design"). A tap pushes the calculator route with the session id;
/// restoring the session there is not built.
///
/// A session has no project on this phone (Full Design Doc, "Sessions live
/// on the device"), so a row shows no project. When the watch fails after
/// a list was shown, the list stays under the load-failed message. The
/// search field above the list is a local query over those sessions, by
/// title or result text, and a search nothing matches says so with what was
/// typed (decision tree row 612; Full Design Doc, "Detailed Design", Apps);
/// there is no project filter. A long press on a row opens its actions,
/// Rename and Delete, and a swipe to the start deletes it too; both ways to
/// delete ask first. The rename sheet says itself that the store refused a
/// name; once the sheet is closed the page says it in a red Alert, as it does
/// for a delete the store refuses.
class CalculationsPage extends StatefulWidget {
  /// The router that pushes the calculator route.
  final AppRouter router;

  /// Creates the page over [router].
  const CalculationsPage({super.key, required this.router});

  @override
  State<CalculationsPage> createState() => _CalculationsPageState();
}

class _CalculationsPageState extends State<CalculationsPage> {
  final Set<CalculationSessionRenamed> _savesOfTheOpenSheet = Set.identity();

  Future<void> _open(CalculationSessionsBloc bloc, String sessionId) async {
    try {
      await widget.router.pushNamed(calculatorBaseRoute, arguments: sessionId);
    } finally {
      // The tab, and its bloc, may be gone by the time the route is left.
      if (!bloc.isClosed) bloc.add(const CalculationSessionOpenEnded());
    }
  }

  void _showAlert(BuildContext context, String body, {String? title}) {
    // The Alert would sit behind the keyboard of an open rename sheet.
    FocusManager.instance.primaryFocus?.unfocus();
    CoreToast.showError(context, body, context.l10n.closeLabel, title: title);
  }

  Future<void> _rename(CalculationSessionRow row) async {
    await CalculationSessionRenameSheet.show(
      context,
      bloc: context.read<CalculationSessionsBloc>(),
      sessionId: row.sessionId,
      currentName: row.name ?? '',
      onSaveSent: _savesOfTheOpenSheet.add,
    );
    _savesOfTheOpenSheet.clear();
  }

  void _onStateChanged(BuildContext context, CalculationSessionsState state) {
    switch (state) {
      case CalculationSessionsOpening(:final sessionId):
        unawaited(_open(context.read<CalculationSessionsBloc>(), sessionId));
      case CalculationSessionsRenameEnded(
            outcome: CalculationSessionRenameOutcome.failed,
            :final request,
          )
          when !_savesOfTheOpenSheet.contains(request):
        _showAlert(
          context,
          context.l10n.calculationsRenameFailedLateBody,
          title: context.l10n.calculationsRenameFailedTitle,
        );
      case CalculationSessionsDeleteFailed(:final name):
        _showAlert(context, context.l10n.calculationsDeleteFailed(name));
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<CalculationSessionsBloc, CalculationSessionsState>(
      listener: _onStateChanged,
      builder: (context, state) {
        final days = state.days;
        final failed = state is CalculationSessionsError;
        if (days == null) {
          return failed
              ? Center(
                  key: const Key('calculations_error'),
                  child: Padding(
                    padding: const EdgeInsets.all(CoreSpacing.space6),
                    child: CoreInlineErrorRow(
                      message: context.l10n.calculationsLoadError,
                    ),
                  ),
                )
              : const Center(
                  key: Key('calculations_loading'),
                  child: CoreLoadingIndicator(),
                );
        }
        if (days.isEmpty && !failed && state.query.isEmpty) {
          return _Message(
            key: const Key('calculations_empty'),
            title: context.l10n.calculationsEmptyTitle,
            text: context.l10n.calculationsEmptyBody,
          );
        }
        final noMatch = days.isEmpty && state.query.isNotEmpty
            ? _Message(
                key: const Key('calculations_no_match'),
                text: context.l10n.calculationsSearchNoMatch(state.query),
                liveRegion: true,
              )
            : null;
        return Column(
          children: [
            const _SearchField(),
            Expanded(
              child: noMatch != null && !failed
                  ? noMatch
                  : ListView(
                      key: const Key('calculations_list'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: CoreSpacing.space2,
                        vertical: CoreSpacing.space4,
                      ),
                      children: [
                        if (failed)
                          Padding(
                            key: const Key('calculations_stale_error'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: CoreSpacing.space2,
                            ),
                            child: CoreInlineErrorRow(
                              message: context.l10n.calculationsLoadError,
                            ),
                          ),
                        ?noMatch,
                        for (final day in days)
                          _DaySection(
                            key: ValueKey(day.day),
                            day: day,
                            onRename: _rename,
                          ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      CoreSpacing.space4,
      CoreSpacing.space4,
      CoreSpacing.space4,
      0,
    ),
    child: CoreSearchBox(
      key: const Key('calculations_search'),
      hintText: context.l10n.calculationsSearchHint,
      clearSemanticLabel: context.l10n.calculationsSearchClear,
      onChanged: (query) => context.read<CalculationSessionsBloc>().add(
        CalculationSessionsSearchChanged(query),
      ),
    ),
  );
}

class _Message extends StatelessWidget {
  final String? title;
  final String text;
  final bool liveRegion;

  const _Message({
    super.key,
    this.title,
    required this.text,
    this.liveRegion = false,
  });

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(CoreSpacing.space6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: CoreSpacing.space2,
        children: [
          if (title case final title?)
            Text(
              title,
              textAlign: TextAlign.center,
              style: context.textTheme.titleMediumSemiBold.copyWith(
                color: context.colorTheme.textHeadline,
              ),
            ),
          Semantics(
            liveRegion: liveRegion,
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: context.textTheme.bodyMediumRegular.copyWith(
                color: context.colorTheme.textBody,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _DaySection extends StatelessWidget {
  final CalculationSessionDay day;
  final ValueChanged<CalculationSessionRow> onRename;

  const _DaySection({super.key, required this.day, required this.onRename});

  String _heading(BuildContext context) => switch (day.label) {
    CalculationDayLabel.today => context.l10n.calculationsDayToday,
    CalculationDayLabel.date => DisplayFormatter.formatDate(
      day.day,
      pattern: 'yMMMd',
      locale: Localizations.localeOf(context).toString(),
    ),
  };

  @override
  Widget build(BuildContext context) => Column(
    key: Key('calculations_day_${day.day.toIso8601String().substring(0, 10)}'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(
          CoreSpacing.space2,
          CoreSpacing.space4,
          CoreSpacing.space2,
          CoreSpacing.space2,
        ),
        child: Semantics(
          header: true,
          child: Text(
            _heading(context),
            style: context.textTheme.titleMediumSemiBold.copyWith(
              color: context.colorTheme.textHeadline,
            ),
          ),
        ),
      ),
      for (final row in day.rows)
        _SessionRow(key: ValueKey(row.sessionId), row: row, onRename: onRename),
    ],
  );
}

class _SessionRow extends StatelessWidget {
  final CalculationSessionRow row;
  final ValueChanged<CalculationSessionRow> onRename;

  const _SessionRow({super.key, required this.row, required this.onRename});

  Future<void> _showActions(BuildContext context, String shownName) async {
    final action = await CalculationSessionActionsSheet.show(
      context,
      name: shownName,
    );
    if (!context.mounted) return;
    switch (action) {
      case CalculationSessionRowAction.rename:
        onRename(row);
      case CalculationSessionRowAction.delete:
        await _askToDelete(context, shownName);
      case null:
        break;
    }
  }

  Future<void> _askToDelete(BuildContext context, String shownName) async {
    final bloc = context.read<CalculationSessionsBloc>();
    final keepsSession = await ConfirmationDialog.show(
      context,
      title: context.l10n.calculationsDeleteTitle(shownName),
      body: TextSpan(text: context.l10n.calculationsDeleteBody),
      primaryLabel: context.l10n.calculationsDeleteCancel,
      secondaryLabel: context.l10n.calculationsDeleteAction,
      isSecondaryDestructive: true,
    );
    if (keepsSession == false) {
      bloc.add(CalculationSessionDeleted(row.sessionId, name: shownName));
    }
  }

  @override
  Widget build(BuildContext context) {
    final notFinished = context.l10n.calculationsSessionNotFinished;
    final (title, value) = switch (row) {
      CalculationSessionRow(:final name?, isNotFinished: true) => (
        name,
        notFinished,
      ),
      CalculationSessionRow(:final name?) => (name, null),
      CalculationSessionRow(name: null) => (notFinished, null),
    };
    return Dismissible(
      key: Key('calculation_session_${row.sessionId}'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        // The row slides back once the question is answered; a session the
        // store deleted leaves the list through the watch.
        await _askToDelete(context, title);
        return false;
      },
      background: Container(
        color: context.colorTheme.backgroundRedMid,
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsetsDirectional.only(end: CoreSpacing.space4),
        child: CoreIconWidget(
          icon: CoreIcons.delete,
          color: context.colorTheme.iconRed,
          size: CoreIconSize.size24,
        ),
      ),
      child: Semantics(
        customSemanticsActions: {
          CustomSemanticsAction(
            label: context.l10n.calculationsDeleteSemanticLabel(title),
          ): () =>
              unawaited(_askToDelete(context, title)),
        },
        child: GestureDetector(
          onLongPress: () => _showActions(context, title),
          child: CoreListRow(
            title: title,
            value: value,
            onTap: () => context.read<CalculationSessionsBloc>().add(
              CalculationSessionOpened(row.sessionId),
            ),
          ),
        ),
      ),
    );
  }
}
