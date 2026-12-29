import 'dart:async';

import 'package:construculator/features/calculations/presentation/bloc/calculation_sessions_bloc/calculation_sessions_bloc.dart';
import 'package:construculator/features/calculations/presentation/widgets/calculation_session_rename_sheet.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:construculator/libraries/formatting/display_formatter.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:construculator/libraries/router/routes/calculator_routes.dart';
import 'package:flutter/material.dart';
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
/// there is no project filter. A long press on a row opens its rename
/// sheet; a name the store refuses is said in a red Alert.
class CalculationsPage extends StatelessWidget {
  /// The router that pushes the calculator route.
  final AppRouter router;

  /// Creates the page over [router].
  const CalculationsPage({super.key, required this.router});

  Future<void> _open(CalculationSessionsBloc bloc, String sessionId) async {
    try {
      await router.pushNamed(calculatorBaseRoute, arguments: sessionId);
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

  void _onStateChanged(BuildContext context, CalculationSessionsState state) {
    switch (state) {
      case CalculationSessionsOpening(:final sessionId):
        unawaited(_open(context.read<CalculationSessionsBloc>(), sessionId));
      case CalculationSessionsRenameEnded(
        outcome: CalculationSessionRenameOutcome.failed,
      ):
        _showAlert(
          context,
          context.l10n.calculationsRenameFailedBody,
          title: context.l10n.calculationsRenameFailedTitle,
        );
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
                        for (final day in days) _DaySection(day: day),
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

  const _DaySection({required this.day});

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
      for (final row in day.rows) _SessionRow(row: row),
    ],
  );
}

class _SessionRow extends StatelessWidget {
  final CalculationSessionRow row;

  const _SessionRow({required this.row});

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
    return GestureDetector(
      key: Key('calculation_session_${row.sessionId}'),
      onLongPress: () => CalculationSessionRenameSheet.show(
        context,
        bloc: context.read<CalculationSessionsBloc>(),
        sessionId: row.sessionId,
        currentName: row.name ?? '',
      ),
      child: CoreListRow(
        title: title,
        value: value,
        onTap: () => context.read<CalculationSessionsBloc>().add(
          CalculationSessionOpened(row.sessionId),
        ),
      ),
    );
  }
}
