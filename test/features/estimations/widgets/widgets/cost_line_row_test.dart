import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/presentation/widgets/confirmation_dialog.dart';
import 'package:construculator/features/estimation/presentation/widgets/cost_line_row.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../helpers/cost_line_test_items.dart';

void main() {
  var taps = 0;

  setUp(() => taps = 0);

  Future<void> pumpRow(
    WidgetTester tester,
    CostLineRow row, {
    List<LocalizationsDelegate<dynamic>> localizationsDelegates =
        AppLocalizations.localizationsDelegates,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: CoreTheme.light(),
      locale: const Locale('en'),
      localizationsDelegates: localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: row),
    ),
  );

  testWidgets(
    'shows the name, the meta row and the total of an equipment line',
    (tester) async {
      await pumpRow(
        tester,
        CostLineRow(item: equipmentLine(), isHighlighted: false),
      );

      expect(find.text('Scissor lift — 19ft'), findsOneWidget);
      expect(
        find.textContaining(r'4 days · $145.00/day + $85.00 delivery'),
        findsOneWidget,
      );
      expect(find.text(r'$665.00'), findsOneWidget);
    },
  );

  testWidgets('shows a material line with its quantity and price', (
    tester,
  ) async {
    await pumpRow(
      tester,
      CostLineRow(item: materialLine(), isHighlighted: false),
    );

    expect(find.text('Drywall sheets'), findsOneWidget);
    expect(find.textContaining(r'13.25 sheets · $14.50/sheet'), findsOneWidget);
    expect(find.text(r'$211.34'), findsOneWidget);
  });

  testWidgets('shows a labor line with its hours and rate', (tester) async {
    await pumpRow(
      tester,
      CostLineRow(
        item: laborLine(calculation: const {'laborRate': 48}),
        isHighlighted: false,
      ),
    );

    expect(find.text('Framing crew'), findsOneWidget);
    expect(find.textContaining(r'10 h · $48.00/h'), findsOneWidget);
    expect(find.text(r'$480.00'), findsOneWidget);
  });

  testWidgets('shows a 120 character name on one line ending in "…", with '
      'the amount beside it', (tester) async {
    final longName = ('Type-X fire-rated gypsum board ' * 4).substring(0, 120);
    await pumpRow(
      tester,
      CostLineRow(
        item: materialLine(name: longName, total: 104318.6),
        isHighlighted: false,
      ),
    );

    final name = tester.renderObject<RenderParagraph>(find.text(longName));
    final amount = tester.renderObject<RenderParagraph>(
      find.text(r'$104,318.60'),
    );
    expect(longName.length, 120);
    expect(name.overflow, TextOverflow.ellipsis);
    expect(name.didExceedMaxLines, isTrue);
    expect(name.size.height, amount.size.height);
    expect(name.text.style!.fontSize, amount.text.style!.fontSize);
    expect(
      tester.getTopLeft(find.text(r'$104,318.60')).dy,
      tester.getTopLeft(find.text(longName)).dy,
    );
  });

  testWidgets('shows a name that fits whole, with no "…"', (tester) async {
    await pumpRow(
      tester,
      CostLineRow(item: materialLine(), isHighlighted: false),
    );

    final name = tester.renderObject<RenderParagraph>(
      find.text('Drywall sheets'),
    );
    expect(name.didExceedMaxLines, isFalse);
  });

  testWidgets('reports a tap anywhere on the card', (tester) async {
    await pumpRow(
      tester,
      CostLineRow(
        item: materialLine(id: 'm9'),
        isHighlighted: false,
        onTap: () => taps++,
      ),
    );

    await tester.tap(find.byKey(const Key('cost_line_frame_m9')));

    expect(taps, 1);
  });

  testWidgets('reports a tap on the padding of the card, not only the row', (
    tester,
  ) async {
    await pumpRow(
      tester,
      CostLineRow(
        item: materialLine(id: 'm9'),
        isHighlighted: false,
        onTap: () => taps++,
      ),
    );
    final corner = tester.getTopLeft(
      find.byKey(const Key('cost_line_frame_m9')),
    );

    await tester.tapAt(corner + const Offset(2, 2));

    expect(taps, 1);
  });

  testWidgets('highlights the card of the line just added', (tester) async {
    await pumpRow(
      tester,
      CostLineRow(item: materialLine(id: 'm9'), isHighlighted: true),
    );
    final frame = find.byKey(const Key('cost_line_frame_m9'));
    final colors = AppColorsExtension.of(tester.element(frame));

    final box = tester.widget<DecoratedBox>(
      find.descendant(of: frame, matching: find.byType(DecoratedBox)),
    );
    expect((box.decoration as BoxDecoration).color, colors.backgroundBlueLight);
  });

  group('Sample rate tag', () {
    const infoLabel = 'Sample rate info';
    const tag = Key('sample_rate_tag_m7');

    MaterialCostItem sampleLine({
      String name = 'Interior paint · ProClassic',
      String? typedSearchName,
    }) => materialLine(
      id: 'm7',
      name: name,
      typedSearchName: typedSearchName,
      quantity: 3,
      unit: Unit.gallons,
      unitPrice: 52,
      total: 171.6,
      rateStatus: RateStatus.sampleRateUnverified,
    );

    testWidgets('shows the tag with its info icon while the sample rate is '
        'not confirmed, the icon a button of its own for screen readers', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpRow(
        tester,
        CostLineRow(item: sampleLine(), isHighlighted: true),
      );

      expect(
        find.descendant(
          of: find.byKey(tag),
          matching: find.text('Sample rate'),
        ),
        findsOneWidget,
      );
      final info = tester.getSemantics(find.bySemanticsLabel(infoLabel));
      expect(info.isMergedIntoParent, isFalse);
      expect(info.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      semantics.dispose();
    });

    for (final status in [
      RateStatus.ownRateConfirmed,
      RateStatus.ownRateUnconfirmed,
      RateStatus.missing,
    ]) {
      testWidgets('shows no tag when the rate is ${status.name}', (
        tester,
      ) async {
        await pumpRow(
          tester,
          CostLineRow(
            item: materialLine(id: 'm7', rateStatus: status),
            isHighlighted: false,
          ),
        );

        expect(find.byKey(tag), findsNothing);
        expect(find.text('Sample rate'), findsNothing);
      });
    }

    testWidgets('shows the tag without the info icon when the line has no '
        'name, as the form shows no hint then', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpRow(
        tester,
        CostLineRow(item: sampleLine(name: '  '), isHighlighted: false),
      );

      expect(find.byKey(tag), findsOneWidget);
      expect(find.bySemanticsLabel(infoLabel), findsNothing);
      semantics.dispose();
    });

    testWidgets('the info icon opens the explanation with Your rates in '
        'semibold, and does not open the line', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpRow(
        tester,
        CostLineRow(
          item: sampleLine(),
          isHighlighted: false,
          onTap: () => taps++,
        ),
      );

      await tester.tap(find.bySemanticsLabel(infoLabel));
      await tester.pumpAndSettle();

      expect(taps, 0);
      final dialog = find.byType(ConfirmationDialog);
      expect(
        find.descendant(of: dialog, matching: find.text('Sample rate')),
        findsOneWidget,
      );
      expect(find.text('Close'), findsOneWidget);
      expect(find.byKey(ConfirmationDialog.secondaryButtonKey), findsNothing);
      final body = tester.widget<RichText>(
        find.descendant(
          of: find.byKey(ConfirmationDialog.bodyKey),
          matching: find.byType(RichText),
        ),
      );
      expect(
        body.text.toPlainText(),
        r'$52.00 /gal is a sample price. To save it to Your rates, open '
        'interior paint · proclassic and tap Save as my default.',
      );
      final bold = <String>[];
      body.text.visitChildren((span) {
        if (span is TextSpan) {
          final style = span.style;
          final text = span.text;
          if (style != null &&
              text != null &&
              style.fontWeight == FontWeight.w600) {
            bold.add(text);
          }
        }
        return true;
      });
      expect(bold, ['Your rates']);
      semantics.dispose();
    });

    for (final (named, typedSearchName, shownName) in [
      (
        'by the name typed before the product, in lower case',
        ' Interior Paint ',
        'interior paint',
      ),
      (
        'by its whole name when it was saved without a typed name',
        null,
        'interior paint · proclassic',
      ),
      (
        'by its whole name when nothing was typed before the pick',
        '',
        'interior paint · proclassic',
      ),
    ]) {
      testWidgets('the note names the line $named', (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpRow(
          tester,
          CostLineRow(
            item: sampleLine(typedSearchName: typedSearchName),
            isHighlighted: false,
          ),
        );

        await tester.tap(find.bySemanticsLabel(infoLabel));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(ConfirmationDialog.bodyKey),
            matching: find.text(
              '\$52.00 /gal is a sample price. To save it to Your rates, open '
              '$shownName and tap Save as my default.',
              findRichText: true,
            ),
          ),
          findsOneWidget,
        );
        semantics.dispose();
      });
    }

    testWidgets('the note names the line without the spaces at its ends', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpRow(
        tester,
        CostLineRow(
          item: sampleLine(name: '  Interior paint  '),
          isHighlighted: false,
        ),
      );

      await tester.tap(find.bySemanticsLabel(infoLabel));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(ConfirmationDialog.bodyKey),
          matching: find.text(
            r'$52.00 /gal is a sample price. To save it to Your rates, open '
            'interior paint and tap Save as my default.',
            findRichText: true,
          ),
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('a translation without the bold words shows the note as '
        'plain text', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpRow(
        tester,
        CostLineRow(item: sampleLine(), isHighlighted: false),
        localizationsDelegates: [
          const _NoteWithoutBoldWordsDelegate(),
          ...AppLocalizations.localizationsDelegates,
        ],
      );

      await tester.tap(find.bySemanticsLabel(infoLabel));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final body = tester.widget<RichText>(
        find.descendant(
          of: find.byKey(ConfirmationDialog.bodyKey),
          matching: find.byType(RichText),
        ),
      );
      expect(body.text.toPlainText(), _NoteWithoutBoldWords.note);
      var boldSpans = 0;
      body.text.visitChildren((span) {
        final style = span.style;
        if (style != null && style.fontWeight == FontWeight.w600) {
          boldSpans++;
        }
        return true;
      });
      expect(boldSpans, 0);
      semantics.dispose();
    });

    testWidgets('Close closes the explanation, and the icon opens it again', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpRow(
        tester,
        CostLineRow(item: sampleLine(), isHighlighted: false),
      );
      await tester.tap(find.bySemanticsLabel(infoLabel));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      expect(find.byType(ConfirmationDialog), findsNothing);

      await tester.tap(find.bySemanticsLabel(infoLabel));
      await tester.pumpAndSettle();

      expect(find.byType(ConfirmationDialog), findsOneWidget);
      semantics.dispose();
    });
  });
}

class _NoteWithoutBoldWords extends AppLocalizationsEn {
  static const note = 'This price comes from the sample cost file.';

  @override
  String materialSampleRateNoteText(
    String price,
    String yourRates,
    String itemName,
  ) => note;
}

class _NoteWithoutBoldWordsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _NoteWithoutBoldWordsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<AppLocalizations> load(Locale locale) =>
      SynchronousFuture(_NoteWithoutBoldWords());

  @override
  bool shouldReload(_NoteWithoutBoldWordsDelegate old) => false;
}
