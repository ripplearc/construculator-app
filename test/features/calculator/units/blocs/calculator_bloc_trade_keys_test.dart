import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/calculator_bloc_test_setup.dart';

void main() {
  setUpCalculatorBloc();

  group('CalculatorBloc', () {
    group('S2a 1/2 (CA-1090): the sheet counts on the strip (rule 4.4; '
        'Section 9), with the store\'s answer in the state', () {
      group('CA-1478: the Drywal key says why it cannot count (Section '
          '21.3, "Keys that must also answer"; Section 1.4, "A store may be '
          'empty")', () {
        const wallThenEquals = [
          CalculatorKeySelected('Length'),
          CalculatorDigitPressed('2'),
          CalculatorDigitPressed('0'),
          CalculatorUnitSelected(Unit.foot),
          CalculatorKeySelected('Height'),
          CalculatorDigitPressed('9'),
          CalculatorUnitSelected(Unit.foot),
          CalculatorEqualsPressed(),
        ];

        Future<void> deleteEverySheetSize() async {
          final sheets = await stores
              .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
              .first;
          for (final sheet in sheets) {
            await stores.deleteSize(sheet);
          }
        }

        void press(CalculatorBloc bloc, String keys) {
          for (final key in keys.split(' ')) {
            bloc.add(switch (key) {
              'ft' => const CalculatorUnitSelected(Unit.foot),
              'm' => const CalculatorUnitSelected(Unit.metre),
              '×' => const CalculatorOperatorPressed(Operator.multiply),
              '+' => const CalculatorOperatorPressed(Operator.add),
              '=' => const CalculatorEqualsPressed(),
              'C' => const CalculatorControlActioned(ControlAction.clearAll),
              _ when key.startsWith('[') => CalculatorKeySelected(
                key.substring(1, key.length - 1),
              ),
              _ => CalculatorDigitPressed(key),
            });
          }
        }

        bool namedOrTold(CalculatorState state) =>
            state.labelKeyId == Trade.drywall.coveredAreaKey ||
            state.toast != null;

        bool storesAnswered(CalculatorState state) =>
            state.stores.masonrySizes.isNotEmpty;

        blocTest<CalculatorBloc, CalculatorState>(
          'Length 20 Feet, Height 9 Feet, =, then Drywal with no sheet size '
          'saved shows "No sheet sizes", and the Area keeps its name '
          '(acceptance criterion 2; row 411)',
          build: () => bloc,
          act: (bloc) async {
            await deleteEverySheetSize();
            wallThenEquals.forEach(bloc.add);
            await bloc.stream.firstWhere(
              (state) => state.stores.masonrySizes.isNotEmpty,
            );
            final told = bloc.stream.firstWhere((state) => state.toast != null);
            bloc.add(const CalculatorKeySelected('Drywal'));
            await told;
          },
          verify: (bloc) {
            expect(
              bloc.state.toast,
              const CalculatorNoSizesToast(Trade.drywall),
            );
            expect(bloc.state.toastsRaised, 1);
            expect(
              [
                for (final chip in bloc.state.chipsList)
                  '${chip.label}${chip.value}',
              ],
              ['Length20ft', 'Height9ft', 'Area180ft²'],
              reason: 'the tape is as = left it',
            );
            expect(bloc.state.labelKeyId, DeterministicRules.areaKey);
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a store that holds sizes raises no Alert: Drywal on a typed area '
          'names it, pressed straight after the area too',
          build: () => bloc,
          act: (bloc) async {
            final named = bloc.stream.firstWhere(
              (state) => state.labelKeyId == Trade.drywall.coveredAreaKey,
            );
            bloc
              ..add(const CalculatorDigitPressed('1'))
              ..add(const CalculatorDigitPressed('0'))
              ..add(const CalculatorDigitPressed('0'))
              ..add(const CalculatorUnitSelected(Unit.foot))
              ..add(const CalculatorUnitSelected(Unit.foot))
              ..add(const CalculatorKeySelected('Drywal'));
            await named;
          },
          verify: (bloc) {
            expect(bloc.state.toast, isNull);
            expect(bloc.state.tape, pressed('1 0 0 ft ft [Drywal]'));
          },
        );

        for (final (how, keys) in const [
          ('two sides', '[Length] 2 0 ft [Height] 9 ft'),
          ('a Calc that is an area', '1 2 ft × 1 5 ft ='),
          ('a typed area, pressed straight after it', '1 0 0 ft ft'),
        ]) {
          blocTest<CalculatorBloc, CalculatorState>(
            'with every sheet size deleted, Drywal on $how is refused with '
            '"No sheet sizes", watch or no watch: the store has answered '
            'empty, and the tape does not change',
            build: () => bloc,
            act: (bloc) async {
              await deleteEverySheetSize();
              final told = bloc.stream.firstWhere(
                (state) => state.toast != null,
              );
              press(bloc, '$keys [Drywal]');
              await told;
            },
            verify: (bloc) {
              expect(
                bloc.state.toast,
                const CalculatorNoSizesToast(Trade.drywall),
              );
              expect(bloc.state.tape, pressed(keys));
            },
          );
        }

        blocTest<CalculatorBloc, CalculatorState>(
          '1 0 0 Feet Feet, Drywal, then + 5 at once: Drywal names the area '
          'before + and 5 reach the tape, as when the keys are pressed one '
          'by one; + carries the covered area forward (rule 4.9)',
          build: () => bloc,
          act: (bloc) async {
            final typed = bloc.stream.firstWhere(
              (state) => state.valueText == '5',
            );
            press(bloc, '1 0 0 ft ft [Drywal] + 5');
            await typed;
          },
          verify: (bloc) {
            expect(history.tapes['session-1'], pressed('1 0 0 ft ft [Drywal]'));
            expect(
              bloc.state.tape,
              carriedForward('1 0 0 ft ft [Drywal]', '+ 5'),
            );
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'with every sheet size deleted, Drywal pressed before the store '
          'has answered is not refused: a store that has not answered is '
          'not called empty, and the area is named',
          setUp: () async {
            await deleteEverySheetSize();
            stores.gate = Completer();
          },
          build: () => Modular.get<CalculatorBloc>(),
          act: (bloc) async {
            final done = bloc.stream.firstWhere(namedOrTold);
            press(bloc, '1 0 0 ft ft [Drywal]');
            await done;
          },
          verify: (bloc) {
            expect(bloc.state.toast, isNull);
            expect(bloc.state.tape, pressed('1 0 0 ft ft [Drywal]'));
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'with every sheet size deleted, once the store has answered '
          'empty Drywal is refused with "No sheet sizes"',
          setUp: () async {
            await deleteEverySheetSize();
            stores.gate = Completer();
          },
          build: () => Modular.get<CalculatorBloc>(),
          act: (bloc) async {
            final answered = bloc.stream.firstWhere(storesAnswered);
            press(bloc, '1 0 0 ft ft');
            final gate = stores.gate;
            expect(gate, isNotNull);
            gate!.complete();
            await answered;
            final done = bloc.stream.firstWhere(namedOrTold);
            press(bloc, '[Drywal]');
            await done;
          },
          verify: (bloc) {
            expect(
              bloc.state.toast,
              const CalculatorNoSizesToast(Trade.drywall),
            );
            expect(bloc.state.tape, pressed('1 0 0 ft ft'));
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'with every Imperial sheet size deleted, the store is watched '
          'again under Metric: Drywal on a metric area is not refused, '
          'since the Metric store holds its sizes',
          build: () => bloc,
          act: (bloc) async {
            await deleteEverySheetSize();
            final answered = bloc.stream.firstWhere(storesAnswered);
            bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
            press(bloc, '1 0 m m');
            await answered;
            final done = bloc.stream.firstWhere(namedOrTold);
            press(bloc, '[Drywal]');
            await done;
          },
          verify: (bloc) {
            expect(bloc.state.toast, isNull);
            expect(bloc.state.labelKeyId, Trade.drywall.coveredAreaKey);
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'with every Imperial sheet size deleted, Drywal pressed under '
          'Metric before the Metric store has answered is not refused: the '
          'Imperial answer does not stand for the Metric store',
          build: () => bloc,
          act: (bloc) async {
            await deleteEverySheetSize();
            final answered = bloc.stream.firstWhere(storesAnswered);
            press(bloc, '1 0 ft ft');
            await answered;
            final cleared = bloc.stream.firstWhere(
              (state) => state.tape.isEmpty,
            );
            press(bloc, 'C');
            await cleared;
            stores.gate = Completer();
            final done = bloc.stream.firstWhere(namedOrTold);
            bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
            press(bloc, '1 0 m m [Drywal]');
            await done;
          },
          verify: (bloc) {
            expect(bloc.state.toast, isNull);
            expect(bloc.state.labelKeyId, Trade.drywall.coveredAreaKey);
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'with every sheet size deleted, a store that then cannot be read '
          'keeps its last answer: Drywal is still refused with "No sheet '
          'sizes", and the error is not thrown',
          build: () => bloc,
          act: (bloc) async {
            await deleteEverySheetSize();
            final answered = bloc.stream.firstWhere(storesAnswered);
            press(bloc, '1 0 0 ft ft');
            await answered;
            stores.failWatches(StateError('the store could not be read'));
            final done = bloc.stream.firstWhere(namedOrTold);
            press(bloc, '[Drywal]');
            await done;
          },
          errors: () => isEmpty,
          verify: (bloc) => expect(
            bloc.state.toast,
            const CalculatorNoSizesToast(Trade.drywall),
          ),
        );

        blocTest<CalculatorBloc, CalculatorState>(
          '( 0 Feet − 12 Feet ) × 10 Feet = then Drywal is refused with '
          '"Area must be more than zero": the display keeps the area and '
          'the chip stays Calc (row 457)',
          build: () => bloc,
          act: (bloc) async {
            final told = bloc.stream.firstWhere((state) => state.toast != null);
            bloc
              ..add(const CalculatorControlActioned(ControlAction.paren))
              ..add(const CalculatorDigitPressed('0'))
              ..add(const CalculatorUnitSelected(Unit.foot))
              ..add(const CalculatorOperatorPressed(Operator.subtract))
              ..add(const CalculatorDigitPressed('1'))
              ..add(const CalculatorDigitPressed('2'))
              ..add(const CalculatorUnitSelected(Unit.foot))
              ..add(const CalculatorControlActioned(ControlAction.paren))
              ..add(const CalculatorOperatorPressed(Operator.multiply))
              ..add(const CalculatorDigitPressed('1'))
              ..add(const CalculatorDigitPressed('0'))
              ..add(const CalculatorUnitSelected(Unit.foot))
              ..add(const CalculatorEqualsPressed())
              ..add(const CalculatorKeySelected('Drywal'));
            await told;
          },
          verify: (bloc) {
            expect(bloc.state.toast, const CalculatorAreaMoreThanZeroToast());
            expect(bloc.state.labelKeyId, Tape.calcKey);
            expect(bloc.state.tape, pressed('( 0 ft − 1 2 ft ( × 1 0 ft ='));
          },
        );

        test('each refusal of a trade key has its own Alert, the empty '
            'store named for the trade', () {
          CalculatorToast? toastOf(TapeRefusal reason) =>
              const CalculatorState()
                  .copyWith(refusal: () => TapeRefused(reason))
                  .toast;

          expect(
            toastOf(TapeRefusal.areaMustBeMoreThanZero),
            const CalculatorAreaMoreThanZeroToast(),
          );
          expect(
            toastOf(TapeRefusal.noSheetSizes),
            const CalculatorNoSizesToast(Trade.drywall),
          );
          expect(
            toastOf(TapeRefusal.noPieceSizes),
            const CalculatorNoSizesToast(Trade.masonry),
          );
          expect(
            const CalculatorNoSizesToast(Trade.drywall),
            isNot(const CalculatorNoSizesToast(Trade.masonry)),
          );
        });
      });

      group('CA-1582: Footng, Fence, Qty@OC, Weight and Cost say why they '
          'cannot answer (Section 21.3, "Keys that must also answer")', () {
        void press(CalculatorBloc bloc, String keys) {
          for (final key in keys.split(' ')) {
            bloc.add(switch (key) {
              'ft' => const CalculatorUnitSelected(Unit.foot),
              'lbs' => const CalculatorKeySelected('lbs'),
              '×' => const CalculatorOperatorPressed(Operator.multiply),
              '+' => const CalculatorOperatorPressed(Operator.add),
              '−' => const CalculatorOperatorPressed(Operator.subtract),
              '=' => const CalculatorEqualsPressed(),
              '(' => const CalculatorControlActioned(ControlAction.paren),
              'C' => const CalculatorControlActioned(ControlAction.clearAll),
              _ when key.startsWith('[') => CalculatorKeySelected(
                key.substring(1, key.length - 1),
              ),
              _ => CalculatorDigitPressed(key),
            });
          }
        }

        for (final (how, keys) in const [
          ('a negative Calc, 5 Feet − 10 Feet =', '5 ft − 1 0 ft ='),
          ('a typed 0 Feet', '0 ft'),
          (
            'a closed bracket worth -5ft, ( 0 Feet − 5 Feet )',
            '( 0 ft − 5 ft (',
          ),
        ]) {
          for (final key in const ['Footng', 'Fence', 'Qty@OC']) {
            blocTest<CalculatorBloc, CalculatorState>(
              '$how then $key is refused with "Length must be more than '
              'zero", and the tape does not change (acceptance criterion 1; '
              'rows 407 and 466)',
              build: () => bloc,
              act: (bloc) async {
                final told = bloc.stream.firstWhere(
                  (state) => state.toast != null,
                );
                press(bloc, '$keys [$key]');
                await told;
              },
              verify: (bloc) {
                expect(
                  bloc.state.toast,
                  const CalculatorLengthMoreThanZeroToast(),
                );
                expect(bloc.state.toastsRaised, 1);
                expect(bloc.state.tape, pressed(keys));
              },
            );
          }
        }

        final labels = CalculatorLabelFormatter(AppLocalizationsEn());

        for (final (keys, title, body) in const [
          (
            '5 lbs [Fence]',
            'Fence needs a length',
            '5lbs is a weight. Type a Length first, such as Length 75ft.',
          ),
          (
            '5 lbs [Footng]',
            'Footing needs a length',
            '5lbs is a weight. Type a Length first, such as Length 75ft.',
          ),
          (
            '5 lbs [Qty@OC]',
            'Qty@OC needs a length',
            '5lbs is a weight. Type a Length first, such as Length 75ft.',
          ),
          (
            '5 ft [Msnry]',
            'Masonry needs an area',
            '5ft is a length. Work out an area first, such as 18ft × 4ft.',
          ),
          (
            '5 ft [Drywal]',
            'Drywall needs an area',
            '5ft is a length. Work out an area first, such as 18ft × 4ft.',
          ),
          (
            '2 . 5 0 lbs [Fence]',
            'Fence needs a length',
            '2.50lbs is a weight. Type a Length first, such as Length 75ft.',
          ),
          (
            '5 ft ft [Weight]',
            'Weight needs a volume',
            '5ft² is an area. Work out a volume first, such as 18ft × 4ft × '
                '2ft.',
          ),
          (
            '[Fence]',
            'Fence needs a length',
            'Type a Length first, such as Length 75ft. Then press Fence.',
          ),
          (
            '[Footng]',
            'Footing needs a length',
            'Type a Length first, such as Length 75ft. Then press Footing.',
          ),
          (
            '[Qty@OC]',
            'Qty@OC needs a length',
            'Type a Length first, such as Length 75ft. Then press Qty@OC.',
          ),
          (
            '[Msnry]',
            'Masonry needs an area',
            'Work out an area first, such as 18ft × 4ft. Then press Masonry.',
          ),
          (
            '[Drywal]',
            'Drywall needs an area',
            'Work out an area first, such as 18ft × 4ft. Then press Drywall.',
          ),
          (
            '[Weight]',
            'Weight needs a volume',
            'Work out a volume first, such as 18ft × 4ft × 2ft. Then press '
                'Weight.',
          ),
          (
            '5 lbs + 5 lbs = [Fence]',
            'Fence needs a length',
            '10lbs is a weight. Type a Length first, such as Length 75ft.',
          ),
          (
            '( 2 lbs + 3 lbs ( [Fence]',
            'Fence needs a length',
            '(2lbs+3lbs) is a weight. Type a Length first, such as Length '
                '75ft.',
          ),
          (
            '( 2 ft × 3 ft ( [Fence]',
            'Fence needs a length',
            '(2ft×3ft) is an area. Type a Length first, such as Length 75ft.',
          ),
        ]) {
          blocTest<CalculatorBloc, CalculatorState>(
            '$keys is refused with "$title" / "$body", and the tape does not '
            'change (K13; decision tree row 623)',
            build: () => bloc,
            act: (bloc) async {
              final told = bloc.stream.firstWhere(
                (state) => state.toast != null,
              );
              press(bloc, keys);
              await told;
            },
            verify: (bloc) {
              final toast = bloc.state.toast!;
              expect(toast, isA<CalculatorMaterialsKeyNeedsToast>());
              expect(labels.toastTitle(toast), title);
              expect(labels.toastBody(toast), body);
              expect(bloc.state.toastsRaised, 1);
              final typed = keys.substring(0, keys.lastIndexOf('[')).trim();
              expect(
                bloc.state.tape,
                typed.isEmpty ? const Tape() : pressed(typed),
              );
            },
          );
        }

        blocTest<CalculatorBloc, CalculatorState>(
          'Cost on a length or an empty screen is not refused for its kind: '
          'what Cost takes comes with the cost rule (K13 leaves Cost to E1, '
          'CA-1067)',
          build: () => bloc,
          act: (bloc) => press(bloc, '5 ft [Cost] C [Cost]'),
          verify: (bloc) => expect(
            bloc.state.toast,
            isNot(isA<CalculatorMaterialsKeyNeedsToast>()),
          ),
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'Length 20 Feet, Width 10 Feet, then Fence reads the Length and is '
          'not refused: the key does what it did before (row 485)',
          build: () => bloc,
          act: (bloc) async {
            final opened = bloc.stream.firstWhere(
              (state) => switch (state.tape.beingTyped) {
                ValueChip(key: final typed) => typed == 'Fence',
                _ => false,
              },
            );
            press(bloc, '[Length] 2 0 ft [Width] 1 0 ft [Fence]');
            await opened;
          },
          verify: (bloc) {
            expect(bloc.state.toast, isNull);
            expect(
              bloc.state.tape,
              pressed('[Length] 2 0 ft [Width] 1 0 ft [Fence]'),
            );
          },
        );

        for (final key in const ['Footng', 'Qty@OC']) {
          blocTest<CalculatorBloc, CalculatorState>(
            '$key on Length 20 Feet raises no Alert and does what it did '
            'before: what it lands on a length is not built here',
            build: () => bloc,
            act: (bloc) async {
              final opened = bloc.stream.firstWhere(
                (state) => switch (state.tape.beingTyped) {
                  ValueChip(key: final typed) => typed == key,
                  _ => false,
                },
              );
              press(bloc, '[Length] 2 0 ft [$key]');
              await opened;
            },
            verify: (bloc) {
              expect(bloc.state.toast, isNull);
              expect(bloc.state.tape, pressed('[Length] 2 0 ft [$key]'));
            },
          );
        }

        for (final key in const ['Weight', 'Cost']) {
          blocTest<CalculatorBloc, CalculatorState>(
            '0 Feet Feet Feet then $key is refused with "Volume must be '
            'more than zero", and the tape does not change (row 407)',
            build: () => bloc,
            act: (bloc) async {
              final told = bloc.stream.firstWhere(
                (state) => state.toast != null,
              );
              press(bloc, '0 ft ft ft [$key]');
              await told;
            },
            verify: (bloc) {
              expect(
                bloc.state.toast,
                const CalculatorVolumeMoreThanZeroToast(),
              );
              expect(bloc.state.toastsRaised, 1);
              expect(bloc.state.tape, pressed('0 ft ft ft'));
            },
          );
        }

        blocTest<CalculatorBloc, CalculatorState>(
          '0 Feet × 10 Feet = then Cost is refused with "Area must be more '
          'than zero", and no Cost chip lands (row 460)',
          build: () => bloc,
          act: (bloc) async {
            final told = bloc.stream.firstWhere((state) => state.toast != null);
            press(bloc, '0 ft × 1 0 ft = [Cost]');
            await told;
          },
          verify: (bloc) {
            expect(bloc.state.toast, const CalculatorAreaMoreThanZeroToast());
            expect(bloc.state.labelKeyId, Tape.calcKey);
            expect(bloc.state.tape, pressed('0 ft × 1 0 ft ='));
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'Length 0 Feet + 5 Lbs = then Footng is not refused by the Length '
          'behind the Dimension Error chip: no "Length must be more than '
          'zero", the Footng chip opens as before (Section 5.3)',
          build: () => bloc,
          act: (bloc) async {
            final answered = bloc.stream.firstWhere(
              (state) =>
                  state.toastsRaised == 2 ||
                  switch (state.tape.chips.lastOrNull) {
                    ValueChip(key: 'Footng') => true,
                    _ => false,
                  },
            );
            press(bloc, '[Length] 0 ft + 5 lbs = [Footng]');
            await answered;
          },
          verify: (bloc) {
            expect(bloc.state.toast, isNull);
            expect(bloc.state.toastsRaised, 1);
          },
        );

        for (final (keys, key, toast) in const [
          ('5 ft − 1 0 ft =', 'Fence', CalculatorLengthMoreThanZeroToast()),
          ('0 ft ft ft', 'Weight', CalculatorVolumeMoreThanZeroToast()),
        ]) {
          blocTest<CalculatorBloc, CalculatorState>(
            'with the store unreadable and the user signed out, $keys then '
            '$key is still refused with its Alert, and no error is thrown: '
            'the refusal reads the tape, not a store',
            build: () => bloc,
            act: (bloc) async {
              stores
                ..signedIn = false
                ..failWatches(StateError('the store could not be read'));
              final told = bloc.stream.firstWhere(
                (state) => state.toast != null,
              );
              press(bloc, '$keys [$key]');
              await told;
            },
            errors: () => isEmpty,
            verify: (bloc) {
              expect(bloc.state.toast, toast);
              expect(bloc.state.tape, pressed(keys));
            },
          );
        }

        blocTest<CalculatorBloc, CalculatorState>(
          'the same key twice on Calc -5ft raises the Alert twice, and the '
          'tape still does not change (rule 4.12)',
          build: () => bloc,
          act: (bloc) async {
            final twice = bloc.stream.firstWhere(
              (state) => state.toastsRaised == 2,
            );
            press(bloc, '5 ft − 1 0 ft = [Footng] [Footng]');
            await twice;
          },
          verify: (bloc) {
            expect(bloc.state.toast, const CalculatorLengthMoreThanZeroToast());
            expect(bloc.state.tape, pressed('5 ft − 1 0 ft ='));
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          '0 Feet reopened by a tap, then Qty@OC pressed inside the edit, '
          'raises no Alert: the key does in the edit what it did before',
          build: () => bloc,
          act: (bloc) async {
            final expected = pressed('0 ft tap:0 [Qty@OC]');
            final answered = bloc.stream.firstWhere(
              (state) => state.tape == expected || state.toast != null,
            );
            press(bloc, '0 ft');
            bloc.add(const CalculatorChipTapped(0));
            press(bloc, '[Qty@OC]');
            await answered;
          },
          verify: (bloc) {
            expect(bloc.state.toast, isNull);
            expect(bloc.state.tape, pressed('0 ft tap:0 [Qty@OC]'));
          },
        );

        for (final keys in const [
          '[Length] 0 ft + 5 ft',
          '[Length] 0 ft × 1 0 ft ft',
        ]) {
          blocTest<CalculatorBloc, CalculatorState>(
            '$keys then Footng raises no Alert: the Length 0ft is read only '
            'behind another named side, never behind an operator or an area '
            '(row 485; point 9), and the key does what it did before',
            build: () => bloc,
            act: (bloc) async {
              final expected = pressed('$keys [Footng]');
              final answered = bloc.stream.firstWhere(
                (state) => state.tape == expected || state.toast != null,
              );
              press(bloc, '$keys [Footng]');
              await answered;
            },
            verify: (bloc) {
              expect(bloc.state.toast, isNull);
              expect(bloc.state.tape, pressed('$keys [Footng]'));
            },
          );
        }

        blocTest<CalculatorBloc, CalculatorState>(
          '( 0 Feet − 12 Feet ) × 10 Feet = then Msnry is refused with "Area '
          'must be more than zero": the display keeps the area and the chip '
          'stays Calc (row 458)',
          build: () => bloc,
          act: (bloc) async {
            final told = bloc.stream.firstWhere((state) => state.toast != null);
            bloc.add(const CalculatorControlActioned(ControlAction.paren));
            press(bloc, '0 ft − 1 2 ft');
            bloc.add(const CalculatorControlActioned(ControlAction.paren));
            press(bloc, '× 1 0 ft = [Msnry]');
            await told;
          },
          verify: (bloc) {
            expect(bloc.state.toast, const CalculatorAreaMoreThanZeroToast());
            expect(bloc.state.labelKeyId, Tape.calcKey);
            expect(bloc.state.tape, pressed('( 0 ft − 1 2 ft ( × 1 0 ft ='));
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'Msnry on an area above zero, with every block size deleted or '
          'not, raises no Alert and does what it did before: the piece '
          'counts are held (rows 239 and 513) and the block table its Alert '
          'would point at is not built (row 599)',
          build: () => bloc,
          act: (bloc) async {
            final pieces = await stores
                .watchSizes(SizeStore.masonry, MeasurementSystem.imperial)
                .first;
            for (final piece in pieces) {
              await stores.deleteSize(piece);
            }
            final expected = pressed('1 8 0 ft ft [Msnry]');
            final opened = bloc.stream.firstWhere(
              (state) => state.tape == expected || state.toast != null,
            );
            press(bloc, '1 8 0 ft ft [Msnry]');
            await opened;
          },
          verify: (bloc) {
            expect(bloc.state.toast, isNull);
            expect(bloc.state.tape, pressed('1 8 0 ft ft [Msnry]'));
          },
        );

        test('each refusal of a Materials key has its own Alert', () {
          CalculatorToast? toastOf(TapeRefusal reason) =>
              const CalculatorState()
                  .copyWith(refusal: () => TapeRefused(reason))
                  .toast;

          expect(
            toastOf(TapeRefusal.lengthMustBeMoreThanZero),
            const CalculatorLengthMoreThanZeroToast(),
          );
          expect(
            toastOf(TapeRefusal.volumeMustBeMoreThanZero),
            const CalculatorVolumeMoreThanZeroToast(),
          );
        });
      });
    });
  });
}
