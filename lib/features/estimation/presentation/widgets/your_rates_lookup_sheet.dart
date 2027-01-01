import 'dart:async';

import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/presentation/bloc/your_rates_bloc/your_rates_bloc.dart';
import 'package:construculator/features/estimation/presentation/helpers/other_method_suggestion.dart';
import 'package:construculator/features/estimation/presentation/helpers/your_rate_recency_label.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_header.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_search_field.dart';
import 'package:construculator/features/estimation/presentation/widgets/sheet_surface.dart';
import 'package:construculator/libraries/extensions/extensions.dart';
import 'package:construculator/libraries/formatting/display_formatter.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// "Look up a rate" sheet (Figma node `66342:169078`, "D3 ·
/// cuj6-equip-3job-lookup" on the "Estimate V2" canvas): search across the
/// contractor's own saved equipment rates, filtered to [method] so a
/// per-day rate can never land in an Amount field and vice versa.
///
/// Opens searched on [initialQuery], the equipment name typed in the form,
/// and selects the first row it lists (storyboard CUJ 6, frame "Lookup, your
/// own price"). An empty name lists every saved rate for the category, newest
/// first, so a rate is never hidden by a row cap before the pricing method
/// filter runs. When that first search cannot read Your rates, no row is
/// selected after Try again.
///
/// Selecting a result is a two-step flow, per the Figma spec: tapping a row
/// only selects it (leading check + highlighted fill); confirming — via the
/// "Use $X" button that appears once a selected row is on screen — is what
/// pops the sheet. Tapping the already-selected row again deselects it. A
/// search that leaves the selected row off screen hides the button, so it can
/// never apply a row the user cannot see.
///
/// The sheet keeps one tall height whatever the rows, with the Use button at
/// its foot above the home bar (storyboard CUJ 6 look-up frames). While the
/// keyboard is open, the header and the Use button stay in place and only
/// the rows scroll, as long as the search box still fits between them. On a
/// phone too short for that, the header scrolls with the rows, and when even
/// the Use button and the search box do not fit, the Use button scrolls too,
/// so the box being typed in stays in view and nothing overflows.
///
/// A YOUR RATES heading sits above the rows, and above the error row when the
/// phone cannot read Your rates. It is left out while the rates load and when
/// no row is listed.
///
/// When the phone cannot read Your rates, the sheet shows an error row with a
/// "Try again" button, and never says there are no saved rates (storyboard
/// CUJ 6, frame "Look-up, saved prices not read").
///
/// When a search matches no rate under [method] but matches rates under the
/// other method, the sheet says so and offers to show them (storyboard CUJ 6,
/// frame "A price on the other method"; Figma X3b and X6b). Tapping the
/// action calls [onSwitchMethod], keeps the typed words and lists the rates
/// of the other method; a lone match is selected.
///
/// TODO: [CA-1157](https://ripplearc.youtrack.cloud/issue/CA-1157) Search the sample cost file here once a real data source exists, with the YOUR RATES and FROM SAMPLE COST FILE headings and the "Not your own rates" notice under the sample group.
///
/// Returns the picked [YourRateEntry] via `Navigator.pop`, or null if
/// dismissed without confirming a selection.
class YourRatesLookupSheet extends StatefulWidget {
  /// The equipment name typed in the form, searched as the sheet opens.
  final String initialQuery;

  /// Restricts results to this pricing method — see the class doc comment.
  final EquipmentPricingMethod method;

  /// Called with the other pricing method when the user taps the action that
  /// shows the rates saved under it. The caller switches its own form to it.
  final ValueChanged<EquipmentPricingMethod> onSwitchMethod;

  /// Dates the "Used …" and "Saved …" line under each saved rate.
  final Clock clock;

  static const double _storyboardHeightRatio = 0.887;

  const YourRatesLookupSheet({
    super.key,
    required this.initialQuery,
    required this.method,
    required this.onSwitchMethod,
    required this.clock,
  });

  @override
  State<YourRatesLookupSheet> createState() => _YourRatesLookupSheetState();

