import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/size_entry_parser.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The words the calculator page shows for the engine's stable ids: a
/// function key's label and full name, a group's name, the title of an
/// error chip, the full name of a trig function, and a dependent-key pill.
///
/// The bloc names everything by a locale-independent id and never by a
/// visible string; this is the one place those ids become text, so the
/// page, its tests and the golden replay read the same words.
class CalculatorLabelFormatter {
  /// The translations the words come from.
  final AppLocalizations l10n;

  const CalculatorLabelFormatter(this.l10n);

  /// The id of the Basic geometry group.
  static const String basicGeometryGroupId = CalculatorGroupId.basicGeometry;

  /// The id of the Shapes group.
  static const String shapesGroupId = CalculatorGroupId.shapes;

  /// The id of the Materials group.
  static const String materialsGroupId = CalculatorGroupId.materials;

  /// The id of the Unit group.
  static const String unitGroupId = CalculatorGroupId.unit;

  /// The id of the Trigonometry group.
  static const String trigonometryGroupId = CalculatorGroupId.trigonometry;

  /// The cards of the history stage as the display draws them (Section
  /// 1.6): each dated "Today" or by day in the app's locale, its chips in
  /// the words of this locale and read-only, and the result it was banked
  /// with; a tape banked without one reads as an empty value. The same
  /// cards are labelled once per locale, not on every page build.
  List<CoreHistorySessionData> historySessions(
    List<CalculatorHistoryCard> cards,
  ) {
    final labelled = _labelled[cards];
    if (labelled != null && labelled.$1 == l10n.localeName) return labelled.$2;
    final sessions = [
      for (final card in cards)
        CoreHistorySessionData(
          id: card.id,
          dateLabel: card.isToday
              ? l10n.calculatorHistoryToday
              : _dayFormat().format(card.bankedAt.toLocal()),
          chipsList: localizeChips(card.chips),
          value: card.resultText ?? '',
        ),
    ];
    _labelled[cards] = (l10n.localeName, sessions);
    return sessions;
  }

  static final _labelled = Expando<(String, List<CoreHistorySessionData>)>();

  static final _dayFormats = <String, DateFormat>{};

  DateFormat _dayFormat() => _dayFormats.putIfAbsent(
    l10n.localeName,
    () => DateFormat.yMMMd(l10n.localeName),
  );

  /// The visible name of a function-key group.
  String groupLabel(String groupId) => switch (groupId) {
    basicGeometryGroupId => l10n.calculatorGroupBasicGeometry,
    shapesGroupId => l10n.calculatorGroupShapes,
    materialsGroupId => l10n.calculatorGroupMaterials,
    unitGroupId => l10n.calculatorGroupUnit,
    trigonometryGroupId => l10n.calculatorGroupTrigonometry,
    _ => _untranslated(groupId),
  };

  /// The text the display shows for the id a chip or the label row names:
  /// an error's title, a trig function's full name with the ratio it took,
  /// or a key's label.
  String displayLabel(String id) {
    if (CalculationError.values.asNameMap()[id] case final error?) {
      return errorTitle(error);
    }
    if (_trigFunctionOf(id) case final function?) {
      return trigLabel(function) + id.substring(function.key.length);
    }
    return keyLabel(id);
  }

  TrigFunction? _trigFunctionOf(String id) {
    for (final function in TrigFunction.values) {
      if (id == function.key || id.startsWith('${function.key}(')) {
        return function;
      }
    }
    return null;
  }

  /// The full name of a trig function.
  String trigLabel(TrigFunction function) => switch (function) {
    TrigFunction.sine => l10n.calculatorKeySinFullName,
    TrigFunction.cosine => l10n.calculatorKeyCosFullName,
    TrigFunction.tangent => l10n.calculatorKeyTanFullName,
    TrigFunction.arcsine => l10n.calculatorKeyAsinFullName,
    TrigFunction.arccosine => l10n.calculatorKeyAcosFullName,
    TrigFunction.arctangent => l10n.calculatorKeyAtanFullName,
  };

  /// The text of the value row: the state's reading of the chip, a count
  /// with its unit word ("12.83 Sheets", walkthrough 11.1), or the word
  /// "Error" under an error chip's title (Section 5), except under "Too
  /// large", which reads "Over 19,999,999.99", or "Below -19,999,999.99"
  /// (Section 5.3; decision tree rows 34, 147 and 707).
  String valueText(CalculatorState state) {
    if (state.valueReadsTooLarge) {
      return _limitText(isBelow: state.tape.endsBelowTheLimit);
    }
    return state.valueReadsError
        ? l10n.calculatorValueError
        : countText(state.displayLabel?.keyId, state.valueText);
  }

  String _limitText({required bool isBelow}) => isBelow
      ? l10n.calculatorValueBelowTheLimit
      : l10n.calculatorValueTooLarge;

  /// [value] as it reads under the key [keyId]: a sheet count says what it
  /// counts, "12.83 Sheets"; any other value reads as it is.
  String countText(String? keyId, String value) =>
      keyId == Trade.drywall.resultKey
      ? l10n.calculatorValueSheets(value)
      : value;

  /// The title of an error chip.
  String errorTitle(CalculationError error) => switch (error) {
    CalculationError.dimensionError => l10n.calculatorErrorDimension,
    CalculationError.divisionByZero => l10n.calculatorErrorDivisionByZero,
    CalculationError.outOfRange => l10n.calculatorErrorTooLarge,
    CalculationError.tooSmall => l10n.calculatorErrorTooSmall,
  };

  /// The most characters a suggestion's name may have to replace the =
  /// sign on the equals key (term 2.15: "up to eight characters (Area, Rise,
  /// Update…); a longer name such as Arctangent or Pitch-rise per 12in run
  /// keeps the = sign").
  static const int equalsKeyMaxLength = 8;

  /// The face of the equals key: the name of the suggestion = will land
  /// when it fits, else the = sign.
  String equalsLabel(String? keyId) {
    if (keyId == null) return equalsSign;
    final label = displayLabel(keyId);
    return label.length <= equalsKeyMaxLength ? label : equalsSign;
  }

  /// The = sign, the equals key's face when no suggestion names it.
  static const String equalsSign = '=';

  /// The name on a strip chip: the answer's name for row 1, nothing for a
  /// conversion, which row 2 shows by its value alone.
  String suggestionLabel(CalculatorSuggestion suggestion) =>
      switch (suggestion.key) {
        final key? => displayLabel(key),
        null => '',
      };

  /// The value on a strip chip with the stored fact it used inside the
  /// chip (term 2.10; decision tree rows 231 and 588): a sheet count with
  /// its size, "5.63 sheets (48in x 96in)", a weight with its material,
  /// "4.05 ton (concrete)", and a cost with its rate, "\$300.00
  /// (\$150.00/yd³)"; every other chip its value as the tape's formatter
  /// wrote it.
  String suggestionText(CalculatorSuggestion suggestion) =>
      switch (suggestion) {
        CalculatorSuggestion(
          kind: CalculatorSuggestionKind.materialCount,
          :final text,
          basis: final size?,
        ) =>
          l10n.calculatorOfferSheetCount(text, size),
        CalculatorSuggestion(
          kind: CalculatorSuggestionKind.materialWeight,
          :final text,
          basis: final material?,
        ) =>
          l10n.calculatorOfferWeight(text, material),
        CalculatorSuggestion(
          kind: CalculatorSuggestionKind.cost,
          :final text,
          basis: final rate?,
        ) =>
          l10n.calculatorOfferCost(text, rate),
        CalculatorSuggestion(:final text) => text,
      };

