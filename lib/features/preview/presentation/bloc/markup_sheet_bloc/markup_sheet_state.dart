part of 'markup_sheet_bloc.dart';

/// The two heights of the Markup sheet.
enum MarkupSheetHeight {
  /// Chips, switch and the money sentence show.
  expanded,

  /// Only the header shows.
  collapsed,
}

/// The tab the markup form opens on, and where it puts the cursor.
class MarkupFormRequest extends Equatable {
  const MarkupFormRequest({
    required this.mode,
    this.fieldKind = MarkupFieldKind.percent,
    this.focusCategory,
    this.keptPerCategory = const {},
  });

  /// The tab to open on.
  final MarkupMode mode;

  /// What the Overall field holds when [mode] is Overall.
  final MarkupFieldKind fieldKind;

  /// The category row to focus when [mode] is Per category.
  final MarkupCategory? focusCategory;

  /// The per-category rates the account keeps, to start the rows from.
  final Map<MarkupCategory, MarkupRate> keptPerCategory;

  /// A copy that starts the rows from [rates].
  MarkupFormRequest withKept(Map<MarkupCategory, MarkupRate> rates) =>
      MarkupFormRequest(
        mode: mode,
        fieldKind: fieldKind,
        focusCategory: focusCategory,
        keptPerCategory: rates,
      );

  @override
  List<Object?> get props => [mode, fieldKind, focusCategory, keptPerCategory];
}

/// Base class for [MarkupSheetBloc] states.
sealed class MarkupSheetState extends Equatable {
  const MarkupSheetState();

  @override
  List<Object?> get props => [];
}

/// Before the sheet opened.
class MarkupSheetInitial extends MarkupSheetState {
  const MarkupSheetInitial();
}

/// While the estimate and its lines load.
class MarkupSheetLoading extends MarkupSheetState {
  const MarkupSheetLoading();
}

/// The estimate could not be loaded.
class MarkupSheetFailure extends MarkupSheetState {
  const MarkupSheetFailure(this.failure);

  /// Why the load failed.
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

/// The sheet with the estimate it follows.
class MarkupSheetLoaded extends MarkupSheetState {
  const MarkupSheetLoaded({
    required this.estimationId,
    required this.projectId,
    required this.markup,
    required this.showMarkup,
    required this.charge,
    required this.height,
    this.keptRates = KeptMarkupRates.none,
    this.message,
    this.formRequest,
  });

  /// The estimate the sheet works on.
  final String estimationId;

  /// The project the estimate belongs to.
  final String projectId;

  /// The markup saved on the estimate.
  final AppliedMarkup markup;

  /// Whether the markup shows as its own line.
  final bool showMarkup;

  /// The charge the saved markup gives.
  final MarkupCharge charge;

  /// The height of the sheet.
  final MarkupSheetHeight height;

  /// The rates the account keeps.
  final KeptMarkupRates keptRates;

  /// The blue message, or null when none shows.
  final MarkupMessage? message;

  /// The form to open, or null when none should open.
  final MarkupFormRequest? formRequest;

  /// The categories that have lines, in the fixed order.
  List<MarkupCategory> get categories => [
    for (final category in charge.categories)
      if (category.lines.isNotEmpty) category.category,
  ];

  /// The rate of each category that has lines, in the fixed order.
  Map<MarkupCategory, MarkupRate> get categoryRates => {
    for (final category in categories)
      category: markup.perCategory[category] ?? PercentMarkupRate.zero,
  };

  /// Whether the switch can be turned: it is off at 0%.
  bool get isSwitchEnabled => !markup.isNone;

  /// The chips of the Overall tab.
  List<OverallChip> get overallChips =>
      OverallChipsMapper.map(markup, kept: keptRates.overall);

  static const _keep = Object();

  /// A copy with the given fields replaced. Pass null for [message] or
  /// [formRequest] to clear it, and leave it out to keep it.
  MarkupSheetLoaded copyWith({
    AppliedMarkup? markup,
    bool? showMarkup,
    MarkupCharge? charge,
    MarkupSheetHeight? height,
    KeptMarkupRates? keptRates,
    Object? message = _keep,
    Object? formRequest = _keep,
  }) => MarkupSheetLoaded(
    estimationId: estimationId,
    projectId: projectId,
    markup: markup ?? this.markup,
    showMarkup: showMarkup ?? this.showMarkup,
    charge: charge ?? this.charge,
    height: height ?? this.height,
    keptRates: keptRates ?? this.keptRates,
    message: identical(message, _keep)
        ? this.message
        : message as MarkupMessage?,
    formRequest: identical(formRequest, _keep)
        ? this.formRequest
        : formRequest as MarkupFormRequest?,
  );

  @override
  List<Object?> get props => [
    estimationId,
    projectId,
    markup,
    showMarkup,
    charge,
    height,
    keptRates,
    message,
    formRequest,
  ];
}