  /// Opens this sheet in a [CoreQuickSheet] and returns the confirmed
  /// [YourRateEntry], or null if the sheet was dismissed without one.
  static Future<YourRateEntry?> show({
    required BuildContext context,
    required String initialQuery,
    required EquipmentPricingMethod method,
    required ValueChanged<EquipmentPricingMethod> onSwitchMethod,
    required Clock clock,
    required YourRatesBloc Function() blocFactory,
  }) {
    return CoreQuickSheet.show<YourRateEntry>(
      context: context,
      backgroundColor: sheetSurface(context),
      isFixedHeight: true,
      fixedHeightRatio: _storyboardHeightRatio,
      useSafeArea: true,
      child: BlocProvider<YourRatesBloc>(
        create: (_) => blocFactory(),
        child: YourRatesLookupSheet(
          initialQuery: initialQuery,
          method: method,
          onSwitchMethod: onSwitchMethod,
          clock: clock,
        ),
      ),
    );
  }
}

const _textInset = EdgeInsets.symmetric(horizontal: CoreSpacing.space2);

String _unitSuffix(BuildContext context, EquipmentPricingMethod method) =>
    method == EquipmentPricingMethod.day
    ? context.l10n.yourRatesDaySuffix
    : context.l10n.yourRatesJobSuffix;

class _YourRatesLookupSheetState extends State<YourRatesLookupSheet> {
  late final _searchController = TextEditingController(
    text: widget.initialQuery,
  );
  late EquipmentPricingMethod _method = widget.method;
  YourRateEntry? _selectedEntry;
  bool _hasOpeningSearchSettled = false;
  final _bodyKey = GlobalKey();
  final _headerKey = GlobalKey();
  final _searchRowKey = GlobalKey();
  final _footerKey = GlobalKey();
  double? _headerHeight;
  double? _searchRowHeight;
  double? _footerHeight;
  ({double height, double keyboardHeight})? _measuredBody;
  double _keyboardHeight = 0;
  bool _isSettlingAfterKeyboardGrew = false;

