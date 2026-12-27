import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/features/calculator/presentation/pages/calculator_page.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/router/testing/fake_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../utils/calculator_test_harness.dart';

void main() {
  testWidgets('renders a Scaffold using the core page background color', (
    tester,
  ) async {
    final theme = CoreTheme.light();

    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: calculatorBlocForTests,
        ),
      ),
    );

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));

    expect(scaffold.backgroundColor, equals(theme.coreColors.pageBackground));
  });

  testWidgets(
    'keys carry the domain ids CalculatorMath matches on, not display text',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: CoreTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CalculatorPage(
            router: FakeAppRouter(),
            calculatorBlocFactory: calculatorBlocForTests,
          ),
        ),
      );

      final keyboard = tester.widget<CoreKeyboard>(find.byType(CoreKeyboard));
      final ids = [
        for (final group in keyboard.allGroups)
          for (final key in group.keys) key.id,
      ];

      // The engine's rules read named values by these exact ids
      // (DeterministicRules); renaming one here silently breaks its rule.
      expect(ids, containsAll(<String>['Rise', 'Run', 'Length', 'Fence']));
    },
  );

  testWidgets('every key label comes from the localization layer', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: calculatorBlocForTests,
        ),
      ),
    );

    final l10n = AppLocalizations.of(
      tester.element(find.byType(CoreKeyboard)),
    )!;
    final keyboard = tester.widget<CoreKeyboard>(find.byType(CoreKeyboard));
    final labelsById = {
      for (final group in keyboard.allGroups)
        for (final key in group.keys) key.id: key.label,
    };

    // A key whose id is missing from the resolver falls through to the raw id.
    // Pinning every pair here means a new key without an ARB entry, or a
    // swapped id-to-label mapping, fails.
    final expectedLabelById = <String, String>{
      'Width': l10n.calculatorKeyWidth,
      'Length': l10n.calculatorKeyLength,
      'Height': l10n.calculatorKeyHeight,
      'Pitch': l10n.calculatorKeyPitch,
      'Run': l10n.calculatorKeyRun,
      'Rise': l10n.calculatorKeyRise,
      'Diag': l10n.calculatorKeyDiag,
      'Slope': l10n.calculatorKeySlope,
      'Diameter': l10n.calculatorKeyDiameter,
      'Radius': l10n.calculatorKeyRadius,
      'Sides': l10n.calculatorKeySides,
      'Chord': l10n.calculatorKeyChord,
      'Arc': l10n.calculatorKeyArc,
      'ColCon': l10n.calculatorKeyColCone,
      'Msnry': l10n.calculatorKeyMsnry,
      'Drywal': l10n.calculatorKeyDrywal,
      'Footng': l10n.calculatorKeyFootng,
      'Fence': l10n.calculatorKeyFence,
      'Qty@OC': l10n.calculatorKeyQtyAtOc,
      'Cost': l10n.calculatorKeyCost,
      'Weight': l10n.calculatorKeyWeight,
      'bf': l10n.calculatorKeyBdFt,
      'm': l10n.calculatorKeyMetre,
      'cm': l10n.calculatorKeyCentimetre,
      'mm': l10n.calculatorKeyMillimetre,
      'lbs': l10n.calculatorKeyLbs,
      'kg': l10n.calculatorKeyKg,
      'ton': l10n.calculatorKeyTons,
      'mton': l10n.calculatorKeyMetricTons,
      'SIN': l10n.calculatorKeySin,
      'COS': l10n.calculatorKeyCos,
      'TAN': l10n.calculatorKeyTan,
      'ASIN': l10n.calculatorKeyAsin,
      'ACOS': l10n.calculatorKeyAcos,
      'ATAN': l10n.calculatorKeyAtan,
      'DMS': l10n.calculatorKeyDms,
    };

    expect(labelsById.keys.toSet(), equals(expectedLabelById.keys.toSet()));
    for (final entry in expectedLabelById.entries) {
      expect(
        labelsById[entry.key],
        equals(entry.value),
        reason: 'key "${entry.key}" mapped to wrong label',
      );
    }
  });

  testWidgets(
    'the keyboard carries the prototype\'s five groups in its order',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: CoreTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CalculatorPage(
            router: FakeAppRouter(),
            calculatorBlocFactory: calculatorBlocForTests,
          ),
        ),
      );

      final l10n = AppLocalizations.of(
        tester.element(find.byType(CoreKeyboard)),
      )!;
      final keyboard = tester.widget<CoreKeyboard>(find.byType(CoreKeyboard));

      expect(
        [for (final group in keyboard.allGroups) group.name.label],
        equals([
          l10n.calculatorGroupBasicGeometry,
          l10n.calculatorGroupShapes,
          l10n.calculatorGroupMaterials,
          l10n.calculatorGroupUnit,
          l10n.calculatorGroupTrigonometry,
        ]),
      );
      expect([
        for (final group in keyboard.allGroups) group.keys.length,
      ], equals([8, 8, 7, 8, 7]));
      expect(keyboard.groupAccentColors, hasLength(5));
      expect(
        keyboard.groupAccentColors.keys.toSet(),
        equals({for (final group in keyboard.allGroups) group.name}),
      );
    },
  );

  testWidgets('a group is coloured by its id, not by its position', (
    tester,
  ) async {
    final theme = CoreTheme.light();
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: calculatorBlocForTests,
        ),
      ),
    );

    final colors = theme.coreColors;
    final keyboard = tester.widget<CoreKeyboard>(find.byType(CoreKeyboard));
    final accentsById = {
      for (final entry in keyboard.groupAccentColors.entries)
        entry.key.id: entry.value,
    };

    expect(
      accentsById,
      equals({
        'Basic Geometry': colors.keyboardGroupGeometry,
        'Shapes': colors.keyboardGroupShapes,
        'Materials': colors.keyboardGroupMaterials,
        'Unit': colors.keyboardGroupUnit,
        'Trigonometry': colors.keyboardGroupTrigonometry,
      }),
    );
  });

  testWidgets('an abbreviated key hands its full name to the keyboard', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: calculatorBlocForTests,
        ),
      ),
    );

    final l10n = AppLocalizations.of(
      tester.element(find.byType(CoreKeyboard)),
    )!;
    final keyboard = tester.widget<CoreKeyboard>(find.byType(CoreKeyboard));
    final semanticsById = {
      for (final group in keyboard.allGroups)
        for (final key in group.keys) key.id: key.semanticLabel,
    };
    final facesById = {
      for (final group in keyboard.allGroups)
        for (final key in group.keys) key.id: key.label,
    };

    expect(semanticsById['Msnry'], equals(l10n.calculatorKeyMsnryFullName));
    expect(semanticsById['Drywal'], equals(l10n.calculatorKeyDrywalFullName));
    expect(semanticsById['Qty@OC'], equals(l10n.calculatorKeyQtyAtOcFullName));
    expect(semanticsById['bf'], equals(l10n.calculatorKeyBdFtFullName));
    expect(semanticsById['DMS'], equals(l10n.calculatorKeyDmsFullName));
    expect(semanticsById['Width'], isNull);
    expect(semanticsById['Fence'], isNull);
    expect(semanticsById['ton'], isNull);
    final abbreviated = semanticsById.entries.where((e) => e.value != null);
    expect(abbreviated, hasLength(20));
    for (final entry in abbreviated) {
      expect(
        entry.value,
        isNot(equals(facesById[entry.key])),
        reason: entry.key,
      );
    }
  });

  testWidgets('a key belongs to the group whose id it names', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: calculatorBlocForTests,
        ),
      ),
    );

    final keyboard = tester.widget<CoreKeyboard>(find.byType(CoreKeyboard));

    for (final group in keyboard.allGroups) {
      for (final key in group.keys) {
        expect(
          key.groupName,
          equals(group.name.id),
          reason: 'key ${key.id} should name its own group by id',
        );
      }
    }
  });

  testWidgets('the history placeholder is supplied from l10n', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: calculatorBlocForTests,
        ),
      ),
    );

    final l10n = AppLocalizations.of(
      tester.element(find.byType(CoreDisplayArea)),
    )!;
    final displayArea = tester.widget<CoreDisplayArea>(
      find.byType(CoreDisplayArea),
    );

    expect(
      displayArea.historyPlaceholder,
      equals(l10n.calculatorHistoryPlaceholder),
    );
    expect(displayArea.closeSemanticLabel, equals(l10n.closeButton));
  });

  testWidgets('the result label is translated on its way to the display', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: calculatorBlocForTests,
        ),
      ),
    );

    final context = tester.element(find.byType(CoreDisplayArea));
    final l10n = AppLocalizations.of(context)!;
    BlocProvider.of<CalculatorBloc>(context)
      ..add(const CalculatorDigitPressed('2'))
      ..add(const CalculatorUnitSelected(Unit.foot))
      ..add(const CalculatorOperatorPressed(Operator.multiply))
      ..add(const CalculatorDigitPressed('3'))
      ..add(const CalculatorEqualsPressed());
    await tester.pump();

    // The running total lands as a Calc chip, which reaches the display as a
    // result rather than a key and so has no entry on the keyboard.
    final displayArea = tester.widget<CoreDisplayArea>(
      find.byType(CoreDisplayArea),
    );

    expect(displayArea.label, equals(l10n.calculatorResultCalc));
    expect(displayArea.value, equals('6ft 0in'));
    expect(displayArea.dependentKeys, isEmpty);
  });

  testWidgets('an error chip is titled from the localization layer', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: calculatorBlocForTests,
        ),
      ),
    );

    final context = tester.element(find.byType(CoreDisplayArea));
    final l10n = AppLocalizations.of(context)!;
    BlocProvider.of<CalculatorBloc>(context)
      ..add(const CalculatorDigitPressed('7'))
      ..add(const CalculatorDigitPressed('8'))
      ..add(const CalculatorKeySelected('lbs'))
      ..add(const CalculatorOperatorPressed(Operator.divide))
      ..add(const CalculatorDigitPressed('1'))
      ..add(const CalculatorDigitPressed('2'))
      ..add(const CalculatorUnitSelected(Unit.foot))
      ..add(const CalculatorEqualsPressed());
    await tester.pump();

    final displayArea = tester.widget<CoreDisplayArea>(
      find.byType(CoreDisplayArea),
    );
    expect(displayArea.label, equals(l10n.calculatorErrorDimension));
    expect(displayArea.chipsList.last.label, l10n.calculatorErrorDimension);
    expect(
      displayArea.value,
      equals(l10n.calculatorValueError),
      reason: 'the value row reads Error under the title (Section 5)',
    );
  });

  testWidgets('a division by zero is titled from the localization layer', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: calculatorBlocForTests,
        ),
      ),
    );

    final context = tester.element(find.byType(CoreDisplayArea));
    final l10n = AppLocalizations.of(context)!;
    BlocProvider.of<CalculatorBloc>(context)
      ..add(const CalculatorDigitPressed('5'))
      ..add(const CalculatorOperatorPressed(Operator.divide))
      ..add(const CalculatorDigitPressed('0'))
      ..add(const CalculatorEqualsPressed());
    await tester.pump();

    final displayArea = tester.widget<CoreDisplayArea>(
      find.byType(CoreDisplayArea),
    );
    final labels = displayArea.chipsList.map((chip) => chip.label);
    expect(labels, contains(l10n.calculatorErrorDivisionByZero));
    expect(
      displayArea.value,
      equals(l10n.calculatorValueError),
      reason: 'the value row reads Error while the divisor sits reopened',
    );
    expect(
      displayArea.label,
      equals(l10n.calculatorErrorDivisionByZero),
      reason: 'the label reads the error\'s title over Error, with no dots',
    );
    expect(labels, isNot(contains(CalculationError.divisionByZero.name)));
  });

  testWidgets('a pitch answer is titled from the localization layer in each '
      'of its three spellings', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: calculatorBlocForTests,
        ),
      ),
    );

    final context = tester.element(find.byType(CoreDisplayArea));
    final l10n = AppLocalizations.of(context)!;
    final bloc = BlocProvider.of<CalculatorBloc>(context)
      ..add(const CalculatorKeySelected('Rise'))
      ..add(const CalculatorDigitPressed('8'))
      ..add(const CalculatorUnitSelected(Unit.foot))
      ..add(const CalculatorKeySelected('Run'))
      ..add(const CalculatorDigitPressed('6'))
      ..add(const CalculatorUnitSelected(Unit.foot));
    String? lastLabel() => tester
        .widget<CoreDisplayArea>(find.byType(CoreDisplayArea))
        .chipsList
        .last
        .label;
    for (final title in [
      l10n.calculatorAnswerPitchRise,
      l10n.calculatorAnswerPitchDegrees,
      l10n.calculatorAnswerPitchGrade,
    ]) {
      bloc.add(const CalculatorKeySelected('Pitch'));
      await tester.pumpAndSettle();
      expect(lastLabel(), title);
    }
  });

  testWidgets('a length too small to keep is titled Too small from the '
      'localization layer', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: calculatorBlocForTests,
        ),
      ),
    );

    final context = tester.element(find.byType(CoreDisplayArea));
    final l10n = AppLocalizations.of(context)!;
    final bloc = BlocProvider.of<CalculatorBloc>(context)
      ..add(const CalculatorDigitPressed('1'))
      ..add(const CalculatorUnitSelected(Unit.inch));
    for (final divisor in const ['9999999', '9999999', '9999999']) {
      bloc.add(const CalculatorOperatorPressed(Operator.divide));
      for (final digit in divisor.split('')) {
        bloc.add(CalculatorDigitPressed(digit));
      }
    }
    bloc.add(const CalculatorEqualsPressed());
    await tester.pump();

    final displayArea = tester.widget<CoreDisplayArea>(
      find.byType(CoreDisplayArea),
    );
    expect(displayArea.label, equals(l10n.calculatorErrorTooSmall));
    expect(displayArea.chipsList.last.label, l10n.calculatorErrorTooSmall);
  });

  testWidgets('a result past the limit is titled Too large from the '
      'localization layer', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: calculatorBlocForTests,
        ),
      ),
    );

    final context = tester.element(find.byType(CoreDisplayArea));
    final l10n = AppLocalizations.of(context)!;
    final bloc = BlocProvider.of<CalculatorBloc>(context);
    for (final digit in '9999999'.split('')) {
      bloc.add(CalculatorDigitPressed(digit));
    }
    bloc.add(const CalculatorUnitSelected(Unit.foot));
    for (final factor in const ['9999999', '9999999']) {
      bloc.add(const CalculatorOperatorPressed(Operator.multiply));
      for (final digit in factor.split('')) {
        bloc.add(CalculatorDigitPressed(digit));
      }
    }
    bloc.add(const CalculatorEqualsPressed());
    await tester.pump();

    final displayArea = tester.widget<CoreDisplayArea>(
      find.byType(CoreDisplayArea),
    );
    expect(displayArea.label, equals(l10n.calculatorErrorTooLarge));
    expect(displayArea.chipsList.last.label, l10n.calculatorErrorTooLarge);
  });

  testWidgets('a trig chip is titled by the full name of its function', (
    tester,
  ) async {
    final fullNameByKey = <String, String Function(AppLocalizations)>{
      'SIN': (l10n) => l10n.calculatorKeySinFullName,
      'COS': (l10n) => l10n.calculatorKeyCosFullName,
      'TAN': (l10n) => l10n.calculatorKeyTanFullName,
      'ASIN': (l10n) => l10n.calculatorKeyAsinFullName,
      'ACOS': (l10n) => l10n.calculatorKeyAcosFullName,
      'ATAN': (l10n) => l10n.calculatorKeyAtanFullName,
    };
    for (final entry in fullNameByKey.entries) {
      await tester.pumpWidget(
        MaterialApp(
          theme: CoreTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CalculatorPage(
            router: FakeAppRouter(),
            calculatorBlocFactory: calculatorBlocForTests,
          ),
        ),
      );

      final context = tester.element(find.byType(CoreDisplayArea));
      final l10n = AppLocalizations.of(context)!;
      BlocProvider.of<CalculatorBloc>(context)
        ..add(const CalculatorDigitPressed('1'))
        ..add(CalculatorKeySelected(entry.key));
      await tester.pump();

      final displayArea = tester.widget<CoreDisplayArea>(
        find.byType(CoreDisplayArea),
      );
      expect(
        displayArea.chipsList.last.label,
        equals(entry.value(l10n)),
        reason: 'the ${entry.key} chip',
      );
    }
  });

  testWidgets('an arctangent of a ratio keeps the ratio after the full name', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CoreTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalculatorPage(
          router: FakeAppRouter(),
          calculatorBlocFactory: calculatorBlocForTests,
        ),
      ),
    );

    final context = tester.element(find.byType(CoreDisplayArea));
    final l10n = AppLocalizations.of(context)!;
    BlocProvider.of<CalculatorBloc>(context)
      ..add(const CalculatorKeySelected('ATAN'))
      ..add(const CalculatorDigitPressed('1'))
      ..add(const CalculatorDigitPressed('6'))
      ..add(const CalculatorOperatorPressed(Operator.divide))
      ..add(const CalculatorDigitPressed('1'))
      ..add(const CalculatorDigitPressed('2'))
      ..add(const CalculatorEqualsPressed());
    await tester.pump();

    final displayArea = tester.widget<CoreDisplayArea>(
      find.byType(CoreDisplayArea),
    );
    expect(
      displayArea.chipsList.last.label,
      equals('${l10n.calculatorKeyAtanFullName}(16 ÷ 12)'),
    );
    expect(
      displayArea.label,
      equals('${l10n.calculatorKeyAtanFullName}(16 ÷ 12)'),
    );
  });

  test('every answer name and the equals faces come from the localization '
      'layer', () {
    final l10n = AppLocalizationsEn();
    final labels = CalculatorLabelFormatter(l10n);

    final expectedLabelById = <String, String>{
      DeterministicRules.areaKey: l10n.calculatorAnswerArea,
      DeterministicRules.diagonalKey: l10n.calculatorAnswerDiagonal,
      DeterministicRules.perimeterKey: l10n.calculatorAnswerPerimeter,
      DeterministicRules.volumeKey: l10n.calculatorAnswerVolume,
      DeterministicRules.wallAreaKey: l10n.calculatorAnswerWallArea,
      DeterministicRules.diameterKey: l10n.calculatorKeyDiameter,
      DeterministicRules.radiusKey: l10n.calculatorKeyRadius,
      DeterministicRules.circleAreaKey: l10n.calculatorAnswerCircleArea,
      DeterministicRules.circumferenceKey: l10n.calculatorAnswerCircumference,
      DeterministicRules.polygonAreaKey: l10n.calculatorAnswerPolygonArea,
      DeterministicRules.sideLengthKey: l10n.calculatorAnswerSideLength,
      DeterministicRules.cornerAngleKey: l10n.calculatorAnswerCornerAngle,
      DeterministicRules.arcAngleKey: l10n.calculatorAnswerArcAngle,
      DeterministicRules.arcRadiusKey: l10n.calculatorAnswerArcRadius,
      DeterministicRules.arcLengthKey: l10n.calculatorAnswerArcLength,
      DeterministicRules.pitchRiseKey: l10n.calculatorAnswerPitchRise,
      DeterministicRules.pitchDegreesKey: l10n.calculatorAnswerPitchDegrees,
      DeterministicRules.pitchGradeKey: l10n.calculatorAnswerPitchGrade,
      DeterministicRules.riseKey: l10n.calculatorKeyRise,
      DeterministicRules.runKey: l10n.calculatorKeyRun,
      DeterministicRules.columnKey: l10n.calculatorAnswerColumn,
      DeterministicRules.coneKey: l10n.calculatorAnswerCone,
      Tape.calcKey: l10n.calculatorResultCalc,
      CalculatorState.ansKey: l10n.calculatorEqualsAns,
    };

    for (final entry in expectedLabelById.entries) {
      expect(
        labels.displayLabel(entry.key),
        equals(entry.value),
        reason: 'answer ${entry.key} mapped to wrong label',
      );
      expect(entry.value, isNotEmpty);
    }
    expect(
      expectedLabelById.values.toSet(),
      hasLength(expectedLabelById.length),
    );
  });

  test('the equals key takes a name of up to eight characters, else the = '
      'sign', () {
    final labels = CalculatorLabelFormatter(AppLocalizationsEn());

    expect(labels.equalsLabel(null), CalculatorLabelFormatter.equalsSign);
    expect(labels.equalsLabel(DeterministicRules.areaKey), 'Area');
    expect(labels.equalsLabel(Tape.calcKey), 'Calc');
    expect(labels.equalsLabel(CalculatorState.ansKey), 'Ans');
    expect(labels.equalsLabel(CalculatorState.updateKey), 'Update');
    expect(labels.equalsLabel(DeterministicRules.diagonalKey), 'Diagonal');
    expect(labels.equalsLabel(TrigFunction.sine.key), 'Sine');
    expect(
      labels.equalsLabel(TrigFunction.arctangent.key),
      CalculatorLabelFormatter.equalsSign,
    );
    expect(
      labels.equalsLabel(DeterministicRules.pitchRiseKey),
      CalculatorLabelFormatter.equalsSign,
    );
  });

  test('every strip note comes from the localization layer', () {
    final l10n = AppLocalizationsEn();
    final labels = CalculatorLabelFormatter(l10n);

    expect(labels.noteText(null), isNull);
    expect(
      labels.noteText(
        const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: true),
      ),
      l10n.calculatorNotePitchUnderRightAngle,
    );
    expect(
      labels.noteText(
        const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: false),
      ),
      l10n.calculatorNotePitchAtLeastZero,
    );
    expect(
      labels.noteText(const CalculatorFlatPitchHasNoRunNote()),
      l10n.calculatorNoteFlatPitchHasNoRun,
    );
    expect(
      labels.noteText(const CalculatorSlopeOutOfRangeNote()),
      l10n.calculatorNoteSlopeAboveZero,
    );
    expect(
      labels.noteText(const CalculatorPitchHasNoDmsNote()),
      l10n.calculatorNotePitchHasNoDms,
    );
    expect(
      labels.noteText(
        const CalculatorTrigCannotAnswerNote(TrigFunction.arccosine),
      ),
      l10n.calculatorNoteTrigCannotAnswer(l10n.calculatorKeyAcosFullName),
    );
  });

  test('a pill is drawn as the kind its id names', () {
    final l10n = AppLocalizationsEn();

    final labels = CalculatorLabelFormatter(l10n);

    final toggle = labels.pill(DependentKeyId.across, 'corners');
    final editable = labels.pill(DependentKeyId.rate, '4.5');

    expect(toggle.kind, equals(CoreDependentKeyKind.toggle));
    expect(toggle.label, equals(l10n.calculatorPillAcross));
    expect(toggle.value, equals('corners'));
    expect(editable.kind, equals(CoreDependentKeyKind.editable));
  });

  testWidgets(
    'every dependent-key pill has a name from the localization layer',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: CoreTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CalculatorPage(
            router: FakeAppRouter(),
            calculatorBlocFactory: calculatorBlocForTests,
          ),
        ),
      );

      final l10n = AppLocalizations.of(
        tester.element(find.byType(CoreDisplayArea)),
      )!;
      final expectedLabelById = <DependentKeyId, String>{
        DependentKeyId.onCentre: l10n.calculatorPillOnCentre,
        DependentKeyId.sheetSize: l10n.calculatorPillSheetSize,
        DependentKeyId.pieceSize: l10n.calculatorPillPieceSize,
        DependentKeyId.crossSection: l10n.calculatorPillCrossSection,
        DependentKeyId.railsPerSection: l10n.calculatorPillRailsPerSection,
        DependentKeyId.rate: l10n.calculatorPillRate,
        DependentKeyId.waste: l10n.calculatorPillWaste,
        DependentKeyId.density: l10n.calculatorPillDensity,
        DependentKeyId.across: l10n.calculatorPillAcross,
      };

      expect(
        expectedLabelById.keys.toSet(),
        equals(DependentKeyId.values.toSet()),
      );
      for (final entry in expectedLabelById.entries) {
        expect(
          CalculatorLabelFormatter(l10n).pillLabel(entry.key),
          equals(entry.value),
          reason: 'pill ${entry.key.name} mapped to wrong label',
        );
        expect(entry.value, isNotEmpty);
      }
      expect(
        expectedLabelById.values.toSet(),
        hasLength(DependentKeyId.values.length),
      );
    },
  );

  testWidgets(
    'the keyboard lists the groups in the order the bloc holds, and the '
    'group on the keyboard follows its own place (Section 1.5)',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: CoreTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CalculatorPage(
            router: FakeAppRouter(),
            calculatorBlocFactory: calculatorBlocForTests,
          ),
        ),
      );
      final bloc = BlocProvider.of<CalculatorBloc>(
        tester.element(find.byType(CoreKeyboard)),
      );

      bloc.add(const CalculatorGroupSelected(2));
      await tester.pump();
      bloc.add(const CalculatorGroupsReordered(oldIndex: 4, newIndex: 0));
      await tester.pump();
      await tester.pump();

      final keyboard = tester.widget<CoreKeyboard>(find.byType(CoreKeyboard));
      expect(
        [for (final group in keyboard.allGroups) group.name.id],
        equals(const [
          CalculatorGroupId.trigonometry,
          CalculatorGroupId.basicGeometry,
          CalculatorGroupId.shapes,
          CalculatorGroupId.materials,
          CalculatorGroupId.unit,
        ]),
      );
      expect(keyboard.currentGroup.id, CalculatorGroupId.materials);
    },
  );

  testWidgets(
    'the keyboard\'s reorder callback, the one a drag in "View all" fires, '
    'reaches the bloc as a reorder',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: CoreTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CalculatorPage(
            router: FakeAppRouter(),
            calculatorBlocFactory: calculatorBlocForTests,
          ),
        ),
      );
      final bloc = BlocProvider.of<CalculatorBloc>(
        tester.element(find.byType(CoreKeyboard)),
      );

      tester.widget<CoreKeyboard>(find.byType(CoreKeyboard)).onGroupsReordered!(
        0,
        2,
      );
      await tester.pump();
      await tester.pump();

      expect(
        bloc.state.groupOrder,
        equals(const [
          CalculatorGroupId.shapes,
          CalculatorGroupId.materials,
          CalculatorGroupId.basicGeometry,
          CalculatorGroupId.unit,
          CalculatorGroupId.trigonometry,
        ]),
      );
    },
  );

  testWidgets(
    'the bracket key and the drag handles of "View all" are named by the '
    'localization layer',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: CoreTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CalculatorPage(
            router: FakeAppRouter(),
            calculatorBlocFactory: calculatorBlocForTests,
          ),
        ),
      );
      final l10n = AppLocalizations.of(
        tester.element(find.byType(CoreKeyboard)),
      )!;
      final keyboard = tester.widget<CoreKeyboard>(find.byType(CoreKeyboard));

      expect(
        keyboard.semantics.controlLabel(ControlAction.paren),
        l10n.calculatorBracketKeySemantics,
      );
      expect(
        keyboard.semantics.controlHint(ControlAction.paren),
        l10n.calculatorBracketKeyHint,
      );
      expect(
        keyboard.semantics.reorderHandle(l10n.calculatorGroupShapes),
        l10n.calculatorReorderGroupSemantics(l10n.calculatorGroupShapes),
      );
    },
  );
}
