import 'package:construculator/features/preview/domain/calculators/markup_charge_calculator.dart';
import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_charge_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/features/preview/domain/mappers/applied_markup_mapper.dart';
import 'package:construculator/features/preview/domain/validators/markup_field_validator.dart';
import 'package:construculator/features/preview/presentation/bloc/markup_sheet_bloc/markup_sheet_bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'markup_form_event.dart';
part 'markup_form_state.dart';

/// Runs the markup form: the rate field of Overall, one row for each
/// category, and the total that follows every key.
///
/// Each tab keeps its own values while the form is open, and a typed dollar
/// amount survives a tap on % and then $. The estimate changes only when the
/// sheet applies [MarkupFormState.applied], so closing the form drops what
/// was typed.
class MarkupFormBloc extends Bloc<MarkupFormEvent, MarkupFormState> {
  final MarkupChargeCalculator _calculator;
  List<MarkupLine> _lines = const [];

  MarkupFormBloc({this._calculator = const MarkupChargeCalculator()})
    : super(const MarkupFormState()) {
    on<MarkupFormStarted>(_onStarted);
    on<MarkupFormTabSelected>(_onTabSelected);
    on<MarkupFormFieldFocused>(_onFieldFocused);
    on<MarkupFormKeyPressed>(_onKeyPressed);
    on<MarkupFormBackspacePressed>(_onBackspacePressed);
    on<MarkupFormCleared>(_onCleared);
    on<MarkupFormPresetTapped>(_onPresetTapped);
    on<MarkupFormKindSelected>(_onKindSelected);
  }

  void _onStarted(MarkupFormStarted event, Emitter<MarkupFormState> emit) {
    _lines = event.lines;
    final categories = {for (final line in event.lines) line.category};
    final rows = {
      for (final category in MarkupCategory.values)
        if (categories.contains(category))
          category: _rowFor(event.markup, category),
    };
    final request = event.request;
    final focusCategory = request.mode == MarkupMode.perCategory
        ? request.focusCategory
        : null;
    final overall = _overallFor(event.markup, request);
    final opened = MarkupFormState(
      mode: request.mode,
      overall: overall,
      rows: rows,
      focus: focusCategory,
      isFocusOnOverall: request.mode == MarkupMode.overall,
      replacesOnNextKey: true,
      initial: event.markup,
    );
    emit(_withCharge(opened));
  }

  MarkupFieldDraft _overallFor(
    AppliedMarkup markup,
    MarkupFormRequest request,
  ) {
    final saved = markup.overallRateInUse;
    final draft = switch (saved) {
      PercentMarkupRate() => MarkupFieldDraft(
        percentText: _percentText(saved.percent),
      ),
      AmountMarkupRate() => MarkupFieldDraft(
        kind: MarkupFieldKind.amount,
        amountText: _amountText(saved.cents),
      ),
      null => const MarkupFieldDraft(percentText: '0'),
    };
    return request.mode == MarkupMode.overall
        ? draft.withKind(request.fieldKind)
        : draft;
  }

  // TODO: [CA-1580] start the rows from the per-category rates the account keeps before falling back to 0% https://ripplearc.youtrack.cloud/issue/CA-1580
  MarkupFieldDraft _rowFor(AppliedMarkup markup, MarkupCategory category) {
    final rate = markup.rowRateOf(category);
    return switch (rate) {
      PercentMarkupRate() => MarkupFieldDraft(
        percentText: _percentText(rate.percent),
      ),
      AmountMarkupRate() => MarkupFieldDraft(
        kind: MarkupFieldKind.amount,
        amountText: _amountText(rate.cents),
      ),
    };
  }

  void _onTabSelected(
    MarkupFormTabSelected event,
    Emitter<MarkupFormState> emit,
  ) {
    emit(
      _withCharge(
        state.copyWith(
          mode: event.mode,
          focus: null,
          isFocusOnOverall: false,
          replacesOnNextKey: true,
          hint: null,
        ),
      ),
    );
  }

