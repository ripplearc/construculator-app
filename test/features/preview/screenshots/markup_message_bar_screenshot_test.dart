import 'dart:async';

import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_message_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/features/preview/domain/repositories/markup_lines_repository.dart';
import 'package:construculator/features/preview/presentation/bloc/markup_sheet_bloc/markup_sheet_bloc.dart';
import 'package:construculator/features/preview/presentation/widgets/markup_message_bar.dart';
import 'package:construculator/features/preview/testing/fake_markup_lines_repository.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';
import 'package:construculator/libraries/estimation/testing/fake_cost_estimation_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/fake_kept_rates_account.dart';
import '../../../utils/screenshot/font_loader.dart';

class _TestModule extends Module {
  _TestModule(this._account);

  final FakeKeptRatesAccount _account;

  @override
  void binds(Injector i) {
    i.addSingleton<CostEstimationRepository>(FakeCostEstimationRepository.new);
    i.addSingleton<MarkupLinesRepository>(FakeMarkupLinesRepository.new);
    _account.bindIn(i);
    i.add<MarkupSheetBloc>(
      () => MarkupSheetBloc(
        estimations: i(),
        lines: i(),
        keptRatesRepository: i(),
      ),
    );
  }
}

void main() {
  const size = Size(412, 120);

  setUpAll(loadAppFontsAll);

  screenshotThemeGroups('MarkupMessageBar Screenshot Tests', (theme, suffix) {
    testWidgets('a message with its link in full', (tester) async {
      const testName = 'markup_message_bar_rate_added';
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final account = FakeKeptRatesAccount();
      Modular.init(_TestModule(account));
      addTearDown(() {
        Modular.destroy();
        account.dispose();
      });
      final bloc = Modular.get<MarkupSheetBloc>();
      addTearDown(() => unawaited(bloc.close()));
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: BlocProvider.value(
            value: bloc,
            child: const Scaffold(
              body: MarkupMessageBar(
                message: MarkupMessage(
                  kind: MarkupMessageKind.rateAdded,
                  rate: PercentMarkupRate(15),
                  undoTo: AppliedMarkup.none,
                ),
              ),
            ),
          ),
        ),
      );

      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/$testName/${size.width}x${size.height}/$testName$suffix.png',
        ),
      );
    });
  });
}
