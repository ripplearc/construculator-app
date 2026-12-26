import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/calculator_bloc_test_setup.dart';

void main() {
  setUpCalculatorBloc();

  group('CalculatorBloc', () {
    group('T1a (CA-1092): ✕ closes the calculator in every state', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'on an empty tape ✕ closes the calculator and the tape stays empty',
        build: () => bloc,
        act: (bloc) => bloc.add(const CalculatorCloseRequested()),
        expect: () => [const CalculatorState(closesCalculator: true)],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'with a value being typed ✕ closes the calculator and the value '
        'stays, as ✕ never clears it: 2 2 ft + 1 8 ✕',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorCloseRequested()),
        skip: 6,
        expect: () => [
          tapeState(pressed('2 2 ft + 1 8')).copyWith(closesCalculator: true),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'after an answer ✕ closes the calculator and the answer stays',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorOperatorPressed(Operator.multiply))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorEqualsPressed())
          ..add(const CalculatorCloseRequested()),
        skip: 4,
        expect: () => [
          tapeState(pressed('2 × 3 =')).copyWith(closesCalculator: true),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'inside an open bracket ✕ closes the calculator too, and the bracket '
        'stays open: 2 + ( 3 + ✕',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorCloseRequested()),
        skip: 5,
        expect: () => [
          tapeState(pressed('2 + ( 3 +')).copyWith(closesCalculator: true),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'after ÷ 0 = the divisor is reopened with nothing typed in it, and ✕ '
        'closes the calculator, as the prototype\'s does after its error',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorOperatorPressed(Operator.divide))
          ..add(const CalculatorDigitPressed('0'))
          ..add(const CalculatorEqualsPressed())
          ..add(const CalculatorCloseRequested()),
        skip: 4,
        expect: () => [
          tapeState(pressed('5 ÷ 0 =')).copyWith(closesCalculator: true),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the fraction key with nothing typed is refused with nothing being '
        'typed and closes nothing',
        build: () => bloc,
        act: (bloc) => bloc.add(const CalculatorFractionPressed()),
        expect: () => [
          const CalculatorState(
            refusal: TapeRefused(TapeRefusal.nothingBeingTyped),
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a waiting chip "…" does not hold ✕ back: ✕ closes the calculator '
        'and the chip stays under its key (Section 1.1)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorKeySelected('Length'))
          ..add(const CalculatorCloseRequested()),
        skip: 5,
        expect: () => [
          tapeState(
            pressed('2 2 ft + [Length]'),
          ).copyWith(closesCalculator: true),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the next key taken or refused clears the close, as it clears a '
        'notice or a refusal',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorCloseRequested())
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorCloseRequested())
          ..add(const CalculatorEqualsPressed()),
        expect: () => [
          const CalculatorState(closesCalculator: true),
          tapeState(pressed('5')),
          tapeState(pressed('5 +')),
          tapeState(pressed('5 +')).copyWith(closesCalculator: true),
          tapeState(pressed('5 +')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.operatorNeedsANumber),
            toastsRaised: 1,
          ),
        ],
      );
    });

    group('the keyboard around the tape', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'selecting a group changes only the group',
        build: () => bloc,
        act: (bloc) => bloc.add(const CalculatorGroupSelected(2)),
        expect: () => [const CalculatorState(currentGroupIndex: 2)],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the System of units toggle sets the tape\'s own preferences, so a '
        'mixed sum follows it',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) => bloc
          ..add(const CalculatorUnitSystemChanged(UnitSystem.metric))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorUnitSelected(Unit.metre))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorEqualsPressed()),
        skip: 6,
        expect: () => [
          tapeState(
            pressed(
              '1 m + 1 ft =',
              tape: const Tape(
                preferences: CalculatorPreferences(
                  system: MeasurementSystem.metric,
                ),
              ),
            ),
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.currentUnitSystem, UnitSystem.metric);
          expect(bloc.state.valueText, '1.3m');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'R3 (review of 18 Nov): the toggle is refused once a result is on '
        'the tape, so 12ft + 1m = keeps reading 15ft 3-3/8in under Imperial '
        'and never claims Metric (Section 1.1: the toggle shows only while '
        'the tape is empty)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorUnitSelected(Unit.metre))
          ..add(const CalculatorEqualsPressed())
          ..add(const CalculatorUnitSystemChanged(UnitSystem.metric)),
        skip: 6,
        expect: () => [tapeState(pressed('1 2 ft + 1 m ='))],
        verify: (bloc) {
          expect(bloc.state.currentUnitSystem, UnitSystem.imperial);
          expect(bloc.state.valueText, '15ft 3-3/8in');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'R3: the toggle is refused while a value is being typed, and the '
        'value stays typed',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorUnitSystemChanged(UnitSystem.metric)),
        expect: () => [tapeState(pressed('5'))],
        verify: (bloc) =>
            expect(bloc.state.currentUnitSystem, UnitSystem.imperial),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'R3: after C the tape is empty again, so the toggle works',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('4'))
          ..add(const CalculatorControlActioned(ControlAction.clearAll))
          ..add(const CalculatorUnitSystemChanged(UnitSystem.metric)),
        skip: 2,
        expect: () => [
          const CalculatorState(
            tape: Tape(
              preferences: CalculatorPreferences(
                system: MeasurementSystem.metric,
              ),
            ),
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'C and a reset keep the System of units and the group',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) => bloc
          ..add(const CalculatorUnitSystemChanged(UnitSystem.metric))
          ..add(const CalculatorGroupSelected(3))
          ..add(const CalculatorDigitPressed('4'))
          ..add(const CalculatorControlActioned(ControlAction.clearAll))
          ..add(const CalculatorDigitPressed('4'))
          ..add(const CalculatorResetRequested()),
        skip: 3,
        expect: () => [
          const CalculatorState(
            tape: Tape(
              preferences: CalculatorPreferences(
                system: MeasurementSystem.metric,
              ),
            ),
            currentGroupIndex: 3,
          ),
          tapeState(
            pressed(
              '4',
              tape: const Tape(
                preferences: CalculatorPreferences(
                  system: MeasurementSystem.metric,
                ),
              ),
            ),
          ).copyWith(currentGroupIndex: 3),
          const CalculatorState(
            tape: Tape(
              preferences: CalculatorPreferences(
                system: MeasurementSystem.metric,
              ),
            ),
            currentGroupIndex: 3,
          ),
        ],
      );
    });

    group('T1b: the order of the function-key groups (Section 1.5)', () {
      const reorderedUnitFirst = [
        CalculatorGroupId.unit,
        CalculatorGroupId.basicGeometry,
        CalculatorGroupId.shapes,
        CalculatorGroupId.materials,
        CalculatorGroupId.trigonometry,
      ];

      final trigonometryFirst = [
        CalculatorGroupId.trigonometry,
        CalculatorGroupId.unit,
        CalculatorGroupId.basicGeometry,
        CalculatorGroupId.shapes,
        CalculatorGroupId.materials,
      ];
      const trigonometryBeforeDefault = [
        CalculatorGroupId.trigonometry,
        CalculatorGroupId.basicGeometry,
        CalculatorGroupId.shapes,
        CalculatorGroupId.materials,
        CalculatorGroupId.unit,
      ];
      const unitThenTrigonometry = [
        CalculatorGroupId.unit,
        CalculatorGroupId.trigonometry,
        CalculatorGroupId.basicGeometry,
        CalculatorGroupId.shapes,
        CalculatorGroupId.materials,
      ];
      const unitSecond = [
        CalculatorGroupId.basicGeometry,
        CalculatorGroupId.unit,
        CalculatorGroupId.shapes,
        CalculatorGroupId.materials,
        CalculatorGroupId.trigonometry,
      ];

      Matcher showing(List<String> order, int index) => isA<CalculatorState>()
          .having((state) => state.groupOrder, 'groupOrder', order)
          .having(
            (state) => state.currentGroupIndex,
            'currentGroupIndex',
            index,
          );

      Future<List<String>> storedOrder() => groupOrder.watchGroupOrder().first;

      Iterable<String> orderWrites() => groupOrderDatabase.executed.where(
        (sql) => sql.contains(DatabaseConstants.calculatorGroupOrderTable),
      );

      Future<void> writesLanded() =>
          groupOrderDatabase.writeTransaction((_) async {});

      Future<void> showsOrder(CalculatorBloc bloc, List<String> order) async {
        if (listEquals(bloc.state.groupOrder, order)) return;
        await bloc.stream.firstWhere(
          (state) => listEquals(state.groupOrder, order),
        );
      }

      Future<void> clearForUserChange() => groupOrderDatabase.execute(
        'DELETE FROM ${DatabaseConstants.calculatorGroupOrderTable}',
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a drag in View all is written to the phone, and a drag that changes '
        'nothing writes nothing (L3, CA-1307)',
        build: () => bloc,
        act: (bloc) async {
          bloc
            ..add(const CalculatorGroupsReordered(oldIndex: 3, newIndex: 0))
            ..add(const CalculatorGroupsReordered(oldIndex: 2, newIndex: 2))
            ..add(const CalculatorGroupsReordered(oldIndex: 9, newIndex: 0));
          await bloc.stream.first;
          await writesLanded();
        },
        verify: (bloc) async {
          expect(await storedOrder(), reorderedUnitFirst);
          expect(orderWrites(), hasLength(1));
          expect(bloc.state.groupOrder, reorderedUnitFirst);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'after a restart the keyboard shows the order the phone keeps and '
        'opens on its first group (L3, CA-1307)',
        setUp: () => groupOrder.saveGroupOrder(reorderedUnitFirst),
        build: () => Modular.get<CalculatorBloc>(),
        act: (bloc) => showsOrder(bloc, reorderedUnitFirst),
        skip: 1,
        expect: () => [showing(reorderedUnitFirst, 0)],
        verify: (bloc) => expect(
          bloc.state.groupOrder[bloc.state.currentGroupIndex],
          CalculatorGroupId.unit,
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the first order the phone keeps arriving after a group was picked '
        'keeps that group on the keyboard at its place in it (L3, CA-1307)',
        setUp: () => groupOrder.saveGroupOrder(reorderedUnitFirst),
        build: () => Modular.get<CalculatorBloc>(),
        act: (bloc) async {
          bloc.add(const CalculatorGroupSelected(2));
          await showsOrder(bloc, reorderedUnitFirst);
        },
        expect: () => [
          showing(CalculatorGroupId.defaultOrder, 2),
          showing(reorderedUnitFirst, 3),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an order the store sends after its first one keeps the group on the '
        'keyboard, the first group too (L3, CA-1307)',
        build: () => bloc,
        act: (bloc) async {
          await groupOrder.saveGroupOrder(reorderedUnitFirst);
          await showsOrder(bloc, reorderedUnitFirst);
        },
        expect: () => [showing(reorderedUnitFirst, 1)],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an order arriving from the store while a group is on the keyboard '
        'keeps that group on the keyboard at its new place, and the same '
        'order arriving again changes nothing (L3, CA-1307)',
        build: () => bloc,
        act: (bloc) async {
          bloc.add(const CalculatorGroupSelected(2));
          final arrived = bloc.stream.firstWhere(
            (s) => listEquals(s.groupOrder, reorderedUnitFirst),
          );
          await groupOrder.saveGroupOrder(reorderedUnitFirst);
          await arrived;
          bloc.add(const CalculatorGroupOrderArrived(reorderedUnitFirst));
        },
        expect: () => [
          const CalculatorState(currentGroupIndex: 2),
          const CalculatorState(
            currentGroupIndex: 3,
            groupOrder: reorderedUnitFirst,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an order arriving without the group on the keyboard puts the first '
        'group of the new order on the keyboard (L3, CA-1307)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorGroupSelected(2))
          ..add(
            const CalculatorGroupOrderArrived([
              CalculatorGroupId.unit,
              CalculatorGroupId.basicGeometry,
              CalculatorGroupId.shapes,
              CalculatorGroupId.trigonometry,
              'More',
            ]),
          ),
        expect: () => [
          const CalculatorState(currentGroupIndex: 2),
          const CalculatorState(
            currentGroupIndex: 0,
            groupOrder: [
              CalculatorGroupId.unit,
              CalculatorGroupId.basicGeometry,
              CalculatorGroupId.shapes,
              CalculatorGroupId.trigonometry,
              'More',
            ],
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a save the phone refuses keeps the dragged order on the keyboard '
        'and raises no error (L3, CA-1307)',
        build: () {
          groupOrderDatabase.writeError = StateError('disk full');
          return bloc;
        },
        act: (bloc) async {
          bloc.add(const CalculatorGroupsReordered(oldIndex: 3, newIndex: 0));
          await bloc.stream.first;
          await writesLanded();
        },
        expect: () => [showing(reorderedUnitFirst, 1)],
        errors: () => const <Object>[],
        verify: (bloc) async {
          expect(orderWrites(), hasLength(1));
          expect(await storedOrder(), CalculatorGroupId.defaultOrder);
          expect(bloc.state.groupOrder, reorderedUnitFirst);
          expect(bloc.state.toast, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a watch the store cannot read is no bloc error: the keyboard keeps '
        'the order it shows, and the next order stored still arrives',
        setUp: () => groupOrderDatabase.readError = StateError('disk I/O'),
        build: () => Modular.get<CalculatorBloc>(),
        act: (bloc) async {
          groupOrderDatabase.readError = null;
          await groupOrder.saveGroupOrder(reorderedUnitFirst);
          await showsOrder(bloc, reorderedUnitFirst);
        },
        skip: 1,
        expect: () => [showing(reorderedUnitFirst, 0)],
        errors: () => isEmpty,
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'two drags in a row show the first order, then the second, and '
        'never the first again: the store\'s echo of the first save, '
        'arriving after the second drag, is passed over',
        build: () => bloc,
        act: (bloc) async {
          final echoed = groupOrder.watchGroupOrder().firstWhere(
            (order) => listEquals(order, trigonometryFirst),
          );
          bloc
            ..add(const CalculatorGroupsReordered(oldIndex: 3, newIndex: 0))
            ..add(const CalculatorGroupsReordered(oldIndex: 4, newIndex: 0));
          await echoed;
        },
        expect: () => [
          showing(reorderedUnitFirst, 1),
          showing(trigonometryFirst, 2),
        ],
        verify: (_) async => expect(await storedOrder(), trigonometryFirst),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a drag made before the order the phone keeps arrives is the order '
        'shown: that order, arriving late, is passed over (L3, CA-1307)',
        setUp: () => groupOrder.saveGroupOrder(reorderedUnitFirst),
        build: () => Modular.get<CalculatorBloc>(),
        act: (bloc) async {
          bloc.add(const CalculatorGroupsReordered(oldIndex: 4, newIndex: 0));
          await bloc.stream.first;
          await writesLanded();
          await groupOrder.watchGroupOrder().firstWhere(
            (order) => listEquals(order, trigonometryBeforeDefault),
          );
        },
        expect: () => [showing(trigonometryBeforeDefault, 1)],
        verify: (bloc) =>
            expect(bloc.state.groupOrder, trigonometryBeforeDefault),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a drag the phone refuses before its first order arrives stops the '
        'wait: that order, arriving next, is shown (L3, CA-1307)',
        setUp: () => groupOrderDatabase.readError = StateError('disk I/O'),
        build: () => Modular.get<CalculatorBloc>(),
        act: (bloc) async {
          bloc.add(const CalculatorGroupsReordered(oldIndex: 4, newIndex: 0));
          await bloc.stream.first;
          await writesLanded();
          groupOrderDatabase.readError = null;
          await groupOrder.saveGroupOrder(reorderedUnitFirst);
          await showsOrder(bloc, reorderedUnitFirst);
        },
        expect: () => [
          showing(trigonometryBeforeDefault, 1),
          showing(reorderedUnitFirst, 1),
        ],
        verify: (_) async => expect(orderWrites(), hasLength(1)),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an order the store sends from outside the drags is shown even while '
        'a drag is being saved, once the echoes of earlier drags have '
        'arrived (L3, CA-1307)',
        build: () => bloc,
        act: (bloc) async {
          bloc
            ..add(const CalculatorGroupsReordered(oldIndex: 3, newIndex: 0))
            ..add(const CalculatorGroupsReordered(oldIndex: 4, newIndex: 0));
          await writesLanded();
          await groupOrder.watchGroupOrder().firstWhere(
            (order) => listEquals(order, trigonometryFirst),
          );
          unawaited(groupOrder.saveGroupOrder(reorderedUnitFirst));
          final next = bloc.stream.take(3).toList();
          bloc.add(const CalculatorGroupsReordered(oldIndex: 1, newIndex: 0));
          await next;
        },
        expect: () => [
          showing(reorderedUnitFirst, 1),
          showing(trigonometryFirst, 2),
          showing(unitThenTrigonometry, 2),
          showing(reorderedUnitFirst, 1),
          showing(unitThenTrigonometry, 2),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a drag the store refuses to save keeps its order on the keyboard, '
        'and the next order stored still arrives',
        build: () => bloc,
        act: (bloc) async {
          groupOrderDatabase.writeError = StateError('disk full');
          bloc.add(const CalculatorGroupsReordered(oldIndex: 3, newIndex: 0));
          await bloc.stream.first;
          // Writes take turns: this one runs once the drag's save has
          // been refused, and lets the next save through.
          unawaited(
            groupOrderDatabase.writeTransaction(
              (_) async => groupOrderDatabase.writeError = null,
            ),
          );
          await groupOrder.saveGroupOrder(trigonometryFirst);
          await showsOrder(bloc, trigonometryFirst);
        },
        expect: () => [
          showing(reorderedUnitFirst, 1),
          showing(trigonometryFirst, 2),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a different user signing in clears the order the phone keeps, and '
        'the open keyboard shows the default order again with its group '
        'kept (L3, CA-1307)',
        setUp: () => groupOrder.saveGroupOrder(reorderedUnitFirst),
        build: () => Modular.get<CalculatorBloc>(),
        act: (bloc) async {
          await showsOrder(bloc, reorderedUnitFirst);
          await clearForUserChange();
          await showsOrder(bloc, CalculatorGroupId.defaultOrder);
        },
        skip: 1,
        expect: () => [
          showing(reorderedUnitFirst, 0),
          showing(CalculatorGroupId.defaultOrder, 3),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a drag the phone refuses, then a drag back to the order it keeps, '
        'leaves the keyboard following the store: the order cleared for a '
        'different user brings the default back (L3, CA-1307)',
        setUp: () => groupOrder.saveGroupOrder(reorderedUnitFirst),
        build: () => Modular.get<CalculatorBloc>(),
        act: (bloc) async {
          await showsOrder(bloc, reorderedUnitFirst);
          groupOrderDatabase.writeError = StateError('disk full');
          bloc.add(const CalculatorGroupsReordered(oldIndex: 0, newIndex: 1));
          await showsOrder(bloc, unitSecond);
          unawaited(
            groupOrderDatabase.writeTransaction(
              (_) async => groupOrderDatabase.writeError = null,
            ),
          );
          bloc.add(const CalculatorGroupsReordered(oldIndex: 1, newIndex: 0));
          await showsOrder(bloc, reorderedUnitFirst);
          await writesLanded();
          await clearForUserChange();
          await showsOrder(bloc, CalculatorGroupId.defaultOrder);
        },
        skip: 1,
        expect: () => [
          showing(reorderedUnitFirst, 0),
          showing(unitSecond, 1),
          showing(reorderedUnitFirst, 0),
          showing(CalculatorGroupId.defaultOrder, 3),
        ],
      );

      test('an order arriving from the phone after the bloc is closed does '
          'not throw and changes nothing (L3, CA-1307)', () async {
        await bloc.close();
        await expectLater(
          groupOrder.saveGroupOrder(reorderedUnitFirst),
          completes,
        );
        expect(bloc.isClosed, isTrue);
        expect(bloc.state.groupOrder, CalculatorGroupId.defaultOrder);
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'a group dragged to the front in View all leads the order, and the '
        'group on the keyboard follows to its new index',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorGroupSelected(3))
          ..add(const CalculatorGroupsReordered(oldIndex: 3, newIndex: 0)),
        skip: 1,
        expect: () => [
          const CalculatorState(
            currentGroupIndex: 0,
            groupOrder: reorderedUnitFirst,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a group dragged in front of the one on the keyboard moves that one '
        'back by a place',
        build: () => bloc,
        act: (bloc) =>
            bloc.add(const CalculatorGroupsReordered(oldIndex: 4, newIndex: 0)),
        expect: () => [
          const CalculatorState(
            currentGroupIndex: 1,
            groupOrder: [
              CalculatorGroupId.trigonometry,
              CalculatorGroupId.basicGeometry,
              CalculatorGroupId.shapes,
              CalculatorGroupId.materials,
              CalculatorGroupId.unit,
            ],
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a drag that leaves the shown group where it is still changes the '
        'order',
        build: () => bloc,
        act: (bloc) =>
            bloc.add(const CalculatorGroupsReordered(oldIndex: 3, newIndex: 4)),
        expect: () => [
          const CalculatorState(
            groupOrder: [
              CalculatorGroupId.basicGeometry,
              CalculatorGroupId.shapes,
              CalculatorGroupId.materials,
              CalculatorGroupId.trigonometry,
              CalculatorGroupId.unit,
            ],
          ),
        ],
      );

      test('two states that differ only in the order of the groups are not '
          'equal, so the keyboard redraws after a drag', () {
        expect(
          const CalculatorState(groupOrder: reorderedUnitFirst),
          isNot(equals(const CalculatorState())),
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'a drag that ends where it started changes nothing',
        build: () => bloc,
        act: (bloc) =>
            bloc.add(const CalculatorGroupsReordered(oldIndex: 2, newIndex: 2)),
        expect: () => const <CalculatorState>[],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a drag from or to a place outside the five groups changes nothing',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorGroupsReordered(oldIndex: 0, newIndex: 5))
          ..add(const CalculatorGroupsReordered(oldIndex: 5, newIndex: 0))
          ..add(const CalculatorGroupsReordered(oldIndex: -1, newIndex: 0))
          ..add(const CalculatorGroupsReordered(oldIndex: 0, newIndex: -1)),
        expect: () => const <CalculatorState>[],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'C and a reset keep the order of the groups',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorGroupsReordered(oldIndex: 3, newIndex: 0))
          ..add(const CalculatorDigitPressed('4'))
          ..add(const CalculatorControlActioned(ControlAction.clearAll))
          ..add(const CalculatorDigitPressed('4'))
          ..add(const CalculatorResetRequested()),
        skip: 2,
        expect: () => [
          const CalculatorState(
            currentGroupIndex: 1,
            groupOrder: reorderedUnitFirst,
          ),
          tapeState(
            pressed('4'),
          ).copyWith(currentGroupIndex: 1, groupOrder: reorderedUnitFirst),
          const CalculatorState(
            currentGroupIndex: 1,
            groupOrder: reorderedUnitFirst,
          ),
        ],
      );
    });
  });
}