  void _onFieldFocused(
    MarkupFormFieldFocused event,
    Emitter<MarkupFormState> emit,
  ) {
    final field = _fieldAt(state, event.category);
    emit(
      state.copyWith(
        focus: event.category,
        isFocusOnOverall: event.category == null,
        replacesOnNextKey: field != null,
        hint: null,
      ),
    );
  }

  void _onKeyPressed(
    MarkupFormKeyPressed event,
    Emitter<MarkupFormState> emit,
  ) {
    final field = _focusedField(state);
    if (field == null) return;
    final edit = MarkupFieldValidator.insert(
      current: field.text,
      key: event.key,
      kind: field.kind,
      replacesAll: state.replacesOnNextKey,
    );
    emit(
      _withCharge(
        _replaceFocused(
          state.copyWith(replacesOnNextKey: false, hint: edit.hint),
          field.withText(edit.text),
        ),
      ),
    );
  }

  void _onBackspacePressed(
    MarkupFormBackspacePressed event,
    Emitter<MarkupFormState> emit,
  ) {
    final field = _focusedField(state);
    if (field == null) return;
    final text = state.replacesOnNextKey
        ? ''
        : MarkupFieldValidator.deleteLast(field.text);
    emit(
      _withCharge(
        _replaceFocused(
          state.copyWith(replacesOnNextKey: false, hint: null),
          field.withText(text),
        ),
      ),
    );
  }

  void _onCleared(MarkupFormCleared event, Emitter<MarkupFormState> emit) {
    final field = _focusedField(state);
    if (field == null) return;
    emit(
      _withCharge(
        _replaceFocused(
          state.copyWith(replacesOnNextKey: false, hint: null),
          field.withText(''),
        ),
      ),
    );
  }

  void _onPresetTapped(
    MarkupFormPresetTapped event,
    Emitter<MarkupFormState> emit,
  ) {
    final overall = state.overall.withKind(MarkupFieldKind.percent);
    emit(
      _withCharge(
        state.copyWith(
          overall: overall.withText(_percentText(event.percent.toDouble())),
          focus: null,
          isFocusOnOverall: false,
          replacesOnNextKey: true,
          hint: null,
        ),
      ),
    );
  }

  void _onKindSelected(
    MarkupFormKindSelected event,
    Emitter<MarkupFormState> emit,
  ) {
    final category = event.category;
    final base = state.copyWith(
      focus: category,
      isFocusOnOverall: category == null,
      hint: null,
      replacesOnNextKey: false,
    );
    final next = category == null
        ? base.copyWith(overall: _withKind(state.overall, event.kind))
        : base.copyWith(
            rows: {
              ...state.rows,
              category: _withKind(
                state.rows[category] ?? const MarkupFieldDraft(),
                event.kind,
              ),
            },
          );
    emit(_withCharge(next));
  }

  MarkupFieldDraft _withKind(MarkupFieldDraft field, MarkupFieldKind kind) {
    final shown = field.withKind(kind);
    return kind == MarkupFieldKind.percent && shown.percentText.isEmpty
        ? shown.withText('0')
        : shown;
  }

  MarkupFieldDraft? _fieldAt(MarkupFormState form, MarkupCategory? category) =>
      category == null ? form.overall : form.rows[category];

  MarkupFieldDraft? _focusedField(MarkupFormState form) {
    if (form.isFocusOnOverall) return form.overall;
    final category = form.focus;
    return category == null ? null : form.rows[category];
  }

  MarkupFormState _replaceFocused(
    MarkupFormState form,
    MarkupFieldDraft field,
  ) {
    final category = form.focus;
    return category == null
        ? form.copyWith(overall: field)
        : form.copyWith(rows: {...form.rows, category: field});
  }

  MarkupFormState _withCharge(MarkupFormState form) => form.copyWith(
    charge: _calculator.calculate(
      lines: _lines,
      configuration: AppliedMarkupMapper.toConfiguration(form.applied),
    ),
  );

  String _percentText(double percent) {
    final tenths = (percent * 10).round();
    final rest = tenths % 10;
    return rest == 0 ? '${tenths ~/ 10}' : '${tenths ~/ 10}.$rest';
  }

  String _amountText(int cents) =>
      '${cents ~/ 100}.${(cents % 100).toString().padLeft(2, '0')}';
}
