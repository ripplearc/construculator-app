import 'package:construculator/features/preview/domain/calculators/markup_charge_calculator.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_charge_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_content_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_document_entity.dart';
import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/features/preview/domain/mappers/detailed_price_list_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/preview_document_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/summary_price_list_mapper.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const mapper = PreviewDocumentMapper(
    SummaryPriceListMapper(),
    DetailedPriceListMapper(SummaryPriceListMapper()),
  );
  const markup = MarkupConfiguration(
    overallType: MarkupType.overall,
    overallValue: MarkupValue(type: MarkupValueType.percentage, value: 10),
  );
  const lines = [
    MarkupLine(
      id: 'line-1',
      category: MarkupCategory.material,
      quantity: 10,
      unitPriceCents: 10000,
    ),
  ];
  final MarkupCharge charge = const MarkupChargeCalculator().calculate(
    lines: lines,
    configuration: markup,
  );

  PreviewContent content({
    EstimateDetailLevel level = EstimateDetailLevel.summary,
    String? companyName,
    String? preparedForName,
    String? scopeOfWork,
    String? terms,
  }) => PreviewContent(
    estimateName: 'Bedroom 2',
    lines: lines,
    markupConfiguration: markup,
    showMarkup: false,
    detailLevel: level,
    companyName: companyName,
    preparedForName: preparedForName,
    scopeOfWork: scopeOfWork,
    terms: terms,
  );

  test('carries the names, scope and terms of the content', () {
    final document = mapper.map(
      content: content(
        companyName: 'Rivera Drywall',
        preparedForName: 'Judy Smith',
        scopeOfWork: 'Install flooring',
        terms: '50% deposit',
      ),
      charge: charge,
      sent: null,
    );

    expect(document.companyName, 'Rivera Drywall');
    expect(document.estimateName, 'Bedroom 2');
    expect(document.preparedForName, 'Judy Smith');
    expect(document.preparedForFirstName, 'Judy');
    expect(document.scopeOfWork, 'Install flooring');
    expect(document.terms, '50% deposit');
    expect(document.photos, isEmpty);
  });

  test('a draft has no reference and no valid-until date', () {
    final document = mapper.map(content: content(), charge: charge, sent: null);

    expect(document.reference, isNull);
    expect(document.validUntil, isNull);
  });

  test('a sent estimate prints the reference and date of the last send', () {
    final sentAt = DateTime(2026, 4, 22, 9, 30);
    final sent = SentEstimateSnapshot(
      referenceNumber: 1042,
      sentAt: sentAt,
      content: content(),
    );

    final document = mapper.map(content: content(), charge: charge, sent: sent);

    expect(
      document.reference,
      PreviewReference(
        number: 1042,
        sentAt: sentAt,
        kind: PreviewReferenceKind.estimate,
      ),
    );
    expect(document.validUntil, DateTime(2026, 5, 22));
  });

  test('Summary builds the price list', () {
    final document = mapper.map(content: content(), charge: charge, sent: null);

    expect(document.priceList!.totalCents, 110000);
  });

  test('Summary rows carry no lines', () {
    final document = mapper.map(content: content(), charge: charge, sent: null);

    expect(document.priceList!.rows.single.lines, isEmpty);
  });

  test('Detailed builds the price list with the lines of each category', () {
    final document = mapper.map(
      content: content(level: EstimateDetailLevel.detailed),
      charge: charge,
      sent: null,
    );

    final row = document.priceList!.rows.single;
    expect(document.priceList!.totalCents, 110000);
    expect(row.lines.map((line) => line.id), ['line-1']);
    expect(row.lines.single.amountCents, 110000);
  });

  test('Quantities builds no price list yet', () {
    final document = mapper.map(
      content: content(level: EstimateDetailLevel.quantities),
      charge: charge,
      sent: null,
    );

    expect(document.priceList, isNull);
  });

  test('Quantities leaves the terms out, the other levels print them', () {
    bool showsTerms(EstimateDetailLevel level) => mapper
        .map(
          content: content(level: level),
          charge: charge,
          sent: null,
        )
        .showsTerms;

    expect(showsTerms(EstimateDetailLevel.detailed), isTrue);
    expect(showsTerms(EstimateDetailLevel.summary), isTrue);
    expect(showsTerms(EstimateDetailLevel.quantities), isFalse);
  });

  test('Quantities leaves "Valid until" out, the other levels print it', () {
    bool showsValidUntil(EstimateDetailLevel level) => mapper
        .map(
          content: content(level: level),
          charge: charge,
          sent: null,
        )
        .showsValidUntil;

    expect(showsValidUntil(EstimateDetailLevel.detailed), isTrue);
    expect(showsValidUntil(EstimateDetailLevel.summary), isTrue);
    expect(showsValidUntil(EstimateDetailLevel.quantities), isFalse);
  });

  test('Quantities prints "Scope", the other levels print "Estimate"', () {
    final sentAt = DateTime(2026, 4, 22, 9, 30);

    PreviewReferenceKind? kindOf(EstimateDetailLevel level) {
      final sent = SentEstimateSnapshot(
        referenceNumber: 1042,
        sentAt: sentAt,
        content: content(level: level),
      );
      return mapper
          .map(
            content: content(level: level),
            charge: charge,
            sent: sent,
          )
          .reference!
          .kind;
    }

    expect(kindOf(EstimateDetailLevel.detailed), PreviewReferenceKind.estimate);
    expect(kindOf(EstimateDetailLevel.summary), PreviewReferenceKind.estimate);
    expect(kindOf(EstimateDetailLevel.quantities), PreviewReferenceKind.scope);
  });

  test('a Quantities draft has no reference and still hides "Valid until"', () {
    final document = mapper.map(
      content: content(level: EstimateDetailLevel.quantities),
      charge: charge,
      sent: null,
    );

    expect(document.reference, isNull);
    expect(document.showsValidUntil, isFalse);
  });
}
