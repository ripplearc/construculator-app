import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_content_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_send_status_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/features/preview/domain/mappers/preview_send_status_mapper.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const mapper = PreviewSendStatusMapper();
  final now = DateTime(2026, 6, 1);
  final sentAt = DateTime(2026, 4, 22, 9, 30);

  PreviewContent content({
    String estimateName = 'Bedroom 2',
    List<QuantityLine> quantityLines = const [],
    EstimateDetailLevel level = EstimateDetailLevel.summary,
  }) => PreviewContent(
    estimateName: estimateName,
    lines: const [
      MarkupLine(
        id: 'line-1',
        category: MarkupCategory.material,
        quantity: 4,
        unitPriceCents: 2500,
        costCents: 10000,
      ),
    ],
    quantityLines: quantityLines,
    markupConfiguration: const MarkupConfiguration(
      overallType: MarkupType.overall,
      overallValue: MarkupValue(type: MarkupValueType.percentage, value: 15),
    ),
    showMarkup: false,
    detailLevel: level,
  );

  SentEstimateSnapshot sentSnapshot({
    DateTime? at,
    String? linkRecipientName,
  }) => SentEstimateSnapshot(
    referenceNumber: 1042,
    sentAt: at ?? sentAt,
    linkRecipientName: linkRecipientName,
    content: content(),
  );

  test('an estimate never sent is a draft', () {
    final status = mapper.map(sent: null, content: content(), now: now);

    expect(status, const PreviewSendStatus.draft());
    expect(status.isSent, isFalse);
  });

  test('an estimate that matches its send has no changes', () {
    final status = mapper.map(
      sent: sentSnapshot(),
      content: content(),
      now: now,
    );

    expect(status.isSent, isTrue);
    expect(status.sentAt, sentAt);
    expect(status.hasChangesSinceSend, isFalse);
  });

  const sentLines = [
    QuantityLine(
      id: 'a',
      category: MarkupCategory.material,
      name: 'Drywall',
      quantity: 13,
      unit: QuantityUnit.sheets,
    ),
  ];
  const editedLines = [
    QuantityLine(
      id: 'a',
      category: MarkupCategory.material,
      name: 'Drywall',
      quantity: 14,
      unit: QuantityUnit.sheets,
    ),
  ];

  PreviewSendStatus statusAfterQuantityEdit(EstimateDetailLevel level) =>
      mapper.map(
        sent: SentEstimateSnapshot(
          referenceNumber: 1042,
          sentAt: sentAt,
          content: content(quantityLines: sentLines, level: level),
        ),
        content: content(quantityLines: editedLines, level: level),
        now: now,
      );

  test('a changed quantity is a change since a Quantities copy was sent', () {
    expect(
      statusAfterQuantityEdit(
        EstimateDetailLevel.quantities,
      ).hasChangesSinceSend,
      isTrue,
    );
  });

  test('a changed quantity is no change to a Summary or Detailed copy', () {
    expect(
      statusAfterQuantityEdit(EstimateDetailLevel.summary).hasChangesSinceSend,
      isFalse,
    );
    expect(
      statusAfterQuantityEdit(EstimateDetailLevel.detailed).hasChangesSinceSend,
      isFalse,
    );
  });

  test('an estimate that differs from its send has changes', () {
    final status = mapper.map(
      sent: sentSnapshot(),
      content: content(estimateName: 'Bedroom 3'),
      now: now,
    );

    expect(status.hasChangesSinceSend, isTrue);
  });

  test('a send in an earlier year is marked, one in this year is not', () {
    final earlier = mapper.map(
      sent: sentSnapshot(at: DateTime(2025, 12, 31, 12)),
      content: content(),
      now: now,
    );
    final thisYear = mapper.map(
      sent: sentSnapshot(at: DateTime(2026, 1, 1, 12)),
      content: content(),
      now: now,
    );

    expect(earlier.sentInEarlierYear, isTrue);
    expect(thisYear.sentInEarlierYear, isFalse);
  });

  test('names the first word of the one person a link went to', () {
    final status = mapper.map(
      sent: sentSnapshot(linkRecipientName: 'Judy Smith'),
      content: content(),
      now: now,
    );

    expect(status.linkRecipientFirstName, 'Judy');
  });

  test('names nobody after a send that was not a link to one person', () {
    final status = mapper.map(
      sent: sentSnapshot(),
      content: content(),
      now: now,
    );

    expect(status.linkRecipientFirstName, isNull);
  });
}
