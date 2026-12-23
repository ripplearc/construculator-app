part of 'markup_sheet_bloc.dart';

/// Base class for [MarkupSheetBloc] events.
sealed class MarkupSheetEvent extends Equatable {
  const MarkupSheetEvent();

  @override
  List<Object?> get props => [];
}

/// The sheet opened for an estimate.
class MarkupSheetStarted extends MarkupSheetEvent {
  const MarkupSheetStarted(this.estimationId);

  /// The estimate the sheet works on.
  final String estimationId;

  @override
  List<Object?> get props => [estimationId];
}

/// The header or the grab handle was tapped.
class MarkupSheetHeightToggled extends MarkupSheetEvent {
  const MarkupSheetHeightToggled();
}

/// A drag ended and the sheet snapped to [height].
class MarkupSheetHeightSet extends MarkupSheetEvent {
  const MarkupSheetHeightSet(this.height);

  /// The height the sheet snapped to.
  final MarkupSheetHeight height;

  @override
  List<Object?> get props => [height];
}

/// A percentage chip was tapped.
class MarkupPercentChipTapped extends MarkupSheetEvent {
  const MarkupPercentChipTapped(this.percent);

  /// The percentage on the chip.
  final double percent;

  @override
  List<Object?> get props => [percent];
}

/// The "$ amount" chip was tapped.
class MarkupAmountChipTapped extends MarkupSheetEvent {
  const MarkupAmountChipTapped();
}

/// The "Other %" chip was tapped.
class MarkupOtherPercentChipTapped extends MarkupSheetEvent {
  const MarkupOtherPercentChipTapped();
}

/// A category chip was tapped.
class MarkupCategoryChipTapped extends MarkupSheetEvent {
  const MarkupCategoryChipTapped(this.category);

  /// The category on the chip.
  final MarkupCategory category;

  @override
  List<Object?> get props => [category];
}

/// The Overall button was tapped.
class MarkupOverallTabTapped extends MarkupSheetEvent {
  const MarkupOverallTabTapped();
}

/// The Per category button was tapped.
class MarkupPerCategoryTabTapped extends MarkupSheetEvent {
  const MarkupPerCategoryTabTapped();
}

/// The switch "Show markup as its own line" was tapped.
class MarkupSwitchTapped extends MarkupSheetEvent {
  const MarkupSwitchTapped(this.showMarkup);

  /// The value the switch moves to.
  final bool showMarkup;

  @override
  List<Object?> get props => [showMarkup];
}

/// The link of the blue message was tapped.
class MarkupMessageLinkTapped extends MarkupSheetEvent {
  const MarkupMessageLinkTapped();
}

/// The blue message was closed.
///
/// Only the message that was showing at the tap closes, so a newer message,
/// such as the one a link just caused, stays.
class MarkupMessageClosed extends MarkupSheetEvent {
  const MarkupMessageClosed(this.message);

  /// The message that was showing when the X was tapped.
  final MarkupMessage message;

  @override
  List<Object?> get props => [message];
}

/// Apply was tapped in the markup form.
class MarkupFormApplied extends MarkupSheetEvent {
  const MarkupFormApplied(this.markup);

  /// The markup the form applies.
  final AppliedMarkup markup;

  @override
  List<Object?> get props => [markup];
}

/// The markup form closed without Apply.
class MarkupFormDismissed extends MarkupSheetEvent {
  const MarkupFormDismissed({this.unapplied});

  /// What was typed, or null when nothing differs from the applied markup.
  final AppliedMarkup? unapplied;

  @override
  List<Object?> get props => [unapplied];
}

// TODO: [CA-1504] Add this from the Preview page once it holds the sheet.
// https://ripplearc.youtrack.cloud/issue/CA-1504
/// The user left Preview, with Back or "Continue to send". A sheet over the
/// page, the app in the background and the app being killed are not leaving.
class MarkupSheetLeft extends MarkupSheetEvent {
  const MarkupSheetLeft();
}
