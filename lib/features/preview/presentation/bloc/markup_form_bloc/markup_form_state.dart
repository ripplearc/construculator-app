part of 'markup_form_bloc.dart';

/// What one field of the form holds. Both texts are kept, so a tap on % and
/// then $ shows the amount that was typed.
class MarkupFieldDraft extends Equatable {
  const MarkupFieldDraft({
    this.kind = MarkupFieldKind.percent,
    this.percentText = '',
    this.amountText = '',
  });

  /// Whether the field shows a percentage or a dollar amount.
  final MarkupFieldKind kind;

  /// The percentage as typed.
  final String percentText;

  /// The dollar amount as typed.
  final String amountText;

  /// The text of the kind the field shows.
  String get text => kind == MarkupFieldKind.percent ? percentText : amountText;

  /// The rate the text gives. An empty field counts as zero.
  MarkupRate get rate => kind == MarkupFieldKind.percent
      ? PercentMarkupRate(
          (MarkupFieldValidator.percentTenths(percentText) ?? 0) / 10,
        )
      : AmountMarkupRate(MarkupFieldValidator.amountCents(amountText) ?? 0);

  /// A copy with the text of the shown kind replaced.
  MarkupFieldDraft withText(String text) => kind == MarkupFieldKind.percent
      ? MarkupFieldDraft(kind: kind, percentText: text, amountText: amountText)
      : MarkupFieldDraft(
          kind: kind,
          percentText: percentText,
          amountText: text,
        );

  /// A copy that shows [kind].
  MarkupFieldDraft withKind(MarkupFieldKind kind) => MarkupFieldDraft(
    kind: kind,
    percentText: percentText,
    amountText: amountText,
  );

  @override
  List<Object?> get props => [kind, percentText, amountText];
}

/// The markup form: the values of both tabs and the charge they give.
class MarkupFormState extends Equatable {
  const MarkupFormState({
    this.mode = MarkupMode.overall,
    this.overall = const MarkupFieldDraft(),
    this.rows = const {},
    this.focus,
    this.isFocusOnOverall = false,
    this.replacesOnNextKey = false,
    this.hint,
    this.charge = const MarkupCharge(categories: []),
    this.initial = AppliedMarkup.none,
  });

  /// The tab that shows.
  final MarkupMode mode;

  /// The Overall field.
  final MarkupFieldDraft overall;

  /// One row for each category that has lines, in the fixed order.
  final Map<MarkupCategory, MarkupFieldDraft> rows;

  /// The category row with focus.
  final MarkupCategory? focus;

  /// Whether the Overall field has focus.
  final bool isFocusOnOverall;

  /// Whether the value of the focused field is selected, so the next key
  /// replaces it.
  final bool replacesOnNextKey;

  /// Why the last key was refused, or null.
  final MarkupFieldHint? hint;

  /// The charge the typed values give.
  final MarkupCharge charge;

  /// The markup the form opened with.
  final AppliedMarkup initial;

  /// The categories that have a row.
  List<MarkupCategory> get categories => rows.keys.toList();

  /// The charge of each category that has a row.
  Map<MarkupCategory, MarkupCategoryCharge> get categoryCharges => {
    for (final charge in this.charge.categories)
      if (rows.containsKey(charge.category)) charge.category: charge,
  };

  /// The fields of the tab that shows.
  List<MarkupFieldDraft> get visibleFields =>
      mode == MarkupMode.overall ? [overall] : rows.values.toList();

  /// Whether Apply answers taps: no visible field is empty.
  bool get canApply => visibleFields.every((field) => field.text.isNotEmpty);

  /// The markup Apply saves.
  ///
  /// Per category with every row at zero is the same as no markup, so it
  /// saves Overall at 0%.
  AppliedMarkup get applied {
    if (mode == MarkupMode.overall) {
      return initial.copyWith(
        mode: MarkupMode.overall,
        lastOverall: overall.rate,
      );
    }
    final perCategory = {
      for (final entry in rows.entries) entry.key: entry.value.rate,
    };
    final everyRowIsZero = perCategory.values.every((rate) => rate.isZero);
    return everyRowIsZero
        ? initial.copyWith(
            mode: MarkupMode.overall,
            lastOverall: PercentMarkupRate.zero,
            perCategory: perCategory,
          )
        : initial.copyWith(
            mode: MarkupMode.perCategory,
            perCategory: perCategory,
          );
  }

  /// A copy with the given fields replaced. Pass null for [focus] or [hint]
  /// to clear it, and leave it out to keep it.
  MarkupFormState copyWith({
    MarkupMode? mode,
    MarkupFieldDraft? overall,
    Map<MarkupCategory, MarkupFieldDraft>? rows,
    Object? focus = _keep,
    bool? isFocusOnOverall,
    bool? replacesOnNextKey,
    Object? hint = _keep,
    MarkupCharge? charge,
  }) => MarkupFormState(
    mode: mode ?? this.mode,
    overall: overall ?? this.overall,
    rows: rows ?? this.rows,
    focus: identical(focus, _keep) ? this.focus : focus as MarkupCategory?,
    isFocusOnOverall: isFocusOnOverall ?? this.isFocusOnOverall,
    replacesOnNextKey: replacesOnNextKey ?? this.replacesOnNextKey,
    hint: identical(hint, _keep) ? this.hint : hint as MarkupFieldHint?,
    charge: charge ?? this.charge,
    initial: initial,
  );

  static const _keep = Object();

  @override
  List<Object?> get props => [
    mode,
    overall,
    rows,
    focus,
    isFocusOnOverall,
    replacesOnNextKey,
    hint,
    charge,
    initial,
  ];
}