  /// The count in a row of the sheet table (5.63), or "Over 19,999,999.99"
  /// for one above the limit (Section 5.3, "Too large").
  String sizeRowCountText(CalculatorSizeRow row) =>
      row.isTooLarge ? l10n.calculatorValueTooLarge : row.countText;

  /// The screen reader label of a conversion on the strip: the value as the
  /// chip shows it, with its unit only, then the unit in words, "180ft², in
  /// square feet" (CA-1073, product decision of 6 December 2026, item 1:
  /// "The screen reader label keeps the unit name in words"); `null` for
  /// every other chip, which is read as it shows.
  String? suggestionSemantics(CalculatorSuggestion suggestion) =>
      switch (suggestion) {
        CalculatorSuggestion(
          kind: CalculatorSuggestionKind.conversion,
          :final text,
          :final value,
        ) =>
          switch (_unitInWords(value)) {
            final words? => l10n.calculatorConversionSemantics(text, words),
            null => null,
          },
        CalculatorSuggestion() => null,
      };

  String? _unitInWords(Quantity value) => switch (value) {
    Length(:final unit) ||
    Weight(:final unit) ||
    Area(unit: final unit && Unit.acre) ||
    Volume(unit: final unit && Unit.boardFoot) => unitName(unit),
    Area(:final unit) => l10n.calculatorUnitWords('square', unitName(unit)),
    Volume(:final unit) => _cubicWords(unit),
    Angle(:final spelling) => l10n.calculatorAngleSpellingWords(spelling.name),
    Scalar() || Money() => null,
  };

  String _cubicWords(Unit unit) =>
      l10n.calculatorUnitWords('cubic', unitName(unit));

  /// The label on a function key, of a result chip's key, or of an answer
  /// the rules compute (Section 8).
  String keyLabel(String id) => switch (id) {
    'Width' => l10n.calculatorKeyWidth,
    'Length' => l10n.calculatorKeyLength,
    'Height' => l10n.calculatorKeyHeight,
    'Pitch' => l10n.calculatorKeyPitch,
    'Run' => l10n.calculatorKeyRun,
    'Rise' => l10n.calculatorKeyRise,
    'Diag' => l10n.calculatorKeyDiag,
    'Slope' => l10n.calculatorKeySlope,
    'Diameter' => l10n.calculatorKeyDiameter,
    'Radius' => l10n.calculatorKeyRadius,
    'Sides' => l10n.calculatorKeySides,
    'Chord' => l10n.calculatorKeyChord,
    'Arc' => l10n.calculatorKeyArc,
    'ColCon' => l10n.calculatorKeyColCone,
    'Msnry' => l10n.calculatorKeyMsnry,
    'Drywal' => l10n.calculatorKeyDrywal,
    'Footng' => l10n.calculatorKeyFootng,
    'Fence' => l10n.calculatorKeyFence,
    'Qty@OC' => l10n.calculatorKeyQtyAtOc,
    'Cost' => l10n.calculatorKeyCost,
    'Weight' => l10n.calculatorKeyWeight,
    'bf' => l10n.calculatorKeyBdFt,
    'm' => l10n.calculatorKeyMetre,
    'cm' => l10n.calculatorKeyCentimetre,
    'mm' => l10n.calculatorKeyMillimetre,
    'lbs' => l10n.calculatorKeyLbs,
    'kg' => l10n.calculatorKeyKg,
    'ton' => l10n.calculatorKeyTons,
    'mton' => l10n.calculatorKeyMetricTons,
    'SIN' => l10n.calculatorKeySin,
    'COS' => l10n.calculatorKeyCos,
    'TAN' => l10n.calculatorKeyTan,
    'ASIN' => l10n.calculatorKeyAsin,
    'ACOS' => l10n.calculatorKeyAcos,
    'ATAN' => l10n.calculatorKeyAtan,
    'DMS' => l10n.calculatorKeyDms,
    Tape.calcKey => l10n.calculatorResultCalc,
    CalculatorState.ansKey => l10n.calculatorEqualsAns,
    CalculatorState.updateKey => l10n.calculatorEqualsUpdate,
    DeterministicRules.areaKey => l10n.calculatorAnswerArea,
    DeterministicRules.diagonalKey => l10n.calculatorAnswerDiagonal,
    DeterministicRules.perimeterKey => l10n.calculatorAnswerPerimeter,
    DeterministicRules.volumeKey => l10n.calculatorAnswerVolume,
    DeterministicRules.wallAreaKey => l10n.calculatorAnswerWallArea,
    DeterministicRules.circleAreaKey => l10n.calculatorAnswerCircleArea,
    DeterministicRules.circumferenceKey => l10n.calculatorAnswerCircumference,
    DeterministicRules.polygonAreaKey => l10n.calculatorAnswerPolygonArea,
    DeterministicRules.sideLengthKey => l10n.calculatorAnswerSideLength,
    DeterministicRules.cornerAngleKey => l10n.calculatorAnswerCornerAngle,
    DeterministicRules.arcAngleKey => l10n.calculatorAnswerArcAngle,
    DeterministicRules.arcRadiusKey => l10n.calculatorAnswerArcRadius,
    DeterministicRules.arcLengthKey => l10n.calculatorAnswerArcLength,
    DeterministicRules.pitchRiseKey => l10n.calculatorAnswerPitchRise,
    DeterministicRules.pitchDegreesKey => l10n.calculatorAnswerPitchDegrees,
    DeterministicRules.pitchGradeKey => l10n.calculatorAnswerPitchGrade,
    DeterministicRules.columnKey => l10n.calculatorAnswerColumn,
    DeterministicRules.coneKey => l10n.calculatorAnswerCone,
    _ when id == Trade.drywall.offerKey => l10n.calculatorOfferDrywall,
    _ when id == Trade.drywall.resultKey => l10n.calculatorAnswerNumberOfSheets,
    _ when id == Trade.drywall.coveredAreaKey =>
      l10n.calculatorAnswerDrywallCoveredArea,
    _ => _untranslated(id),
  };

  /// The full name of an abbreviated key, read to a screen reader after the
  /// face; `null` when the face is the full name.
  String? fullName(String id) => switch (id) {
    'Diag' => l10n.calculatorKeyDiagFullName,
    'ColCon' => l10n.calculatorKeyColConeFullName,
    'Msnry' => l10n.calculatorKeyMsnryFullName,
    'Drywal' => l10n.calculatorKeyDrywalFullName,
    'Footng' => l10n.calculatorKeyFootngFullName,
    'Qty@OC' => l10n.calculatorKeyQtyAtOcFullName,
    'bf' => l10n.calculatorKeyBdFtFullName,
    'm' => l10n.calculatorKeyMetreFullName,
    'cm' => l10n.calculatorKeyCentimetreFullName,
    'mm' => l10n.calculatorKeyMillimetreFullName,
    'lbs' => l10n.calculatorKeyLbsFullName,
    'kg' => l10n.calculatorKeyKgFullName,
    'mton' => l10n.calculatorKeyMetricTonsFullName,
    'SIN' => l10n.calculatorKeySinFullName,
    'COS' => l10n.calculatorKeyCosFullName,
    'TAN' => l10n.calculatorKeyTanFullName,
    'ASIN' => l10n.calculatorKeyAsinFullName,
    'ACOS' => l10n.calculatorKeyAcosFullName,
    'ATAN' => l10n.calculatorKeyAtanFullName,
    'DMS' => l10n.calculatorKeyDmsFullName,
    _ => null,
  };

