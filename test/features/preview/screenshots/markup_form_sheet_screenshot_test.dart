import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:construculator/features/preview/domain/validators/markup_field_validator.dart';
import 'package:construculator/features/preview/presentation/bloc/markup_form_bloc/markup_form_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/markup_sheet_bloc/markup_sheet_bloc.dart';
import 'package:construculator/features/preview/presentation/widgets/markup_form_sheet.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/screenshot/font_loader.dart';

const _lines = [
  MarkupLine(
    id: 'flooring',
    category: MarkupCategory.material,
    quantity: 410.67,
    unitPriceCents: 250,
  ),
  MarkupLine(
    id: 'paint',
    category: MarkupCategory.material,
    quantity: 3.3,
    unitPriceCents: 5200,
  ),
  MarkupLine(
    id: 'drywall',
    category: MarkupCategory.material,
    quantity: 14.575,
    unitPriceCents: 1450,
  ),
  MarkupLine(
    id: 'tape',
    category: MarkupCategory.material,
    quantity: 3,
    unitPriceCents: 900,
  ),
  MarkupLine(
    id: 'hang',
    category: MarkupCategory.labor,
    quantity: 16,
    unitPriceCents: 5200,
  ),
  MarkupLine(
    id: 'closet',
    category: MarkupCategory.labor,
    quantity: 10,
    unitPriceCents: 7250,
  ),
  MarkupLine(
    id: 'excavator',
    category: MarkupCategory.equipment,
    quantity: 4,
    unitPriceCents: 14500,
  ),
  MarkupLine(
    id: 'delivery',
    category: MarkupCategory.equipment,
    quantity: 1,
    unitPriceCents: 8500,
  ),
];

const _perCategory = AppliedMarkup(
  mode: MarkupMode.perCategory,
  lastOverall: PercentMarkupRate(15),
  perCategory: {MarkupCategory.material: PercentMarkupRate(20)},
);

const _largestLabor = AppliedMarkup(
  mode: MarkupMode.perCategory,
  lastOverall: PercentMarkupRate(15),
  perCategory: {
    MarkupCategory.material: PercentMarkupRate(20),
    MarkupCategory.labor: AmountMarkupRate(99999999),
  },
);

const _largestOverall = AppliedMarkup(
  mode: MarkupMode.overall,
  lastOverall: AmountMarkupRate(99999999),
  perCategory: {},
);

class _TestModule extends Module {
  @override
  void binds(Injector i) {
    i.add<MarkupFormBloc>(MarkupFormBloc.new);
  }
}

void main() {
  const phoneSize = Size(412, 917);
  const narrowSize = Size(360, 1100);
  late MarkupFormBloc bloc;

  setUpAll(loadAppFontsAll);

  setUp(() => Modular.init(_TestModule()));

  tearDown(() async {
    await bloc.close();
    Modular.destroy();
  });

  Future<void> openForm(
    WidgetTester tester,
    ThemeData theme,
    AppliedMarkup markup,
    MarkupFormRequest request, {
    Size size = phoneSize,
    double textScale = 1,
  }) async {
    bloc = Modular.get<MarkupFormBloc>();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    bloc.add(
      MarkupFormStarted(markup: markup, request: request, lines: _lines),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BlocProvider.value(
          value: bloc,
          child: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: MarkupFormSheet(
                showMarkup: false,
                onApply: (_) {},
                onClose: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> matchesGolden(
    WidgetTester tester,
    String name,
    String suffix, {
    Size size = phoneSize,
  }) => expectLater(
    find.byType(Scaffold),
    matchesGoldenFile(
      'goldens/$name/${size.width}x${size.height}/$name$suffix.png',
    ),
  );

  screenshotThemeGroups('MarkupFormSheet Screenshot Tests', (theme, suffix) {
    testWidgets('one rate for the job', (tester) async {
      await openForm(
        tester,
        theme,
        AppliedMarkup.none,
        const MarkupFormRequest(mode: MarkupMode.overall),
      );

      await matchesGolden(tester, 'markup_form_overall', suffix);
    });

    testWidgets('a rate per category', (tester) async {
      await openForm(
        tester,
        theme,
        _perCategory,
        const MarkupFormRequest(
          mode: MarkupMode.perCategory,
          focusCategory: MarkupCategory.material,
        ),
      );

      await matchesGolden(tester, 'markup_form_per_category', suffix);
    });

    testWidgets('one amount for the job, stacked at 130% text', (tester) async {
      await openForm(
        tester,
        theme,
        _largestOverall,
        const MarkupFormRequest(
          mode: MarkupMode.overall,
          fieldKind: MarkupFieldKind.amount,
        ),
        size: narrowSize,
        textScale: 1.3,
      );

      await matchesGolden(
        tester,
        'markup_form_overall_stacked',
        suffix,
        size: narrowSize,
      );
    });

    testWidgets('a rate per category, stacked at 130% text', (tester) async {
      await openForm(
        tester,
        theme,
        _largestLabor,
        const MarkupFormRequest(
          mode: MarkupMode.perCategory,
          focusCategory: MarkupCategory.labor,
        ),
        size: narrowSize,
        textScale: 1.3,
      );

      await matchesGolden(
        tester,
        'markup_form_per_category_stacked',
        suffix,
        size: narrowSize,
      );
    });
  });
}
