part of 'markup_form_bloc.dart';

/// Base class for [MarkupFormBloc] events.
sealed class MarkupFormEvent extends Equatable {
  const MarkupFormEvent();

  @override
  List<Object?> get props => [];
}

/// The form opened.
class MarkupFormStarted extends MarkupFormEvent {
  const MarkupFormStarted({
    required this.markup,
    required this.request,
    required this.lines,
  });

  /// The markup saved on the estimate.
  final AppliedMarkup markup;

  /// The tab and field the form opens on.
  final MarkupFormRequest request;

  /// The cost lines of the estimate.
  final List<MarkupLine> lines;

  @override
  List<Object?> get props => [markup, request, lines];
}

/// A tab of the form was tapped.
class MarkupFormTabSelected extends MarkupFormEvent {
  const MarkupFormTabSelected(this.mode);

  /// The tab that was tapped.
  final MarkupMode mode;

  @override
  List<Object?> get props => [mode];
}

/// A field was tapped. A null [category] is the Overall field.
class MarkupFormFieldFocused extends MarkupFormEvent {
  const MarkupFormFieldFocused([this.category]);

  /// The category row, or null for the Overall field.
  final MarkupCategory? category;

  @override
  List<Object?> get props => [category];
}

/// A key of the pad was pressed: a digit `0` to `9` or `.`.
class MarkupFormKeyPressed extends MarkupFormEvent {
  const MarkupFormKeyPressed(this.key);

  /// The key.
  final String key;

  @override
  List<Object?> get props => [key];
}

/// The delete key was pressed.
class MarkupFormBackspacePressed extends MarkupFormEvent {
  const MarkupFormBackspacePressed();
}

/// A preset chip of the Overall tab was tapped.
class MarkupFormPresetTapped extends MarkupFormEvent {
  const MarkupFormPresetTapped(this.percent);

  /// The percentage on the chip.
  final int percent;

  @override
  List<Object?> get props => [percent];
}

/// The % or $ button of a field was tapped. A null [category] is the Overall
/// field.
class MarkupFormKindSelected extends MarkupFormEvent {
  const MarkupFormKindSelected(this.kind, [this.category]);

  /// What the field holds from now on.
  final MarkupFieldKind kind;

  /// The category row, or null for the Overall field.
  final MarkupCategory? category;

  @override
  List<Object?> get props => [kind, category];
}

/// The outlined button of the pad was pressed: the focused field is emptied.
class MarkupFormCleared extends MarkupFormEvent {
  const MarkupFormCleared();
}