  /// The text of the label row (Section 1.1): the key, the operator's name
  /// for a chip with no key, or "Value"; then the reading of a bare number
  /// and the inside of a closed bracket, each after a middle dot. The
  /// ellipsis of a value still being typed is drawn by the display.
  String labelText(CalculatorDisplayLabel label) {
    final head = switch (label) {
      CalculatorDisplayLabel(:final keyId?) => displayLabel(keyId),
      CalculatorDisplayLabel(:final operator?) => operatorLabel(operator),
      CalculatorDisplayLabel() => l10n.calculatorLabelValue,
    };
    final reading = switch (label.reading) {
      final reading? => ' · ${readingLabel(reading)}',
      null => '',
    };
    final bracket = switch (label.bracketExpression) {
      final expression? => ' · ($expression)',
      null => '',
    };
    return '$head$reading$bracket';
  }

  /// The name of the operation a chip with no key opens: "Addition 3".
  String operatorLabel(Operator operator) => switch (operator) {
    Operator.add => l10n.calculatorOperatorAddition,
    Operator.subtract => l10n.calculatorOperatorSubtraction,
    Operator.multiply => l10n.calculatorOperatorMultiplication,
    Operator.divide => l10n.calculatorOperatorDivision,
  };

  /// The word the label row names a bare number's reading by.
  String readingLabel(NumberReading reading) => switch (reading) {
    NumberReading.degrees => l10n.calculatorReadingDegrees,
    NumberReading.degreesMinutesSeconds => l10n.calculatorReadingDms,
    NumberReading.ratio => l10n.calculatorReadingRatio,
    NumberReading.risePerFoot => l10n.calculatorReadingRisePerFoot,
    NumberReading.grade => l10n.calculatorReadingGrade,
  };

  /// A pill under the value, named from i18n: the Read-as offer as the
  /// sentence "Input 8.45° as 8.45in/12in" (or "Re-input …" when the tap
  /// rebuilds an answer), and a stored size under its name, "Sheet size:
  /// 48in x 96in".
  CoreDependentKeyData dependentKey(
    CalculatorDependentKey key, {
    required VoidCallback onPressed,
  }) => switch (key) {
    CalculatorReadAsPill(
      :final sourceText,
      :final targetText,
      :final rebuildsAnAnswer,
    ) =>
      CoreDependentKeyData(
        label: rebuildsAnAnswer
            ? l10n.calculatorPillReInputAs(sourceText)
            : l10n.calculatorPillInputAs(sourceText),
        value: targetText,
        kind: CoreDependentKeyKind.offer,
        semanticsHint: l10n.calculatorPillReadAsHint,
        onPressed: onPressed,
      ),
    CalculatorStoredSizePill(:final id, :final sizeText) =>
      CoreDependentKeyData(
        label: pillLabel(id),
        value: sizeText,
        kind: id.kind,
        semanticsHint: l10n.calculatorPillEditSizeHint,
        onPressed: onPressed,
      ),
  };

