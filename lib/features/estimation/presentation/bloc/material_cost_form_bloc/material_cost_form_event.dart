part of 'material_cost_form_bloc.dart';

/// Base sealed class for all material cost form events.
sealed class MaterialCostFormEvent {
  const MaterialCostFormEvent();
}

/// Fired when the form opens, so it can load the unit last used for each
/// material.
class MaterialCostFormStarted extends MaterialCostFormEvent {
  const MaterialCostFormStarted({required this.estimateId});

  /// The estimate the form adds to.
  final String estimateId;
}

/// Fired when the form opens on a rate picked from Your rates. The name, rate
/// and unit arrive filled in and count as how the form opened, so closing it
/// untouched asks nothing. A rate with a unit opens the quantity-only form,
/// and changing to a unit the rate is not counted in clears the rate.
class MaterialSavedRateRecalled extends MaterialCostFormEvent {
  const MaterialSavedRateRecalled(this.entry);

  /// The saved rate that was picked.
  final YourRateEntry entry;
}

/// Fired when the form opens on a name typed on the Your recents search. The
/// name counts as how the form opened, so closing it untouched asks nothing.
class MaterialNamePrefilled extends MaterialCostFormEvent {
  const MaterialNamePrefilled(this.name);

  /// The name typed on the search.
  final String name;
}

/// Fired when a rate is picked on the Look up a rate sheet. Fills the rate and
/// its unit, and the name only while it is empty; unlike
/// [MaterialSavedRateRecalled] this is an edit, so closing the form asks.
/// Changing to a unit the rate is not counted in clears the rate.
class MaterialRateLookedUp extends MaterialCostFormEvent {
  const MaterialRateLookedUp(this.entry);

  /// The saved rate that was picked.
  final YourRateEntry entry;
}

/// Fired when a sample cost file rate is picked on the Look up a rate sheet.
/// The rate arrives tagged Sample rate until it is saved as the user's own.
/// When [unit] is set, changing to a unit other than [unit] or [measureUnit]
/// clears the rate.
class MaterialSampleRatePicked extends MaterialCostFormEvent {
  const MaterialSampleRatePicked({
    required this.itemName,
    required this.rate,
    this.unit,
    this.measureUnit,
    this.typedName = '',
  });

  /// The material name with the picked product appended.
  final String itemName;

  /// The name typed before the product was appended, or empty when none was.
  final String typedName;

  /// The sample price of one unit.
  final double rate;

  /// The unit [rate] is the price of, or null to keep the picked unit.
  final Unit? unit;

  /// The unit the material is measured in besides [unit], such as the square
  /// feet one gallon of paint covers; null when the cost file does not say.
  final Unit? measureUnit;
}

/// Fired when Save as my default has saved [rate] to Your rates. The rate on
/// the form becomes the user's own, confirmed, unless it was edited while
/// the save ran. Changing to a unit the rate is not counted in clears the
/// rate, also when the unit changed while the save ran.
class MaterialRateSavedAsDefault extends MaterialCostFormEvent {
  const MaterialRateSavedAsDefault(
    this.rate, {
    required this.savedRateId,
    this.unit,
  });

  /// The price that was saved.
  final double rate;

  /// The id of the saved rate, marked as used once the line is added.
  final String savedRateId;

  /// The unit [rate] was saved for, or null when it was saved without one.
  final Unit? unit;
}

/// Fired when a Save as my default starts and when it ends.
class MaterialRateSaveRunningChanged extends MaterialCostFormEvent {
  const MaterialRateSaveRunningChanged({required this.isRunning});

  /// Whether the save runs now.
  final bool isRunning;
}

/// Fired when the user changes the material name.
class MaterialCostItemTypeChanged extends MaterialCostFormEvent {
  const MaterialCostItemTypeChanged(this.value);

  /// The new material name entered by the user.
  final String value;
}

/// Fired when the user edits the quantity.
class MaterialQuantityUpdated extends MaterialCostFormEvent {
  const MaterialQuantityUpdated(this.value);

  /// The raw quantity text entered by the user.
  final String value;
}

/// Fired when the user picks a unit from the unit list.
class MaterialUnitSelected extends MaterialCostFormEvent {
  const MaterialUnitSelected(this.unit);

  /// The unit picked by the user.
  final Unit unit;
}

/// Fired when the user edits the rate.
class MaterialRateUpdated extends MaterialCostFormEvent {
  const MaterialRateUpdated(this.value);

  /// The raw rate text entered by the user.
  final String value;
}

/// Fired when the user edits the waste percentage.
class MaterialWasteUpdated extends MaterialCostFormEvent {
  const MaterialWasteUpdated(this.value);

  /// The raw waste text entered by the user; empty clears the waste.
  final String value;
}

/// Fired when the user edits the note.
class MaterialNoteUpdated extends MaterialCostFormEvent {
  const MaterialNoteUpdated(this.value);

  /// The note text entered by the user.
  final String value;
}

/// Fired when the user taps Add to estimate.
class MaterialCostFormSubmitted extends MaterialCostFormEvent {
  const MaterialCostFormSubmitted({required this.estimateId});

  /// The estimate this cost item is being added to.
  final String estimateId;
}

/// Loads a line already on the estimate into the form, so Save changes that
/// line instead of adding a new one. Changing the unit of a line on a sample
/// rate clears the rate.
///
/// Dispatched once, when the sheet for that line opens.
class MaterialCostEditOpened extends MaterialCostFormEvent {
  const MaterialCostEditOpened(this.item);

  /// The line to edit.
  final MaterialCostItem item;
}

/// Opens the form on the unfinished [line] the phone closed the app on,
/// filled in as it was left. What was typed counts as changed, so closing the
/// form asks before discarding it.
///
/// Dispatched once, when the sheet for that line opens.
class MaterialCostFormResumed extends MaterialCostFormEvent {
  const MaterialCostFormResumed(this.line, {this.savedItem});

  /// The unfinished line.
  final UnfinishedCostLine line;

  /// The saved line [line] changes, or null for a line not added yet.
  final MaterialCostItem? savedItem;
}

/// Deletes the line this form edits from the estimate.
///
/// Ignored when the form adds a new line, and while a save or delete is
/// running.
class MaterialCostDeleteRequested extends MaterialCostFormEvent {
  const MaterialCostDeleteRequested();
}

/// Fired when the user discards the line through the "Discard this line?"
/// question.
class MaterialCostFormDiscarded extends MaterialCostFormEvent {
  const MaterialCostFormDiscarded();
}
