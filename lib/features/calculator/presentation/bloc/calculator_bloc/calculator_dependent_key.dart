part of 'calculator_bloc.dart';

/// A pill under the value (Section 1.1, "Dependent-key row"): what the
/// engine offers to re-read or re-spell on the display, and the stored
/// fact a trade result was made from: a count's size, a cost's rate and
/// waste. The other pills a trade result carries (Cross-section, O.C.,
/// Density…) arrive with their keys.
sealed class CalculatorDependentKey extends Equatable {
  const CalculatorDependentKey();
}

/// The Read-as pill (term 2.14): the other reading of an ambiguous number,
/// "Input 8.45° as 8.45in/12in", or "Re-input 38.30° as 38°30'00"" once a
/// trig answer stands after the number and the tap rewrites it.
final class CalculatorReadAsPill extends CalculatorDependentKey {
  /// The offer the tape makes, which [CalculatorReadAsAccepted] takes.
  final ReadAsOffer offer;

  /// The number as it reads now, with its reading written out: 8.45°,
  /// 8.45in/12in, 0.65%.
  final String sourceText;

  /// The number as the tap will read it: 8.45in/12in, 8°45'00", 65%.
  final String targetText;

  const CalculatorReadAsPill({
    required this.offer,
    required this.sourceText,
    required this.targetText,
  });

  /// Whether a trig answer standing after the number is rebuilt by the tap,
  /// so the pill reads "Re-input" rather than "Input" (S116).
  bool get rebuildsAnAnswer => offer.rebuildsAnAnswer;

  @override
  List<Object?> get props => [offer, sourceText, targetText];
}

/// The pill of a stored size (rule 4.7: "A result that used a stored fact
/// carries it as a dependent key"): the sheet size behind a drywall count,
/// "Sheet size: 48in x 96in", or the piece size behind a masonry count.
final class CalculatorStoredSizePill extends CalculatorDependentKey {
  /// Which stored fact the pill names.
  final DependentKeyId id;

  /// The size as the formatter writes it: 48in x 96in.
  final String sizeText;

  /// What the value editor opens on from the pill (term 2.18): the size's
  /// width, then its height, each as the editor's keys type it, "48Inch"
  /// and "96Inch".
  final List<String> editorFields;

  /// The pill [id] over the size written as [sizeText], edited from
  /// [editorFields].
  const CalculatorStoredSizePill({
    required this.id,
    required this.sizeText,
    this.editorFields = const [],
  });

  @override
  List<Object?> get props => [id, sizeText, editorFields];
}

/// A pill of the rate a cost was priced at (Section 9, "Cost": "the result
/// carries Rate and Waste pills"; rule 4.7): the price pill, "\$12.30/ft²"
/// alone (design owner, 20 December 2026), or the Waste pill, "Add waste"
/// at 0% and "Waste: 7%" after a change (decision tree rows 233 and 235),
/// each opening the single-value editor on the number it holds (term 2.18;
/// walkthroughs 20.1 and 20.2).
// TODO: [CA-1633] Draw both pills as text with a pencil, with no box and no
// border, once CoreUI has that look. "Add waste" is then a name with no value,
// so that CoreUI writes it in regular weight.
// https://ripplearc.youtrack.cloud/issue/CA-1633
final class CalculatorCostPill extends CalculatorDependentKey {
  /// Which of the two the pill is: [DependentKeyId.rate] or
  /// [DependentKeyId.waste].
  final DependentKeyId id;

  /// The rate or the waste as the formatter writes it: \$12.30/ft², 7%;
  /// `null` for a waste of 0%, which the pill offers to add.
  final String? text;

  /// The number the editor opens on, as the editor's keys type it: "12.3",
  /// "7".
  final String editorValue;

  /// The pill [id] over [text], edited from [editorValue].
  const CalculatorCostPill({
    required this.id,
    required this.text,
    required this.editorValue,
  });

  @override
  List<Object?> get props => [id, text, editorValue];
}