  /// The words of a strip note (Section 1.8), or `null` when no note shows.
  String? noteText(CalculatorStripNote? note) => switch (note) {
    null => null,
    CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: true) =>
      l10n.calculatorNotePitchUnderRightAngle,
    CalculatorPitchOutOfRangeNote() => l10n.calculatorNotePitchAtLeastZero,
    CalculatorFlatPitchHasNoRunNote() => l10n.calculatorNoteFlatPitchHasNoRun,
    CalculatorSlopeOutOfRangeNote() => l10n.calculatorNoteSlopeAboveZero,
    CalculatorSidesNotWholeNote() => l10n.calculatorNoteSidesNotWhole,
    final CalculatorPercentTipNote tip => _percentTip(tip),
    CalculatorPitchHasNoDmsNote() => l10n.calculatorNotePitchHasNoDms,
    CalculatorTrigCannotAnswerNote(:final function) =>
      l10n.calculatorNoteTrigCannotAnswer(trigLabel(function)),
  };

  /// The visible name of a dependent-key pill.
  String pillLabel(DependentKeyId id) => switch (id) {
    DependentKeyId.onCentre => l10n.calculatorPillOnCentre,
    DependentKeyId.sheetSize => l10n.calculatorPillSheetSize,
    DependentKeyId.pieceSize => l10n.calculatorPillPieceSize,
    DependentKeyId.crossSection => l10n.calculatorPillCrossSection,
    DependentKeyId.railsPerSection => l10n.calculatorPillRailsPerSection,
    DependentKeyId.rate => l10n.calculatorPillRate,
    DependentKeyId.waste => l10n.calculatorPillWaste,
    DependentKeyId.density => l10n.calculatorPillDensity,
    DependentKeyId.across => l10n.calculatorPillAcross,
  };

  /// The pill for [id], named from i18n and drawn as the id's kind. No
  /// answer carries one of these ids yet (the stores, G1 to G3).
  @visibleForTesting
  CoreDependentKeyData pill(DependentKeyId id, String value) =>
      CoreDependentKeyData(
        label: pillLabel(id),
        value: value,
        kind: id.kind,
        // TODO: [CA-1096] Open the single-value editor to change the spacing.
        // https://ripplearc.youtrack.cloud/issue/CA-1096
        // TODO: [CA-1094] Pass a semanticsHint for the kind once a tap edits
        // or toggles. https://ripplearc.youtrack.cloud/issue/CA-1094
        onPressed: () {},
      );

  /// The chips of the tape with their labels translated: every other field
  /// of a chip is carried over as it is, so a field the state sets later
  /// reaches the screen. A bracket chip is read in words that tell an open
  /// bracket from a closed one, led by the operator its factor draws, as a
  /// value chip's text is led by its own ("+3"): the factor icon itself is
  /// silent to a screen reader. With [onChipTap] a tap on a value chip or a
  /// bracket chip reaches it with the chip's index: a finished chip and a
  /// closed bracket say a tap edits them, the chip being typed or edited
  /// that a tap finishes the edit, and the open bracket that a tap closes
  /// it (Section 1.1, "Tap an input chip to edit it"; Section 7, "Editing a
  /// bracket"); a result and an error chip take no tap here.
  List<CoreCalculatorChip> localizeChips(
    List<CoreCalculatorChip> chips, {
    void Function(int index)? onChipTap,
  }) => [
    for (final (index, chip) in chips.indexed)
      CoreCalculatorChip(
        key: chip.key,
        type: chip.type,
        label: switch (chip.label) {
          final label? => displayLabel(label),
          null => null,
        },
        value: switch ((chip.type, chip.value)) {
          (
            CoreCalculatorChipType.result || CoreCalculatorChipType.dashed,
            final value?,
          )
              when value != CalculatorState.staleResultDash =>
            countText(chip.label, value),
          (_, final value) => value,
        },
        factor: chip.factor,
        onTap: switch (chip.type) {
          CoreCalculatorChipType.editable ||
          CoreCalculatorChipType.active ||
          CoreCalculatorChipType.bracketClosed ||
          CoreCalculatorChipType.bracketOpen when onChipTap != null =>
            () => onChipTap(index),
          _ => chip.onTap,
        },
        tapSemanticLabel: switch (chip.type) {
          CoreCalculatorChipType.editable ||
          CoreCalculatorChipType.bracketClosed when onChipTap != null =>
            l10n.calculatorChipTapToEdit,
          CoreCalculatorChipType.active when onChipTap != null =>
            l10n.calculatorChipTapToFinish,
          CoreCalculatorChipType.bracketOpen when onChipTap != null =>
            l10n.calculatorChipTapToClose,
          _ => chip.tapSemanticLabel,
        },
        onLongPress: chip.onLongPress,
        longPressSemanticLabel: chip.longPressSemanticLabel,
        semanticsLabel: switch (chip.type) {
          CoreCalculatorChipType.bracketOpen =>
            '${_leadOf(chip.factor)}'
                '${l10n.calculatorBracketOpenSemantics(chip.value ?? '')}',
          CoreCalculatorChipType.bracketClosed =>
            '${_leadOf(chip.factor)}'
                '${l10n.calculatorBracketClosedSemantics(chip.value ?? '')}',
          _ => chip.semanticsLabel,
        },
        inert: chip.inert,
      ),
  ];

  static String _leadOf(CoreIconData? factor) {
    for (final MapEntry(:key, :value) in operatorIcons.entries) {
      if (value == factor) return key.symbol;
    }
    return '';
  }

  /// The unit spelled out for a toast ("yards", "pounds"; Section 5.2).
  String unitName(Unit unit) => l10n.calculatorUnitName(unit.name);

  /// The kind of [unit] for "`<Key>` takes a length, not `<kind>`": weight,
  /// an area, a volume, or board feet for the lumber unit (Section 5.2;
  /// product decision of 13 November 2026).
  String unitKind(Unit unit) => l10n.calculatorUnitKind(_kindName(unit));

  static String _kindName(Unit unit) =>
      unit == Unit.boardFoot ? 'boardFeet' : unit.dimension.name;

  /// The kind of [quantity] in the "Calculation can't be processed" Alert
  /// (Section 5.3; decision tree row 598): a length, an area, a volume —
  /// board feet too —, a weight or an angle. A number with no unit has no
  /// kind and reads as the neutral "a value"; the Alert never names it so,
  /// it says that value has no unit instead.
  String clashKind(Quantity quantity) =>
      l10n.calculatorClashKind(quantity.dimension.name);

  /// The body of the "Calculation can't be processed" Alert (row 598): the
  /// two values with their kinds, or which of them has no unit, then the
  /// next step — ⌫ on the edited chip in a chip edit, ⌫ inside a bracket
  /// that stays open, a tap on the value after the Dimension Error chip
  /// landed. A chip edit that breaks a later step says where the running
  /// result comes from: "6lbs × 2 is 12lbs, a weight. 3ft is a length."
  String clashBody(CalculatorIncompatibleKindsToast toast) {
    final CalculatorIncompatibleKindsToast(
      :left,
      :leftText,
      :right,
      :rightText,
      :editedText,
      :leftSource,
    ) = toast;
    final clash = switch ((left, right, leftSource)) {
      (_, Scalar(), _) => l10n.calculatorClashSecondHasNoUnit(
        leftText,
        rightText,
      ),
      (Scalar(), _, _) => l10n.calculatorClashFirstHasNoUnit(
        leftText,
        rightText,
      ),
      (_, _, final source?) => l10n.calculatorClashWorkedOut(
        source,
        leftText,
        clashKind(left),
        rightText,
        clashKind(right),
      ),
      _ => l10n.calculatorClashKinds(
        leftText,
        clashKind(left),
        rightText,
        clashKind(right),
      ),
    };
    final nextStep = switch ((editedText, toast.insideABracket)) {
      (final edited?, _) => l10n.calculatorClashPressBackspace(edited),
      (null, true) => l10n.calculatorClashPressBackspace(rightText),
      (null, false) => l10n.calculatorClashTapToChange(rightText),
    };
    return l10n.calculatorToastIncompatibleKindsBody(clash, nextStep);
  }

  /// The body of "{Key} needs a length", "an area" or "a volume" (decision
  /// tree row 623): the value on the display with its kind, when there is
  /// one, then the fix, then "Then press {Key}." unless the body would go
  /// over [needsBodyMostWords] words, a sign such as × being no word:
  /// "5lbs is a weight. Type a Length first, such as Length 75ft." and, on
  /// an empty screen, "Type a Length first, such as Length 75ft. Then press
  /// Fence." After ÷ 0 the tape holds an error, so the body starts with the
  /// C key: "Press C to start again. Then type a Length, such as Length
  /// 75ft." (row 649). Cost needs an area, as row 623 words it.
  String needsBody(CalculatorMaterialsKeyNeedsToast toast) {
    final CalculatorMaterialsKeyNeedsToast(:key, :amount, :amountText) = toast;
    if (toast.afterDivisionByZero) {
      return switch (_kindNeededBy(key)) {
        Dimension.area => l10n.calculatorNeedsStartAgain(
          l10n.calculatorNeedsAreaFix,
        ),
        Dimension.volume => l10n.calculatorNeedsStartAgain(
          l10n.calculatorNeedsVolumeFix,
        ),
        _ => l10n.calculatorNeedsStartAgain(l10n.calculatorNeedsThenLengthFix),
      };
    }
    final body = [
      if ((amount, amountText) case (final value?, final text?))
        l10n.calculatorNeedsKindAmount(text, clashKind(value)),
      switch (key.takes) {
        Dimension.area => l10n.calculatorNeedsAreaFix,
        Dimension.volume => l10n.calculatorNeedsVolumeFix,
        _ => l10n.calculatorNeedsLengthFix,
      },
    ].join(' ');
    final withKey = '$body ${l10n.calculatorNeedsKindThenPress(_keyName(key))}';
    return _wordsIn(withKey) > needsBodyMostWords ? body : withKey;
  }

  String _needsTitle(MaterialsKey key) => switch (_kindNeededBy(key)) {
    Dimension.area => l10n.calculatorToastMaterialsNeedsAreaTitle(
      _keyName(key),
    ),
    Dimension.volume => l10n.calculatorToastMaterialsNeedsVolumeTitle(
      _keyName(key),
    ),
    _ => l10n.calculatorToastMaterialsNeedsLengthTitle(_keyName(key)),
  };

  static Dimension? _kindNeededBy(MaterialsKey key) =>
      key == MaterialsKey.cost ? Dimension.area : key.takes;

  /// The most words a "needs" body keeps "Then press {Key}." within (row
  /// 623).
  static const int needsBodyMostWords = 14;

  static int _wordsIn(String text) =>
      text.split(RegExp(r'\s+')).where(_word.hasMatch).length;

  static final RegExp _word = RegExp(r'[\p{L}\p{N}]', unicode: true);

  String _keyName(MaterialsKey key) =>
      l10n.calculatorMaterialsKeyName(key.name);

  /// The face of the key that presses [unit], for a toast that points at
  /// the key ("Press ⌫ to remove Lbs"; Section 5.2): the Unit group's keys
  /// by their localized labels, and a unit column key by its spelled-out
  /// name, since its face is the keyboard's own.
  String unitKeyFace(Unit unit) => switch (unit) {
    Unit.pound => l10n.calculatorKeyLbs,
    Unit.kilogram => l10n.calculatorKeyKg,
    Unit.ton => l10n.calculatorKeyTons,
    Unit.metricTon => l10n.calculatorKeyMetricTons,
    Unit.boardFoot => l10n.calculatorKeyBdFt,
    Unit.metre => l10n.calculatorKeyMetre,
    Unit.centimetre => l10n.calculatorKeyCentimetre,
    Unit.millimetre => l10n.calculatorKeyMillimetre,
    _ => unitName(unit),
  };

  String _unitKeyName(Unit unit) => switch (unit) {
    Unit.foot => l10n.calculatorKeyFeet,
    Unit.inch => l10n.calculatorKeyInch,
    Unit.yard => l10n.calculatorKeyYards,
    _ => unitKeyFace(unit),
  };

  /// The body of "Already in {unit}" on a result: a volume names the key that
  /// shows it in another cubic unit, "450ft³ is already in cubic feet. Press
  /// Yards to see it in cubic yards.", and an area the way to a volume, "Feet
  /// does not turn 120ft² into ft³. For a volume, press ×, then type the
  /// depth." (decision tree row 653). A length in feet names Inch, "12ft 6in
  /// is already in feet and inches. Press Inch to see it in inches." (rows 48,
  /// 59 and 141); a length in any other unit, a weight, board feet and acres
  /// name no key, "6m is already in meters."
  String alreadyInUnitBody(CalculatorAlreadyInUnitToast toast) {
    final CalculatorAlreadyInUnitToast(:value, :valueText, :unit, :otherUnit) =
        toast;
    if (value is Area && unit != Unit.acre) {
      return l10n.calculatorToastAreaKeepsItsUnitBody(
        _unitKeyName(unit),
        valueText,
        unit.suffix,
      );
    }
    final unitWords = _unitInWords(value) ?? unitName(unit);
    if (otherUnit == null) {
      return l10n.calculatorToastAlreadyInUnitBody(valueText, unitWords);
    }
    return l10n.calculatorToastAlreadyInUnitOtherKeyBody(
      valueText,
      unitWords,
      _unitKeyName(otherUnit),
      value is Volume ? _cubicWords(otherUnit) : unitName(otherUnit),
    );
  }

  /// The longest strip note that fits two lines on a 300 px screen (UX
  /// Design Doc Section 1.8: "Each English note is about 52 characters or
  /// fewer").
  static const int longestNote = 52;

  // The percent tip, or its short form when the full one is longer than
  // [longestNote] (Section 1.8: "If the full tip is over 52 characters, it
  // shows 'Adds 10% of the total so far.'").
  String _percentTip(CalculatorPercentTipNote tip) {
    final full = switch ((tip.addsToTheTotal, tip.ofTheBracket)) {
      (true, false) => l10n.calculatorNotePercentAddsOfTheTotal(
        tip.percent,
        tip.total,
        tip.amount,
      ),
      (true, true) => l10n.calculatorNotePercentAddsOfTheBracket(
        tip.percent,
        tip.total,
        tip.amount,
      ),
      (false, false) => l10n.calculatorNotePercentTakesOffOfTheTotal(
        tip.percent,
        tip.total,
        tip.amount,
      ),
      (false, true) => l10n.calculatorNotePercentTakesOffOfTheBracket(
        tip.percent,
        tip.total,
        tip.amount,
      ),
    };
    if (full.length <= longestNote) return full;
    return tip.addsToTheTotal
        ? l10n.calculatorNotePercentAddsSoFar(tip.percent)
        : l10n.calculatorNotePercentTakesOffSoFar(tip.percent);
  }

  /// The words the calculator keyboard shows that are not a key's face, from
  /// l10n (CA-1370): View all, the sheet's title, a group's header, the
  /// Measurement System row and the switch's Imperial and Metric.
  CoreKeyboardLabels get keyboardLabels => CoreKeyboardLabels(
    viewAll: l10n.calculatorViewAllButton,
    functionKeys: l10n.calculatorFunctionKeysTitle,
    groupHeader: l10n.calculatorGroupHeader,
    measurementSystem: l10n.calculatorMeasurementSystem,
    imperial: l10n.calculatorUnitSystemImperial,
    metric: l10n.calculatorUnitSystemMetric,
  );

  /// What the calculator keyboard says to a screen reader, from l10n
  /// (CA-1198): every key, the fold handle, View all, the unit system switch
  /// and a group's header and drag handle in the View all sheet.
  ///
  /// The fold handle is read by what a tap on it will do (UX Design Doc
  /// Section 1.4; decision tree row 412; CA-1535): "Hide keypad" while the
  /// keys are up, "Show keypad" while [isKeypadFolded].
  CoreKeyboardSemantics keyboardSemantics({required bool isKeypadFolded}) =>
      CoreKeyboardSemantics(
        digitLabel: (digit) => l10n.calculatorKeyDigitSemantics(digit.label),
        operatorLabel: (operatorType) =>
            l10n.calculatorKeyOperatorSemantics(operatorType.symbol),
        unitLabel: (unit) => l10n.calculatorKeyUnitSemantics(unit.label),
        controlLabel: (action) => switch (action) {
          ControlAction.delete => l10n.calculatorKeyDeleteSemantics,
          ControlAction.clearAll => l10n.calculatorKeyClearAllSemantics,
          ControlAction.paren => l10n.calculatorBracketKeySemantics,
          // ignore: deprecated_member_use
          ControlAction.moreOptions => l10n.moreOptionsLabel,
        },
        controlHint: (action) => switch (action) {
          ControlAction.delete => l10n.calculatorKeyDeleteHint,
          ControlAction.clearAll => l10n.calculatorKeyClearAllHint,
          ControlAction.paren => l10n.calculatorBracketKeyHint,
          // ignore: deprecated_member_use
          ControlAction.moreOptions => '',
        },
        resultLabel: l10n.calculatorKeyResultSemantics,
        resultHint: l10n.calculatorKeyResultHint,
        dragHandle: isKeypadFolded
            ? l10n.calculatorKeypadHandleShowSemantics
            : l10n.calculatorKeypadHandleHideSemantics,
        viewAllLabel: l10n.calculatorViewAllSemantics,
        viewAllHint: l10n.calculatorViewAllHint,
        unitSystemSwitch: l10n.calculatorUnitSystemSwitchSemantics,
        groupHeader: l10n.calculatorGroupHeaderSemantics,
        reorderHandle: l10n.calculatorReorderGroupSemantics,
      );

  /// The words under the size editor's [field] (its name, "Length" or
  /// "Width") when it spells no size, or `null` when it does, each saying
  /// what to do next (term 2.16): "Size must be more than zero." for an
  /// empty field or a size of zero, "0.0001in rounds to 0in. Type a bigger
  /// size.", "48 has no unit yet. Press a unit key.", "Length has Feet
  /// twice. Press ⌫ to remove the second Feet. Then press Inch for 4ft
  /// 4in.", "Length has M 3 times. A length takes one M. Press ⌫ twice to
  /// remove the extra M.", "Use feet and inches, or m and cm.", "Type feet
  /// first, then inches.", "Finish the fraction. Press a unit key: 1 [/] 2
  /// [Inch] → 1/2in." (Section 6) and "Over 19,999,999.99. Type a smaller
  /// size."; "Finish this value first" for any other value the calculator
  /// would not take as finished.
  String? sizeEntryError(SizeEntry entry, {required String field}) =>
      switch (entry) {
        SizeEntryLength() => null,
        SizeEntryRefused(reason: SizeEntryRefusal.zero) =>
          l10n.calculatorSizeEditorSizeError,
        SizeEntryRefused(
          reason: SizeEntryRefusal.roundsToZero,
          :final typed,
          :final shownAs,
        ) =>
          l10n.calculatorSizeEditorRoundsToZeroError(typed, shownAs),
        SizeEntryRefused(reason: SizeEntryRefusal.noUnit, :final typed) =>
          l10n.calculatorSizeEditorNoUnitError(typed),
        SizeEntryRefused(
          reason: SizeEntryRefusal.unitUsedTwice,
          :final unitFace,
          :final nextFace,
          :final finishedAs,
        )
            when finishedAs.isNotEmpty =>
          l10n.calculatorSizeEditorUnitTwiceThenError(
            field,
            unitFace,
            nextFace,
            finishedAs,
          ),
        SizeEntryRefused(
          reason: SizeEntryRefusal.unitUsedTwice,
          unit: _?,
          :final unitFace,
          :final timesPressed,
        ) =>
          l10n.calculatorSizeEditorUnitRepeatedError(
            field,
            unitFace,
            timesPressed,
            timesPressed - 1,
          ),
        SizeEntryRefused(reason: SizeEntryRefusal.unitlessFraction) =>
          l10n.calculatorSizeEditorFinishFractionError,
        SizeEntryRefused(reason: SizeEntryRefusal.otherSystem) =>
          l10n.calculatorSizeEditorOtherSystemError,
        SizeEntryRefused(
          reason: SizeEntryRefusal.largerUnitAfterSmaller,
          :final unit?,
          :final after?,
        ) =>
          l10n.calculatorSizeEditorLargerUnitFirstError(
            l10n.calculatorSizeEditorUnitWord(unit.name),
            l10n.calculatorSizeEditorUnitWord(after.name),
          ),
        SizeEntryRefused(reason: SizeEntryRefusal.tooLarge) =>
          l10n.calculatorSizeEditorTooLargeError,
        SizeEntryRefused() => l10n.calculatorToastFinishValueTitle,
      };

  /// The title of [toast], or `null` for a toast that is one sentence.
  String? toastTitle(CalculatorToast toast) => switch (toast) {
    CalculatorFinishValueToast() => l10n.calculatorToastFinishValueTitle,
    CalculatorTypeNewFirstValueToast() => null,
    CalculatorResultRemovedToast() ||
    CalculatorEditingGroupToast() ||
    CalculatorSavedToHistoryToast() => null,
    CalculatorCannotAppendUnitToast(:final unit) =>
      l10n.calculatorToastCannotAppendTitle(unitName(unit)),
    CalculatorNeedsLengthToast(:final key, :final unit) =>
      l10n.calculatorToastNeedsLengthTitle(displayLabel(key), unitKind(unit)),
    CalculatorPitchUnitToast(:final unit) => l10n.calculatorToastPitchUnitTitle(
      displayLabel(PlainNumberKeys.pitch),
      _kindName(unit),
    ),
    CalculatorKeepsLengthToast(:final key, :final value) =>
      l10n.calculatorToastKeepsLengthTitle(displayLabel(key), value),
    CalculatorDigitNotAddedToast(:final digit, :final value) =>
      l10n.calculatorToastDigitNotAddedTitle(digit, value),
    CalculatorNothingToComputeToast() =>
      l10n.calculatorToastNothingToComputeTitle,
    CalculatorSizeNotAddedToast() => l10n.calculatorToastSizeNotAddedTitle,
    CalculatorIncompatibleKindsToast() =>
      l10n.calculatorToastIncompatibleKindsTitle,
    CalculatorAreaMoreThanZeroToast() =>
      l10n.calculatorToastAreaMoreThanZeroTitle,
    CalculatorNoSizesToast(trade: Trade.drywall) =>
      l10n.calculatorToastNoSheetSizesTitle,
    CalculatorNoSizesToast(trade: Trade.masonry) =>
      l10n.calculatorToastNoPieceSizesTitle,
    CalculatorLengthMoreThanZeroToast() =>
      l10n.calculatorToastLengthMoreThanZeroTitle,
    CalculatorVolumeMoreThanZeroToast() =>
      l10n.calculatorToastVolumeMoreThanZeroTitle,
    CalculatorMaterialsKeyNeedsToast(:final key) => _needsTitle(key),
    CalculatorBesideNamedSizesToast(:final unit) =>
      l10n.calculatorToastLastKeyPressDidNothingTitle(_unitKeyName(unit)),
    CalculatorOnlyHeightGoesWithAnAreaToast(:final key) ||
    CalculatorAreaAndHeightMakeAVolumeToast(:final key) ||
    CalculatorSizeDoesNotGoWithAnAreaToast(:final key) ||
    CalculatorSizeDoesNotGoWithAVolumeToast(
      :final key,
    ) => l10n.calculatorToastLastKeyPressDidNothingTitle(displayLabel(key)),
    CalculatorSidesTakesACountToast(:final unit) =>
      l10n.calculatorToastLastKeyPressDidNothingTitle(_unitKeyName(unit)),
    CalculatorPartNeedsItsLengthUnitToast(:final refusedUnit) =>
      l10n.calculatorToastLastKeyPressDidNothingTitle(
        _unitKeyName(refusedUnit),
      ),
    CalculatorPartHasNoUnitYetToast(:final number) =>
      l10n.calculatorToastPartHasNoUnitYetTitle(number),
    CalculatorFractionHasNoUnitYetToast(:final fraction) =>
      l10n.calculatorToastPartHasNoUnitYetTitle(fraction),
    CalculatorPartRefusesUnitToast(
      refusedUnit: Unit(dimension: Dimension.weight),
    ) =>
      l10n.calculatorToastCannotAddAWeightTitle,
    CalculatorPartRefusesUnitToast(:final refusedUnit) =>
      l10n.calculatorToastCannotAppendTitle(unitName(refusedUnit)),
    CalculatorAlreadyInUnitToast(value: Length(), :final unit) =>
      l10n.calculatorToastAlreadyInUnitTitle(unitName(unit)),
    CalculatorAlreadyInUnitToast(:final value, :final unit) =>
      l10n.calculatorToastAlreadyInUnitTitle(
        _unitInWords(value) ?? unitName(unit),
      ),
    CalculatorNotSavedToHistoryToast() =>
      l10n.calculatorToastNotSavedToHistoryTitle,
    CalculatorStillInHistoryToast() => l10n.calculatorToastStillInHistoryTitle,
    CalculatorPartUnderSixtyToast() => l10n.calculatorToastPartUnderSixtyTitle,
    CalculatorMinutesTwoDigitsToast() || CalculatorMinutesThirdDigitToast() =>
      l10n.calculatorToastMinutesTwoDigitsTitle,
    CalculatorSecondsTwoDigitsToast() =>
      l10n.calculatorToastSecondsTwoDigitsTitle,
    CalculatorAngleThreePartsToast() =>
      l10n.calculatorToastAngleThreePartsTitle,
    CalculatorRangeWarningToast(:final warning) => switch (warning) {
      CalculatorRangeWarning.pitchUnderRightAngle =>
        l10n.calculatorToastPitchUnderRightAngleTitle,
      CalculatorRangeWarning.pitchAtLeastZero =>
        l10n.calculatorToastPitchAtLeastZeroTitle,
      CalculatorRangeWarning.flatPitchHasNoRun =>
        l10n.calculatorToastFlatPitchHasNoRunTitle,
      CalculatorRangeWarning.slopeAboveZero =>
        l10n.calculatorToastSlopeAboveZeroTitle,
    },
    CalculatorPercentNeedsANumberToast() ||
    CalculatorTypeANumberFirstToast() ||
    CalculatorEqualsNeedsANumberToast() ||
    CalculatorBracketNeedsANumberToast() =>
      l10n.calculatorToastTypeANumberFirstTitle,
    CalculatorFinishTheEditToast() => l10n.calculatorToastFinishTheEditTitle,
    CalculatorTypeADivisorFirstToast() =>
      l10n.calculatorToastTypeADivisorFirstTitle,
    CalculatorAddAnOperatorFirstToast() =>
      l10n.calculatorToastAddAnOperatorFirstTitle,
    CalculatorPercentNeedsAnOperatorToast() =>
      l10n.calculatorToastPercentNeedsAnOperatorTitle,
    CalculatorAlreadyAPercentToast() =>
      l10n.calculatorToastAlreadyAPercentTitle,
    CalculatorPercentTakesNoUnitToast() =>
      l10n.calculatorToastPercentTakesNoUnitTitle,
    CalculatorPercentHasNoUnitToast() =>
      l10n.calculatorToastPercentHasNoUnitTitle,
    CalculatorPercentDividesByZeroToast() =>
      l10n.calculatorToastCannotDivideByZeroTitle,
    CalculatorBracketDividesByZeroToast() => errorTitle(
      CalculationError.divisionByZero,
    ),
    CalculatorTooLargeToast() => l10n.calculatorErrorTooLarge,
    CalculatorTooManyDigitsToast() => l10n.calculatorToastTooManyDigitsTitle,
    CalculatorBracketTooLargeToast(:final key?) =>
      l10n.calculatorToastLastKeyPressDidNothingTitle(keyLabel(key)),
    CalculatorBracketTooLargeToast(isBelow: true) =>
      l10n.calculatorToastBracketBelowTheLimitTitle,
    CalculatorBracketTooLargeToast() =>
      l10n.calculatorToastBracketTooLargeTitle,
  };

  /// The result named beside a card's message — "Calc 60ft²", or "Calc
  /// 60ft² carried forward" (rule 4.9) — or the keys and the error of a
  /// tape that ended in one ("9999999 × 9999999 = Over 19,999,999.99",
  /// decision tree rows 35 and 153), or a named answer that was Too large
  /// ("Area Over 19,999,999.99"); `null` when the toast names none.
  String? toastHighlight(CalculatorToast toast) => switch (toast) {
    CalculatorSavedToHistoryToast(
      :final resultText,
      :final resultKey,
      :final error,
      :final isBelowTheLimit,
      :final carriedForward,
    )
        when resultText != null || error != null =>
      switch ([
        if (resultKey != null) displayLabel(resultKey),
        ?resultText,
        if (error != null) ...[
          if (resultText != null) equalsSign,
          _errorOnTheCard(error, isBelowTheLimit: isBelowTheLimit),
        ],
      ].join(' ')) {
        final named when carriedForward =>
          l10n.calculatorToastSavedToHistoryCarriedForward(named),
        final named => named,
      },
    CalculatorToast() => null,
  };

  /// What the history Alerts call a tape (decision tree row 600): the name
  /// on its "Saved to history" card, "Area 120ft²", or the whole tape as
  /// typed when the card names none, "12 × 5 +".
  String tapeName(CalculatorTapeName name) =>
      toastHighlight(name.card) ??
      [
        for (final step in name.steps)
          [
            ?step.operator?.symbol,
            if (step.key case final key?) displayLabel(key),
            if (step.text.isNotEmpty) step.text,
          ].join(' '),
      ].join(' ');

  String _errorOnTheCard(
    CalculationError error, {
    required bool isBelowTheLimit,
  }) => error == CalculationError.outOfRange
      ? _limitText(isBelow: isBelowTheLimit)
      : errorTitle(error);

  /// The body of [toast], in the words of UX Design Doc Section 5.
  String toastBody(CalculatorToast toast) => switch (toast) {
    CalculatorFinishValueToast(value: '') => l10n.calculatorToastValueEmptyBody,
    CalculatorFinishValueToast(:final value) =>
      l10n.calculatorToastFinishValueBody(value),
    CalculatorTypeNewFirstValueToast() => l10n.calculatorToastTypeNewFirstValue,
    CalculatorResultRemovedToast(keys: [final key]) =>
      l10n.calculatorToastResultRemoved(displayLabel(key)),
    CalculatorResultRemovedToast(keys: [final first, final second]) =>
      l10n.calculatorToastResultsRemovedBoth(
        displayLabel(first),
        displayLabel(second),
      ),
    CalculatorResultRemovedToast(keys: [final first, ...final more]) =>
      l10n.calculatorToastResultsRemovedMore(displayLabel(first), more.length),
    CalculatorResultRemovedToast(keys: []) => '',
    CalculatorEditingGroupToast() => l10n.calculatorToastEditingGroup,
    CalculatorSavedToHistoryToast() => l10n.calculatorToastSavedToHistory,
    CalculatorCannotAppendUnitToast(:final value, :final unit) =>
      l10n.calculatorToastCannotAppendBody(value, unitName(unit)),
    CalculatorNeedsLengthToast(:final unit) =>
      l10n.calculatorToastNeedsLengthBody(unitKeyFace(unit)),
    CalculatorPitchUnitToast(:final value, readsRise: true, :final unit) =>
      l10n.calculatorToastPitchKeepsRiseBody(value, unit.name),
    CalculatorPitchUnitToast(:final value) => l10n.calculatorToastPitchUnitBody(
      value,
    ),
    CalculatorKeepsLengthToast(:final key, :final unit, :final value) =>
      l10n.calculatorToastKeepsLengthBody(
        unitName(unit),
        value,
        displayLabel(key),
      ),
    CalculatorDigitNotAddedToast(:final value) =>
      l10n.calculatorToastDigitNotAddedBody(value),
    CalculatorNothingToComputeToast(:final value) =>
      l10n.calculatorToastNothingToComputeBody(value),
    CalculatorSizeNotAddedToast() => l10n.calculatorToastSizeNotAddedBody,
    final CalculatorIncompatibleKindsToast toast => clashBody(toast),
    CalculatorAreaMoreThanZeroToast() =>
      l10n.calculatorToastAreaMoreThanZeroBody,
    CalculatorNoSizesToast() => l10n.calculatorToastNoSizesBody,
    CalculatorLengthMoreThanZeroToast() =>
      l10n.calculatorToastLengthMoreThanZeroBody,
    CalculatorVolumeMoreThanZeroToast() =>
      l10n.calculatorToastVolumeMoreThanZeroBody,
    final CalculatorMaterialsKeyNeedsToast toast => needsBody(toast),
    CalculatorBesideNamedSizesToast(
      raisesToAVolume: true,
      sizeKeys: [final key],
      sizeValues: [final size],
      :final number,
      :final unit,
    ) =>
      l10n.calculatorToastGoesWithAnAreaNotAVolumeBody(
        displayLabel(key),
        size,
        number,
        unit.suffix,
      ),
    CalculatorBesideNamedSizesToast(
      sizesMakeAnArea: true,
      sizeKeys: [final first, final second, ...],
      sizeValues: [final firstValue, final secondValue, ...],
      :final number,
      :final value,
    ) =>
      l10n.calculatorToastAlreadyMakeAnAreaBody(
        displayLabel(first),
        firstValue,
        displayLabel(second),
        secondValue,
        number,
        value,
      ),
    CalculatorBesideNamedSizesToast(
      sizeKeys: [final first, final second, ...],
      sizeValues: [final firstValue, final secondValue, ...],
      :final number,
      :final unit,
    ) =>
      l10n.calculatorToastDoNotGoWithAnAreaBody(
        displayLabel(first),
        firstValue,
        displayLabel(second),
        secondValue,
        number,
        unit.suffix,
      ),
    CalculatorBesideNamedSizesToast(
      sizeKeys: [final key],
      sizeValues: [final size],
      :final number,
      :final unit,
    ) =>
      l10n.calculatorToastDoesNotGoWithAnAreaBody(
        displayLabel(key),
        size,
        number,
        unit.suffix,
      ),
    CalculatorBesideNamedSizesToast() => '',
    CalculatorOnlyHeightGoesWithAnAreaToast(:final area) =>
      l10n.calculatorToastOnlyHeightGoesWithAnAreaBody(area),
    CalculatorAreaAndHeightMakeAVolumeToast(
      :final height,
      :final area,
      :final volume,
    ) =>
      l10n.calculatorToastAlreadyMakeAVolumeBody(height, area, volume),
    CalculatorSizeDoesNotGoWithAnAreaToast(:final key, :final area) =>
      l10n.calculatorToastSizeDoesNotGoWithAnAreaBody(displayLabel(key), area),
    CalculatorSizeDoesNotGoWithAVolumeToast(:final area?, :final volume) =>
      l10n.calculatorToastHeightGoesWithAnAreaNotAVolumeBody(area, volume),
    CalculatorSizeDoesNotGoWithAVolumeToast(:final key, :final volume) =>
      l10n.calculatorToastSizeDoesNotGoWithAVolumeBody(
        displayLabel(key),
        volume,
      ),
    CalculatorSidesTakesACountToast(:final count, hasItsSize: true) =>
      l10n.calculatorToastSidesCountPressEqualsBody(count),
    CalculatorSidesTakesACountToast(:final count) =>
      l10n.calculatorToastSidesCountPressDiameterBody(count),
    CalculatorPartHasNoUnitYetToast(
      :final value,
      :final unit,
      refusedEquals: true,
    ) =>
      l10n.calculatorToastPartHasNoUnitYetOnEqualsBody(
        _unitKeyName(unit),
        value,
      ),
    CalculatorPartHasNoUnitYetToast(
      :final value,
      :final unit,
      offersEquals: true,
    ) =>
      l10n.calculatorToastPartHasNoUnitYetOrEqualsBody(
        _unitKeyName(unit),
        value,
      ),
    CalculatorPartHasNoUnitYetToast(:final value, :final unit) =>
      l10n.calculatorToastPartHasNoUnitYetBody(_unitKeyName(unit), value),
    CalculatorFractionHasNoUnitYetToast(:final fraction, :final value) =>
      l10n.calculatorToastFractionHasNoUnitYetBody(
        _unitKeyName(Unit.inch),
        value,
        fraction,
      ),
    CalculatorPartRefusesUnitToast(
      refusedUnit: Unit(dimension: Dimension.weight),
      :final typed,
      :final value,
      :final unit,
    ) =>
      l10n.calculatorToastPartIsALengthBody(typed, _unitKeyName(unit), value),
    CalculatorPartRefusesUnitToast(:final value, :final unit) =>
      l10n.calculatorToastStaysInOneSystemBody(_unitKeyName(unit), value),
    CalculatorPartNeedsItsLengthUnitToast(
      :final finished,
      :final number,
      :final value,
      :final unit,
    ) =>
      l10n.calculatorToastPartNeedsItsLengthUnitBody(
        finished,
        number,
        _unitKeyName(unit),
        value,
      ),
    final CalculatorAlreadyInUnitToast toast => alreadyInUnitBody(toast),
    CalculatorNotSavedToHistoryToast(:final name) =>
      l10n.calculatorToastNotSavedToHistoryBody(tapeName(name)),
    CalculatorStillInHistoryToast(:final name) =>
      l10n.calculatorToastStillInHistoryBody(tapeName(name)),
    CalculatorPartUnderSixtyToast() => l10n.calculatorToastPartUnderSixtyBody,
    CalculatorMinutesTwoDigitsToast() =>
      l10n.calculatorToastMinutesTwoDigitsBody,
    CalculatorMinutesThirdDigitToast() => l10n.calculatorToastRemoveADigitBody,
    CalculatorSecondsTwoDigitsToast() ||
    CalculatorAngleThreePartsToast() => l10n.calculatorToastFinishTheAngleBody,
    CalculatorRangeWarningToast(
      warning: CalculatorRangeWarning.slopeAboveZero,
    ) =>
      l10n.calculatorToastEditTheSlopeChipBody,
    CalculatorRangeWarningToast() => l10n.calculatorToastEditThePitchChipBody,
    CalculatorPercentNeedsANumberToast(:final operator) =>
      l10n.calculatorToastPercentAfterOperatorBody(operator),
    CalculatorTypeANumberFirstToast(:final operator) =>
      l10n.calculatorToastTypeANumberOrBackspaceBody(operator),
    CalculatorEqualsNeedsANumberToast(:final operator) =>
      l10n.calculatorToastTypeANumberThenEqualsBody(operator),
    CalculatorBracketNeedsANumberToast(:final operator) =>
      l10n.calculatorToastTypeANumberThenBracketBody(operator),
    CalculatorTypeADivisorFirstToast() =>
      l10n.calculatorToastTypeADivisorFirstBody,
    CalculatorFinishTheEditToast() => l10n.calculatorToastFinishTheEditBody,
    CalculatorAddAnOperatorFirstToast() =>
      l10n.calculatorToastAddAnOperatorFirstBody,
    CalculatorPercentNeedsAnOperatorToast(insideABracket: true) =>
      l10n.calculatorToastPercentNeedsAnOperatorInBracketBody,
    CalculatorPercentNeedsAnOperatorToast() =>
      l10n.calculatorToastPercentNeedsAnOperatorBody,
    CalculatorAlreadyAPercentToast() => l10n.calculatorToastAlreadyAPercentBody,
    CalculatorPercentTakesNoUnitToast() =>
      l10n.calculatorToastPercentTakesNoUnitBody,
    CalculatorPercentHasNoUnitToast() =>
      l10n.calculatorToastPercentHasNoUnitBody,
    CalculatorPercentDividesByZeroToast(:final bracket) =>
      l10n.calculatorToastPercentBracketIsZeroBody(bracket),
    CalculatorBracketDividesByZeroToast() =>
      l10n.calculatorToastBracketDividesByZeroBody,
    CalculatorTooLargeToast() => l10n.calculatorToastTooLargeBody,
    CalculatorTooManyDigitsToast() => l10n.calculatorToastTooManyDigitsBody,
    CalculatorBracketTooLargeToast(key: _?, isBelow: true) =>
      l10n.calculatorToastKeyInBracketBelowTheLimitBody,
    CalculatorBracketTooLargeToast(key: _?) =>
      l10n.calculatorToastKeyInBracketTooLargeBody,
    CalculatorBracketTooLargeToast() => l10n.calculatorToastBracketTooLargeBody,
  };

  String _untranslated(String id) {
    assert(false, 'No localized label for calculator id "$id"');
    return id;
  }
}
