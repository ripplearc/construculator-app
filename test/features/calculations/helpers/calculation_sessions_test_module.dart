import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/calculations/presentation/bloc/calculation_sessions_bloc/calculation_sessions_bloc.dart';
import 'package:construculator/libraries/calculation/calculation_library_module.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/router/testing/router_test_module.dart';
import 'package:construculator/libraries/time/clock_module.dart';
import 'package:flutter_modular/flutter_modular.dart';

/// The sessions bloc over the real calculation library with a fake
/// router: what the bloc, page and a11y tests init.
class CalculationSessionsTestModule extends Module {
  /// The bootstrap whose fakes the calculation library reads.
  final AppBootstrap appBootstrap;

  /// The module over [appBootstrap].
  CalculationSessionsTestModule(this.appBootstrap);

  @override
  List<Module> get imports => [
    RouterTestModule(),
    ClockModule(),
    CalculationLibraryModule(appBootstrap),
  ];

  @override
  void binds(Injector i) {
    i.add<CalculationSessionsBloc>(
      () => CalculationSessionsBloc(repository: i(), clock: i()),
    );
  }
}

/// A tape typed from [keys] separated by spaces: digits, `ft`, `in`, `×`,
/// `+`, `=` and `[Key]` for a function key.
Tape typedTape(String keys) {
  var tape = const Tape();
  for (final key in keys.split(' ')) {
    final outcome = switch (key) {
      'ft' => tape.pressUnit(Unit.foot),
      'in' => tape.pressUnit(Unit.inch),
      '×' => tape.pressOperator(Operator.multiply),
      '+' => tape.pressOperator(Operator.add),
      '=' => tape.pressEquals(),
      _ when key.startsWith('[') => tape.pressFunctionKey(
        key.substring(1, key.length - 1),
      ),
      _ => tape.typeDigit(key),
    };
    tape = (outcome as TapeChanged).tape;
  }
  return tape;
}
