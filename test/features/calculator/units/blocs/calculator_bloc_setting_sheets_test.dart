import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/calculator_bloc_test_setup.dart';

void main() {
  setUpCalculatorBloc();

  group('CalculatorBloc', () {
    group('W1 2/4: the setting sheets', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'a setting sheet opens on request, closes without a change, and '
        'Update re-renders the results, saves and signals the toast '
        '(walkthrough 22.2)',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          bloc
            ..add(const CalculatorDigitPressed('1'))
            ..add(const CalculatorDigitPressed('0'))
            ..add(const CalculatorUnitSelected(Unit.inch))
            ..add(const CalculatorOperatorPressed(Operator.divide))
            ..add(const CalculatorDigitPressed('3'))
            ..add(const CalculatorEqualsPressed())
            ..add(
              const CalculatorSettingSheetOpened(
                CalculatorSetting.fractionResolution,
              ),
            )
            ..add(const CalculatorSettingSheetClosed())
            ..add(
              const CalculatorSettingSheetOpened(
                CalculatorSetting.fractionResolution,
              ),
            )
            ..add(
              const CalculatorSettingUpdated(
                CalculatorSetting.fractionResolution,
                'half',
              ),
            );
          await bloc.stream.firstWhere(
            (s) => s.settingSaved == CalculatorSetting.fractionResolution,
          );
        },
        skip: 5,
        expect: () => [
          tapeState(pressed('1 0 in ÷ 3 =')),
          tapeState(pressed('1 0 in ÷ 3 =')).copyWith(
            openSettingSheet: () => CalculatorSetting.fractionResolution,
          ),
          tapeState(pressed('1 0 in ÷ 3 =')),
          tapeState(pressed('1 0 in ÷ 3 =')).copyWith(
            openSettingSheet: () => CalculatorSetting.fractionResolution,
          ),
          tapeState(
            pressed('1 0 in ÷ 3 =').withPreferences(
              const CalculatorPreferences(
                fractionResolution: FractionResolution.half,
              ),
            ),
          ),
          tapeState(
            pressed('1 0 in ÷ 3 =').withPreferences(
              const CalculatorPreferences(
                fractionResolution: FractionResolution.half,
              ),
            ),
          ).copyWith(settingSaved: () => CalculatorSetting.fractionResolution),
        ],
        verify: (bloc) {
          expect(tapeState(pressed('1 0 in ÷ 3 =')).valueText, '0ft 3-5/16in');
          expect(bloc.state.valueText, '0ft 3-1/2in');
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['10in', '÷3', '0ft 3-1/2in'],
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the ton, metre and density sheets each apply their option, and the '
        'next key clears the toast signal',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          bloc.add(
            const CalculatorSettingUpdated(
              CalculatorSetting.tonDefinition,
              'longTon',
            ),
          );
          await bloc.stream.firstWhere((s) => s.settingSaved != null);
          bloc.add(
            const CalculatorSettingUpdated(
              CalculatorSetting.metreDisplay,
              'threeDecimals',
            ),
          );
          await bloc.stream.firstWhere((s) => s.settingSaved != null);
          bloc.add(
            const CalculatorSettingUpdated(
              CalculatorSetting.densityUnit,
              'kilogramsPerCubicMetre',
            ),
          );
          await bloc.stream.firstWhere((s) => s.settingSaved != null);
          bloc.add(const CalculatorDigitPressed('5'));
        },
        skip: 6,
        expect: () => [
          tapeState(
            pressed(
              '5',
              tape: const Tape(
                preferences: CalculatorPreferences(
                  tonDefinition: TonDefinition.longTon,
                  metreDisplay: MetreDisplay.threeDecimals,
                  densityUnit: DensityUnit.kilogramsPerCubicMetre,
                ),
              ),
            ),
          ),
        ],
        verify: (bloc) async {
          expect(bloc.state.settingSaved, isNull);
          await harness.repository.watchPreferences().firstWhere(
            (preferences) =>
                preferences ==
                const CalculatorPreferences(
                  tonDefinition: TonDefinition.longTon,
                  metreDisplay: MetreDisplay.threeDecimals,
                  densityUnit: DensityUnit.kilogramsPerCubicMetre,
                ),
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an Update with no profile signed in keeps the choice on screen, says '
        'why it was not saved and raises no toast',
        build: () => bloc,
        act: (bloc) async {
          bloc.add(
            const CalculatorSettingUpdated(
              CalculatorSetting.tonDefinition,
              'longTon',
            ),
          );
          await bloc.stream.firstWhere((s) => s.settingSaveFailure != null);
        },
        expect: () => [
          const CalculatorState(
            tape: Tape(
              preferences: CalculatorPreferences(
                tonDefinition: TonDefinition.longTon,
              ),
            ),
          ),
          isA<CalculatorState>()
              .having(
                (s) => s.tape.preferences.tonDefinition,
                'tonDefinition',
                TonDefinition.longTon,
              )
              .having(
                (s) => s.settingSaveFailure,
                'settingSaveFailure',
                isA<UserNotFoundFailure>(),
              )
              .having((s) => s.settingSaved, 'settingSaved', isNull),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a change from another device is applied before and after an '
        'Update, and leaves the toast signal of the save alone',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          harness.announce(
            harness.userWith({
              'calculator': {'pounds_per_ton': 2240},
            }),
          );
          await bloc.stream.firstWhere(
            (s) => s.tape.preferences.tonDefinition == TonDefinition.longTon,
          );
          bloc.add(
            const CalculatorSettingUpdated(
              CalculatorSetting.tonDefinition,
              'shortTon',
            ),
          );
          await bloc.stream.firstWhere((s) => s.settingSaved != null);
          harness.announce(
            harness.userWith({
              'calculator': {'pounds_per_ton': 2240},
            }),
          );
          await bloc.stream.firstWhere(
            (s) => s.tape.preferences.tonDefinition == TonDefinition.longTon,
          );
        },
        skip: 1,
        expect: () => [
          const CalculatorState(),
          const CalculatorState(settingSaved: CalculatorSetting.tonDefinition),
          const CalculatorState(
            tape: Tape(
              preferences: CalculatorPreferences(
                tonDefinition: TonDefinition.longTon,
              ),
            ),
            settingSaved: CalculatorSetting.tonDefinition,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the pill\'s tap switches to the other system, and the sheet\'s '
        'close after Update keeps the toast signal',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.imperial,
          );
          bloc.add(
            const CalculatorSettingUpdated(
              CalculatorSetting.metreDisplay,
              'oneDecimal',
            ),
          );
          await bloc.stream.firstWhere((s) => s.settingSaved != null);
          bloc.add(const CalculatorSettingSheetClosed());
        },
        verify: (bloc) {
          expect(bloc.state.currentUnitSystem, UnitSystem.imperial);
          expect(bloc.state.settingSaved, CalculatorSetting.metreDisplay);
          expect(
            bloc.state.tape.preferences.metreDisplay,
            MetreDisplay.oneDecimal,
          );
        },
      );

      late Completer<void> saveGate;

      blocTest<CalculatorBloc, CalculatorState>(
        'the pill\'s save landing after an Update leaves the toast signal '
        'alone: only a key clears it',
        build: () {
          harness.signIn(harness.userWith({}));
          harness.announce(harness.userWith({}));
          saveGate = Completer<void>();
          harness.authRepository.updateUserProfileGate = saveGate;
          return bloc;
        },
        act: (bloc) async {
          final rowsWritten = harness.authRepository.profileUpdates
              .take(2)
              .toList();
          final echoed = harness.repository.watchPreferences().firstWhere(
            (preferences) => preferences.system == MeasurementSystem.metric,
          );
          bloc
            ..add(
              const CalculatorSettingUpdated(
                CalculatorSetting.tonDefinition,
                'longTon',
              ),
            )
            ..add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          final toastRaised = bloc.stream.firstWhere(
            (s) => s.settingSaved != null,
          );
          saveGate.complete();
          await rowsWritten;
          await echoed;
          await toastRaised;
          await bloc.close();
        },
        skip: 2,
        expect: () => [
          const CalculatorState(
            tape: Tape(
              preferences: CalculatorPreferences(
                system: MeasurementSystem.metric,
                tonDefinition: TonDefinition.longTon,
              ),
            ),
            settingSaved: CalculatorSetting.tonDefinition,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a sheet opening and closing keeps the Alert of the last key: = '
        'with nothing typed is still refused under the sheet and after it',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorEqualsPressed())
          ..add(
            const CalculatorSettingSheetOpened(
              CalculatorSetting.fractionResolution,
            ),
          )
          ..add(const CalculatorSettingSheetClosed()),
        expect: () => [
          const CalculatorState(
            refusal: TapeRefused(TapeRefusal.nothingToCompute),
          ),
          const CalculatorState(
            refusal: TapeRefused(TapeRefusal.nothingToCompute),
            openSettingSheet: CalculatorSetting.fractionResolution,
          ),
          const CalculatorState(
            refusal: TapeRefused(TapeRefusal.nothingToCompute),
          ),
        ],
      );

      test('Update with a new choice and the pill keep the Alert and the save '
          'signal; only the next keypad key clears them (decision tree row '
          '208)', () async {
        harness.signIn(harness.userWith({}));
        const refused = TapeRefused(TapeRefusal.nothingToCompute);
        bloc
          ..add(const CalculatorEqualsPressed())
          ..add(
            const CalculatorSettingSheetOpened(
              CalculatorSetting.fractionResolution,
            ),
          )
          ..add(
            const CalculatorSettingUpdated(
              CalculatorSetting.fractionResolution,
              'half',
            ),
          );
        final saved = await bloc.stream.firstWhere(
          (state) => state.settingSaved != null,
        );
        expect(saved.refusal, refused);

        bloc.add(const CalculatorUnitSystemToggled());
        final toggled = await bloc.stream.firstWhere(
          (state) => state.tape.preferences.system == MeasurementSystem.metric,
        );
        expect(toggled.refusal, refused);
        expect(toggled.settingSaved, CalculatorSetting.fractionResolution);

        bloc.add(const CalculatorDigitPressed('1'));
        final typed = await bloc.stream.firstWhere(
          (state) => state.tape.chips.isNotEmpty,
        );
        expect(typed.refusal, isNull);
        expect(typed.settingSaved, isNull);
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'Update on the choice already in force closes the sheet with no '
        'save and no toast',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) => bloc
          ..add(
            const CalculatorSettingSheetOpened(
              CalculatorSetting.fractionResolution,
            ),
          )
          ..add(
            const CalculatorSettingUpdated(
              CalculatorSetting.fractionResolution,
              'sixteenth',
            ),
          ),
        expect: () => [
          const CalculatorState(
            openSettingSheet: CalculatorSetting.fractionResolution,
          ),
          const CalculatorState(),
        ],
        verify: (bloc) {
          expect(harness.authRepository.mergePreferenceCalls, isEmpty);
          expect(bloc.state.settingSaved, isNull);
        },
      );

      test('a sheet names its options by the setting\'s values and applies '
          'one by its id', () {
        expect(CalculatorSetting.fractionResolution.optionIds, [
          'half',
          'quarter',
          'eighth',
          'sixteenth',
          'thirtySecond',
          'sixtyFourth',
        ]);
        expect(CalculatorSetting.tonDefinition.optionIds, [
          'shortTon',
          'longTon',
        ]);
        expect(CalculatorSetting.metreDisplay.optionIds, [
          'oneDecimal',
          'twoDecimals',
          'threeDecimals',
        ]);
        expect(CalculatorSetting.densityUnit.optionIds, [
          'poundsPerCubicYard',
          'poundsPerCubicFoot',
          'tonsPerCubicYard',
          'kilogramsPerCubicMetre',
        ]);
        for (final setting in CalculatorSetting.values) {
          expect(
            setting.optionIds,
            contains(setting.selectedOptionId(CalculatorPreferences.defaults)),
          );
          for (final id in setting.optionIds) {
            expect(
              setting.selectedOptionId(
                setting.applied(CalculatorPreferences.defaults, id),
              ),
              id,
            );
          }
        }
        expect(
          () => CalculatorSetting.tonDefinition.applied(
            CalculatorPreferences.defaults,
            'stone',
          ),
          throwsArgumentError,
        );
      });
    });
  });
}
