import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/data/models/calculator_preferences_dto.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/calculator_bloc_test_setup.dart';

void main() {
  setUpCalculatorBloc();

  group('CalculatorBloc', () {
    group('W1 1/4: the settings arrive and the pill saves', () {
      const longTon = CalculatorPreferences(
        tonDefinition: TonDefinition.longTon,
      );
      const metric = CalculatorState(
        tape: Tape(
          preferences: CalculatorPreferences(system: MeasurementSystem.metric),
        ),
      );

      Object? written(String key) =>
          harness.authRepository.mergePreferenceCalls.single.value[key];

      blocTest<CalculatorBloc, CalculatorState>(
        'the settings that arrive re-render every result on the tape and '
        'never what was typed (rule 4.14): 44,550lbs as a ton reads 22.28 '
        'under the short ton and 19.89 under the long ton',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          for (final digit in '44550'.split('')) {
            bloc.add(CalculatorDigitPressed(digit));
          }
          bloc
            ..add(const CalculatorKeySelected('lbs'))
            ..add(const CalculatorOperatorPressed(Operator.multiply))
            ..add(const CalculatorDigitPressed('1'))
            ..add(const CalculatorEqualsPressed())
            ..add(const CalculatorKeySelected('ton'));
          await bloc.stream.firstWhere((s) => s.valueText == '22.28 ton');
          harness.announce(
            harness.userWith({
              'calculator': {'pounds_per_ton': 2240},
            }),
          );
          await bloc.stream.firstWhere((s) => s.valueText == '19.89 ton');
        },
        skip: 10,
        expect: () => [
          tapeState(
            pressed('4 4 5 5 0 lbs × 1 = ton').withPreferences(longTon),
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.tape.preferences, longTon);
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['44550lbs', '×1', '19.89 ton'],
          );
        },
      );

      const metricPreferences = CalculatorPreferences(
        system: MeasurementSystem.metric,
        densityUnit: DensityUnit.kilogramsPerCubicMetre,
      );

      void typeKeys(CalculatorBloc bloc, String keys) {
        for (final key in keys.split(' ')) {
          bloc.add(switch (key) {
            'ft' => const CalculatorUnitSelected(Unit.foot),
            'm' => const CalculatorUnitSelected(Unit.metre),
            '+' => const CalculatorOperatorPressed(Operator.add),
            '=' => const CalculatorEqualsPressed(),
            _ => CalculatorDigitPressed(key),
          });
        }
      }

      List<String?> chipTexts(CalculatorState state) => [
        for (final chip in state.chipsList) chip.value,
      ];

      blocTest<CalculatorBloc, CalculatorState>(
        'a mixed result follows the System of units that arrives (rule '
        '4.14; Section 6): 12 ft + 1 m = reads Calc 15ft 3-3/8in, then Calc '
        '4.66m once Metric arrives from the profile',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          typeKeys(bloc, '1 2 ft + 1 m =');
          await bloc.stream.firstWhere((s) => s.valueText == '15ft 3-3/8in');
          harness.announce(
            harness.userWith({
              'calculator': {'system': 'metric'},
            }),
          );
          await bloc.stream.firstWhere((s) => s.valueText == '4.66m');
        },
        skip: 7,
        expect: () => [
          tapeState(
            pressed('1 2 ft + 1 m =').withPreferences(metricPreferences),
          ),
        ],
        verify: (bloc) =>
            expect(chipTexts(bloc.state), ['12ft', '+1m', '4.66m']),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a mixed area follows it too: 12 ft² + 1 m² = reads Calc 22.76ft², '
        'then Calc 2.11m² once Metric arrives',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          typeKeys(bloc, '1 2 ft ft + 1 m m =');
          await bloc.stream.firstWhere((s) => s.valueText == '22.76ft²');
          harness.announce(
            harness.userWith({
              'calculator': {'system': 'metric'},
            }),
          );
          await bloc.stream.firstWhere((s) => s.valueText == '2.11m²');
        },
        skip: 9,
        expect: () => [
          tapeState(
            pressed('1 2 ft ft + 1 m m =').withPreferences(metricPreferences),
          ),
        ],
        verify: (bloc) => expect(chipTexts(bloc.state).last, '2.11m²'),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'from Metric to Imperial the same way: 12 ft + 1 m = under Metric '
        'reads Calc 4.66m, then Calc 15ft 3-3/8in once Imperial arrives',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          harness.announce(
            harness.userWith({
              'calculator': {'system': 'metric'},
            }),
          );
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          typeKeys(bloc, '1 2 ft + 1 m =');
          await bloc.stream.firstWhere((s) => s.valueText == '4.66m');
          harness.announce(
            harness.userWith({
              'calculator': {'system': 'imperial'},
            }),
          );
          await bloc.stream.firstWhere((s) => s.valueText == '15ft 3-3/8in');
        },
        skip: 8,
        expect: () => [
          tapeState(
            pressed(
              '1 2 ft + 1 m =',
              tape: const Tape(preferences: metricPreferences),
            ).withPreferences(CalculatorPreferences.defaults),
          ),
        ],
        verify: (bloc) => expect(chipTexts(bloc.state).last, '15ft 3-3/8in'),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the pill\'s toggle is refused on a tape that is not empty, as the '
        'toggle is: after 12 ft + 1 m = it changes nothing and saves nothing',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) {
          typeKeys(bloc, '1 2 ft + 1 m =');
          bloc.add(const CalculatorUnitSystemToggled());
        },
        skip: 7,
        expect: () => <CalculatorState>[],
        verify: (bloc) {
          expect(bloc.state.currentUnitSystem, UnitSystem.imperial);
          expect(bloc.state.valueText, '15ft 3-3/8in');
          expect(harness.authRepository.updateProfileCalls, isEmpty);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the System of units pill re-renders at once and saves the choice '
        'to the profile, with no toast (walkthrough 22.1)',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          final rowWritten = harness.authRepository.profileUpdates.first;
          final echoed = harness.repository.watchPreferences().skip(1).first;
          bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          await rowWritten;
          expect((await echoed).system, MeasurementSystem.metric);
          await bloc.close();
        },
        expect: () => [metric],
        verify: (bloc) {
          expect(bloc.state.settingSaveFailure, isNull);
          expect(written(CalculatorPreferencesDto.systemKey), 'metric');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the pill\'s tap switches to the other system each time, and the '
        'echo of each save is consumed rather than applied',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          final rowsWritten = harness.authRepository.profileUpdates
              .take(2)
              .toList();
          final echoes = harness.repository
              .watchPreferences()
              .skip(1)
              .take(2)
              .toList();
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.imperial,
          );
          await rowsWritten;
          expect(
            [for (final echo in await echoes) echo.system],
            [MeasurementSystem.metric, MeasurementSystem.imperial],
          );
          await bloc.close();
        },
        expect: () => [metric, const CalculatorState()],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'two Updates of the same setting with no key between raise two toast '
        'signals, since Update clears the old one first (R2, N7)',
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
              CalculatorSetting.tonDefinition,
              'shortTon',
            ),
          );
          await bloc.stream.firstWhere(
            (s) =>
                s.settingSaved != null &&
                s.tape.preferences.tonDefinition == TonDefinition.shortTon,
          );
        },
        expect: () => [
          isA<CalculatorState>()
              .having((s) => s.tape.preferences, 'preferences', longTon)
              .having((s) => s.settingSaved, 'settingSaved', isNull),
          isA<CalculatorState>().having(
            (s) => s.settingSaved,
            'settingSaved',
            CalculatorSetting.tonDefinition,
          ),
          isA<CalculatorState>()
              .having(
                (s) => s.tape.preferences,
                'preferences',
                const CalculatorPreferences(),
              )
              .having((s) => s.settingSaved, 'settingSaved', isNull),
          isA<CalculatorState>()
              .having(
                (s) => s.tape.preferences,
                'preferences',
                const CalculatorPreferences(),
              )
              .having(
                (s) => s.settingSaved,
                'settingSaved',
                CalculatorSetting.tonDefinition,
              ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a failed save\'s failure is cleared by the next Update, and by the '
        'pill, once a save works (R2, N7)',
        build: () => bloc,
        act: (bloc) async {
          bloc.add(
            const CalculatorSettingUpdated(
              CalculatorSetting.tonDefinition,
              'longTon',
            ),
          );
          await bloc.stream.firstWhere((s) => s.settingSaveFailure != null);
          final signedIn = harness.userWith({
            'calculator': {'system': 'metric'},
          });
          harness.signIn(signedIn);
          harness.announce(signedIn);
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          bloc.add(
            const CalculatorSettingUpdated(
              CalculatorSetting.tonDefinition,
              'longTon',
            ),
          );
          await bloc.stream.firstWhere((s) => s.settingSaved != null);
          harness.authManager.setAuthResponse(succeed: false);
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere((s) => s.settingSaveFailure != null);
          await pumpEventQueue();
          harness.authManager.setAuthResponse();
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) =>
                s.currentUnitSystem == UnitSystem.imperial &&
                s.settingSaveFailure == null,
          );
        },
        verify: (bloc) => expect(bloc.state.settingSaveFailure, isNull),
        expect: () => containsAllInOrder([
          isA<CalculatorState>()
              .having((s) => s.tape.preferences, 'preferences', longTon)
              .having((s) => s.settingSaveFailure, 'failure', isNull),
          isA<CalculatorState>().having(
            (s) => s.settingSaveFailure,
            'failure',
            isA<UserNotFoundFailure>(),
          ),
          isA<CalculatorState>()
              .having(
                (s) => s.tape.preferences.system,
                'system',
                MeasurementSystem.metric,
              )
              .having(
                (s) => s.settingSaveFailure,
                'failure',
                isA<UserNotFoundFailure>(),
              ),
          isA<CalculatorState>()
              .having(
                (s) => s.tape.preferences.tonDefinition,
                'ton',
                TonDefinition.longTon,
              )
              .having((s) => s.settingSaveFailure, 'failure', isNull)
              .having((s) => s.settingSaved, 'saved', isNull),
          isA<CalculatorState>().having(
            (s) => s.settingSaved,
            'saved',
            CalculatorSetting.tonDefinition,
          ),
          isA<CalculatorState>().having(
            (s) => s.settingSaveFailure,
            'failure',
            isA<AuthFailure>(),
          ),
          // the echo of the Update's save shows the profile as it holds it,
          // metric, and leaves the failure in place until the next save
          isA<CalculatorState>()
              .having(
                (s) => s.tape.preferences.system,
                'system',
                MeasurementSystem.metric,
              )
              .having(
                (s) => s.settingSaveFailure,
                'failure',
                isA<AuthFailure>(),
              ),
          isA<CalculatorState>()
              .having(
                (s) => s.tape.preferences.system,
                'system',
                MeasurementSystem.imperial,
              )
              .having((s) => s.settingSaveFailure, 'failure', isNull),
        ]),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a save with no profile signed in keeps the choice on screen and '
        'says why it was not saved',
        build: () => bloc,
        act: (bloc) async {
          bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
          await bloc.stream.firstWhere((s) => s.settingSaveFailure != null);
        },
        expect: () => [
          metric,
          isA<CalculatorState>()
              .having(
                (s) => s.tape.preferences.system,
                'system',
                MeasurementSystem.metric,
              )
              .having(
                (s) => s.settingSaveFailure,
                'settingSaveFailure',
                isA<UserNotFoundFailure>(),
              ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'two taps before either is handled switch the system twice, not to '
        'the same system',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          final rowsWritten = harness.authRepository.profileUpdates
              .take(2)
              .toList();
          final echoes = harness.repository
              .watchPreferences()
              .skip(1)
              .take(2)
              .toList();
          bloc
            ..add(const CalculatorUnitSystemToggled())
            ..add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.imperial,
          );
          await rowsWritten;
          await echoes;
          await bloc.close();
        },
        expect: () => [metric, const CalculatorState()],
      );

      late Completer<void> saveGate;

      blocTest<CalculatorBloc, CalculatorState>(
        'two quick taps while the writes are held leave nothing in flight '
        'once both saves return, so every later change from another device '
        'is shown as the profile holds it',
        build: () {
          harness.signIn(harness.userWith({}));
          saveGate = Completer<void>();
          harness.authRepository.updateUserProfileGate = saveGate;
          return bloc;
        },
        act: (bloc) async {
          final rowsWritten = harness.authRepository.profileUpdates
              .take(2)
              .toList();
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.imperial,
          );
          saveGate.complete();
          await rowsWritten;
          harness.announce(
            harness.userWith({
              'calculator': {'system': 'metric', 'pounds_per_ton': 2240},
            }),
          );
          await bloc.stream.firstWhere(
            (s) => s.tape.preferences.tonDefinition == TonDefinition.longTon,
          );
          harness.announce(
            harness.userWith({
              'calculator': {'system': 'imperial', 'pounds_per_ton': 2240},
            }),
          );
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.imperial,
          );
          harness.announce(
            harness.userWith({
              'calculator': {'system': 'metric', 'pounds_per_ton': 2000},
            }),
          );
          await bloc.stream.firstWhere(
            (s) => s.tape.preferences.tonDefinition == TonDefinition.shortTon,
          );
        },
        expect: () => containsAllInOrder([
          metric,
          const CalculatorState(),
          // step 5: metric and long ton from another device are shown as
          // the profile holds them (a metric profile reads density in kg/m³)
          CalculatorState(
            tape: Tape(
              preferences: metric.tape.preferences.copyWith(
                tonDefinition: TonDefinition.longTon,
                densityUnit: DensityUnit.kilogramsPerCubicMetre,
              ),
            ),
          ),
          // step 6: imperial again
          CalculatorState(
            tape: Tape(
              preferences: const CalculatorPreferences(
                tonDefinition: TonDefinition.longTon,
              ),
            ),
          ),
          // step 7: metric again, nothing in flight hides it
          CalculatorState(
            tape: Tape(
              preferences: metric.tape.preferences.copyWith(
                densityUnit: DensityUnit.kilogramsPerCubicMetre,
              ),
            ),
          ),
        ]),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the echo of a save that lands after a newer choice was made does '
        'not take that choice back',
        build: () {
          harness.signIn(harness.userWith({}));
          saveGate = Completer<void>();
          harness.authRepository.updateUserProfileGate = saveGate;
          return bloc;
        },
        act: (bloc) async {
          final rowsWritten = harness.authRepository.profileUpdates
              .take(2)
              .toList();
          final echoes = harness.repository
              .watchPreferences()
              .skip(1)
              .take(2)
              .toList();
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.imperial,
          );
          saveGate.complete();
          await rowsWritten;
          await echoes;
          await bloc.close();
        },
        expect: () => [metric, const CalculatorState()],
        verify: (bloc) {
          expect(
            harness.authRepository.mergePreferenceCalls.map(
              (call) => call.value[CalculatorPreferencesDto.systemKey],
            ),
            ['metric', 'imperial'],
          );
        },
      );

      late Completer<void> fetchGate;

      blocTest<CalculatorBloc, CalculatorState>(
        'a System of units change made before the saved settings arrive '
        'changes only the system: the profile keeps the long ton and the '
        '1/4in step, and the screen keeps metric when they land',
        build: () {
          harness.signIn(
            harness.userWith({
              'calculator': {
                'pounds_per_ton': 2240,
                'fractional_resolution': 4,
              },
            }),
          );
          fetchGate = Completer<void>();
          harness.authRepository.getUserProfileGate = fetchGate;
          return bloc;
        },
        act: (bloc) async {
          final rowWritten = harness.authRepository.profileUpdates.first;
          final echoed = harness.repository.watchPreferences().firstWhere(
            (preferences) => preferences.system == MeasurementSystem.metric,
          );
          bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          fetchGate.complete();
          await rowWritten;
          await echoed;
          await bloc.close();
        },
        expect: () => [
          metric,
          const CalculatorState(
            tape: Tape(
              preferences: CalculatorPreferences(
                system: MeasurementSystem.metric,
                tonDefinition: TonDefinition.longTon,
                fractionResolution: FractionResolution.quarter,
              ),
            ),
          ),
        ],
        verify: (bloc) {
          expect(written(CalculatorPreferencesDto.systemKey), 'metric');
          expect(written(CalculatorPreferencesDto.poundsPerTonKey), 2240);
          expect(written(CalculatorPreferencesDto.fractionResolutionKey), 4);
          expect(bloc.state.settingSaveFailure, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a change from another device that arrives while a save is in '
        'flight shows with the in-flight choice on top, and the save\'s own '
        'echo then wins: the newest write, in the order the server took them',
        build: () {
          harness.signIn(harness.userWith({}));
          harness.announce(harness.userWith({}));
          saveGate = Completer<void>();
          harness.authRepository.updateUserProfileGate = saveGate;
          return bloc;
        },
        act: (bloc) async {
          final rowWritten = harness.authRepository.profileUpdates.first;
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          harness.announce(
            harness.userWith({
              'calculator': {'pounds_per_ton': 2240},
            }),
          );
          await bloc.stream.firstWhere(
            (s) => s.tape.preferences.tonDefinition == TonDefinition.longTon,
          );
          saveGate.complete();
          await rowWritten;
          await bloc.stream.firstWhere(
            (s) => s.tape.preferences.tonDefinition == TonDefinition.shortTon,
          );
          await bloc.close();
        },
        expect: () => [
          metric,
          const CalculatorState(
            tape: Tape(
              preferences: CalculatorPreferences(
                system: MeasurementSystem.metric,
                tonDefinition: TonDefinition.longTon,
              ),
            ),
          ),
          metric,
        ],
        verify: (bloc) async {
          expect(written(CalculatorPreferencesDto.systemKey), 'metric');
          expect(written(CalculatorPreferencesDto.poundsPerTonKey), 2000);
          expect(
            bloc.state.tape.preferences,
            await harness.repository.watchPreferences().firstWhere(
              (preferences) => preferences.system == MeasurementSystem.metric,
            ),
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'once the echo of the newest save has come, a change from another '
        'device is shown as it is: no older save is applied on top of it',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          final rowsWritten = harness.authRepository.profileUpdates
              .take(2)
              .toList();
          final echoes = harness.repository
              .watchPreferences()
              .skip(1)
              .take(2)
              .toList();
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.imperial,
          );
          await rowsWritten;
          await echoes;
          harness.announce(
            harness.userWith({
              'calculator': {'pounds_per_ton': 2240},
            }),
          );
          await bloc.stream.firstWhere(
            (s) => s.tape.preferences.tonDefinition == TonDefinition.longTon,
          );
          await bloc.close();
        },
        expect: () => [
          metric,
          const CalculatorState(),
          const CalculatorState(tape: Tape(preferences: longTon)),
        ],
      );

      test('a profile change after the bloc is closed reaches nothing: '
          'close() ends the subscription', () async {
        harness.signIn(harness.userWith({}));
        await bloc.close();
        harness.announce(
          harness.userWith({
            'calculator': {'pounds_per_ton': 2240},
          }),
        );
        await harness.repository.watchPreferences().firstWhere(
          (preferences) => preferences.tonDefinition == TonDefinition.longTon,
        );
        expect(bloc.isClosed, isTrue);
      });

      test('the System of units pill shows only while the tape is empty', () {
        expect(CalculatorState.initial().showsUnitsPill, isTrue);
        expect(tapeState(pressed('5')).showsUnitsPill, isFalse);
        expect(tapeState(pressed('(')).showsUnitsPill, isFalse);
        expect(tapeState(pressed('[Width]')).showsUnitsPill, isFalse);
      });
    });
  });
}