  @override
  void initState() {
    super.initState();
    _search(widget.initialQuery, immediate: true);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _search(String query, {bool immediate = false}) {
    context.read<YourRatesBloc>().add(
      YourRatesSearched(
        query,
        category: CostItemType.equipment,
        immediate: immediate,
      ),
    );
  }

  void _retry() {
    FocusScope.of(context).unfocus();
    _search(_searchController.text, immediate: true);
  }

  void _announceFailedRetry(BuildContext context) {
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        context.l10n.yourRatesLoadError,
        Directionality.of(context),
      ),
    );
  }

  void _selectFirstRowOfOpeningSearch(YourRatesState state) {
    if (_hasOpeningSearchSettled || state is YourRatesLoading) return;
    _hasOpeningSearchSettled = true;
    final firstEntry = _entriesOf(state).firstOrNull;
    if (firstEntry == null) return;
    setState(() => _selectedEntry = firstEntry);
  }

  void _measurePinnableParts(Duration _) {
    if (!mounted) return;
    final header = _headerKey.currentContext?.size?.height;
    final searchRow = _searchRowKey.currentContext?.size?.height;
    final footer = _footerKey.currentContext?.size?.height ?? _footerHeight;
    final bodyHeight = _bodyKey.currentContext?.size?.height;
    final body = bodyHeight == null
        ? _measuredBody
        : (height: bodyHeight, keyboardHeight: _keyboardHeight);
    if (header == _headerHeight &&
        searchRow == _searchRowHeight &&
        footer == _footerHeight &&
        body == _measuredBody) {
      _isSettlingAfterKeyboardGrew = false;
      return;
    }
    setState(() {
      _headerHeight = header;
      _searchRowHeight = searchRow;
      _footerHeight = footer;
      _measuredBody = body;
    });
  }

  void _keepSearchBoxInViewWhileTheKeyboardMoves(double keyboardHeight) {
    if (keyboardHeight > _keyboardHeight) _isSettlingAfterKeyboardGrew = true;
    _keyboardHeight = keyboardHeight;
    if (!_isSettlingAfterKeyboardGrew) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final searchRow = _searchRowKey.currentContext;
      if (!mounted || searchRow == null) return;
      unawaited(Scrollable.ensureVisible(searchRow));
    });
  }

  ({bool header, bool footer}) _pinnedParts({
    required double keyboardHeight,
    required bool hasFooter,
  }) {
    if (keyboardHeight == 0) return (header: true, footer: true);
    final body = _measuredBody;
    final header = _headerHeight;
    final searchRow = _searchRowHeight;
    final footer = hasFooter ? _footerHeight : 0.0;
    if (body == null || header == null || searchRow == null || footer == null) {
      return (header: false, footer: false);
    }
    final available = body.height + body.keyboardHeight - keyboardHeight;
    final footerAndSearchRow = footer + searchRow;
    return (
      header: header + footerAndSearchRow <= available,
      footer: footerAndSearchRow <= available,
    );
  }

  void _onRowTap(YourRateEntry entry) {
    setState(() {
      _selectedEntry = _selectedEntry?.id == entry.id ? null : entry;
    });
  }

  void _onConfirm(YourRateEntry entry) => Navigator.of(context).pop(entry);

  void _switchMethod(OtherMethodSuggestion suggestion, YourRatesState state) {
    widget.onSwitchMethod(suggestion.method);
    setState(() {
      _method = suggestion.method;
      _selectedEntry = _entriesOf(state).singleOrNull;
    });
  }

  List<YourRateEntry> _entriesOf(YourRatesState state) {
    final entries = switch (state) {
      YourRatesLoaded(:final recents) => recents,
      YourRatesSearchResults(:final results) => results,
      _ => const <YourRateEntry>[],
    };
    return entries.where((e) => e.equipmentMethod == _method).toList();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocConsumer<YourRatesBloc, YourRatesState>(
      listenWhen: (previous, current) =>
          !_hasOpeningSearchSettled ||
          (previous is YourRatesRetrying && current is YourRatesError),
      listener: (context, state) {
        if (_hasOpeningSearchSettled) {
          _announceFailedRetry(context);
        } else {
          _selectFirstRowOfOpeningSearch(state);
        }
      },
      builder: (context, state) {
        final entries = _entriesOf(state);
        final selected = entries
            .where((entry) => entry.id == _selectedEntry?.id)
            .firstOrNull;
        final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;
        WidgetsBinding.instance.addPostFrameCallback(_measurePinnableParts);
        _keepSearchBoxInViewWhileTheKeyboardMoves(keyboardHeight);
        final header = KeyedSubtree(
          key: _headerKey,
          child: SheetHeader(title: l10n.yourRatesLookupTitle),
        );
        final footer = selected == null
            ? null
            : _useButtonFooter(context, selected);
        final pinned = _pinnedParts(
          keyboardHeight: keyboardHeight,
          hasFooter: footer != null,
        );
        return Padding(
          padding: EdgeInsets.only(bottom: keyboardHeight),
          child: Column(
            key: _bodyKey,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (pinned.header) header,
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!pinned.header) header,
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          CoreSpacing.space3,
                          0,
                          CoreSpacing.space3,
                          CoreSpacing.space4,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              key: _searchRowKey,
                              padding: _textInset,
                              child: SheetSearchField(
                                controller: _searchController,
                                hintText: context.l10n.yourRatesSearchHint,
                                onChanged: _search,
                              ),
                            ),
                            const SizedBox(height: CoreSpacing.space4),
                            if (entries.isNotEmpty || _isReadError(state))
                              _yourRatesHeading(context),
                            _results(context, state, entries, selected),
                          ],
                        ),
                      ),
                      if (footer != null && !pinned.footer) footer,
                    ],
                  ),
                ),
              ),
              if (footer != null && pinned.footer) footer,
            ],
          ),
        );
      },
    );
  }

  Widget _useButtonFooter(BuildContext context, YourRateEntry selected) =>
      Column(
        key: _footerKey,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CoreDivider(),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: CoreSpacing.space5,
              vertical: CoreSpacing.space4,
            ),
            child: CoreButton(
              key: const Key('your_rates_use_button'),
              label: context.l10n.yourRatesUseButtonLabel(
                DisplayFormatter.currency.format(selected.rate.amount),
                _unitSuffix(context, _method),
              ),
              onPressed: () => _onConfirm(selected),
            ),
          ),
        ],
      );

  bool _isReadError(YourRatesState state) =>
      state is YourRatesError || state is YourRatesRetrying;

  Widget _yourRatesHeading(BuildContext context) => Padding(
    key: const Key('your_rates_heading'),
    padding: const EdgeInsets.all(CoreSpacing.space2),
    child: SheetGroupHeading(context.l10n.yourRatesName),
  );

  Widget _results(
    BuildContext context,
    YourRatesState state,
    List<YourRateEntry> entries,
    YourRateEntry? selected,
  ) {
    final l10n = context.l10n;
    if (state is YourRatesLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: CoreSpacing.space6),
        child: CoreLoadingIndicator(),
      );
    }
    if (_isReadError(state)) {
      return Padding(
        padding: _textInset.copyWith(top: CoreSpacing.space1),
        child: CoreInlineErrorRow(
          key: const Key('your_rates_load_error'),
          message: l10n.yourRatesLoadError,
          actionLabel: l10n.yourRatesTryAgain,
          actionKey: const Key('your_rates_try_again_button'),
          onAction: _retry,
          isActionDisabled: state is YourRatesRetrying,
        ),
      );
    }
    if (entries.isEmpty) {
      final query = _searchController.text;
      final suggestion =
          query.trim().isNotEmpty && state is YourRatesSearchResults
          ? OtherMethodSuggestion.from(state.results, active: _method)
          : null;
      if (suggestion != null) {
        return _OtherMethodNotice(
          message: suggestion.message(l10n, query: query),
          actionLabel: suggestion.actionLabel(l10n),
          onAction: () => _switchMethod(suggestion, state),
        );
      }
      return Padding(
        key: const Key('your_rates_empty_state'),
        padding: _textInset.copyWith(
          top: CoreSpacing.space6,
          bottom: CoreSpacing.space6,
        ),
        child: Text(
          query.isEmpty
              ? l10n.yourRatesEmptyState
              : l10n.yourRatesNoMatchState(query),
          textAlign: TextAlign.center,
          style: context.textTheme.bodyMediumRegular.copyWith(
            color: context.colorTheme.textBody,
          ),
        ),
      );
    }
    return ListView.separated(
      key: const Key('your_rates_results_list'),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(height: CoreSpacing.space3),
      itemBuilder: (context, index) {
        final entry = entries[index];
        final recency = entry.recencyLabel(
          context.l10n,
          now: widget.clock.now(),
        );
        final value = DisplayFormatter.currency.format(entry.rate.amount);
        final unit = _unitSuffix(context, _method);
        return CoreListRow.selectable(
          key: Key('your_rate_row_${entry.id}'),
          title: entry.itemName,
          subtitle: recency,
          value: value,
          unit: unit,
          selected: entry.id == selected?.id,
          onTap: () => _onRowTap(entry),
        );
      },
    );
  }
}

class _OtherMethodNotice extends StatelessWidget {
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  const _OtherMethodNotice({
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: const Key('your_rates_other_method_notice'),
      padding: const EdgeInsets.fromLTRB(
        // TODO: [CA-1285](https://ripplearc.youtrack.cloud/issue/CA-1285) Use CoreUI's 18 spacing token once it exists.
        18,
        CoreSpacing.space5,
        18,
        0,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: context.textTheme.bodyLargeRegular.copyWith(
              color: context.colorTheme.textBody,
            ),
          ),
          const SizedBox(height: CoreSpacing.space3),
          _TextActionButton(
            key: const Key('your_rates_other_method_action'),
            label: actionLabel,
            textStyle: context.textTheme.bodyLargeSemiBold,
            onTap: onAction,
          ),
        ],
      ),
    );
  }
}

class _TextActionButton extends StatelessWidget {
  final String label;
  final TextStyle textStyle;
  final VoidCallback onTap;

  const _TextActionButton({
    super.key,
    required this.label,
    required this.textStyle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          alignment: Alignment.center,
          child: Text(
            label,
            style: textStyle.copyWith(color: context.colorTheme.textLink),
          ),
        ),
      ),
    );
  }
}
