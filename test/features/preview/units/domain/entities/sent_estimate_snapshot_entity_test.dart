import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_content_entity.dart';
import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const markup = MarkupConfiguration(
    overallType: MarkupType.overall,
    overallValue: MarkupValue(type: MarkupValueType.percentage, value: 15),
  );
  const line = MarkupLine(
    id: 'line-1',
    category: MarkupCategory.material,
    quantity: 4,
    unitPriceCents: 2500,
    costCents: 10000,
  );

  PreviewContent content({
    String estimateName = 'Bedroom 2',
    List<MarkupLine> lines = const [line],
    MarkupConfiguration markupConfiguration = markup,
    bool showMarkup = false,
    EstimateDetailLevel detailLevel = EstimateDetailLevel.summary,
    String? companyName,
    String? preparedForName,
    String? scopeOfWork,
    String? terms,
  }) => PreviewContent(
    estimateName: estimateName,
    lines: lines,
    quantityLines: const [],
    markupConfiguration: markupConfiguration,
    showMarkup: showMarkup,
    detailLevel: detailLevel,
    companyName: companyName,
    preparedForName: preparedForName,
    scopeOfWork: scopeOfWork,
    terms: terms,
  );

  SentEstimateSnapshot snapshotOf(PreviewContent sent, {DateTime? sentAt}) =>
      SentEstimateSnapshot(
        referenceNumber: 1042,
        sentAt: sentAt ?? DateTime(2026, 4, 22, 9, 30),
        content: sent,
      );

  group('isChangedBy', () {
    test('is false for the same content', () {
      expect(snapshotOf(content()).isChangedBy(content()), isFalse);
    });

    test('is false when a change is undone', () {
      final snapshot = snapshotOf(content(terms: '50% deposit'));
      final edited = content(terms: '40% deposit');

      expect(snapshot.isChangedBy(edited), isTrue);
      expect(snapshot.isChangedBy(content(terms: '50% deposit')), isFalse);
    });

    final changes = <String, PreviewContent>{
      'the estimate name': content(estimateName: 'Bedroom 3'),
      'a line': content(
        lines: const [
          MarkupLine(
            id: 'line-1',
            category: MarkupCategory.material,
            quantity: 5,
            unitPriceCents: 2500,
            costCents: 12500,
          ),
        ],
      ),
      'the markup': content(
        markupConfiguration: const MarkupConfiguration(
          overallType: MarkupType.overall,
          overallValue: MarkupValue(
            type: MarkupValueType.percentage,
            value: 20,
          ),
        ),
      ),
      'the markup switch': content(showMarkup: true),
      'the detail level': content(detailLevel: EstimateDetailLevel.detailed),
      'the company name': content(companyName: 'Rivera Drywall'),
      'the name under Prepared for': content(preparedForName: 'Judy Smith'),
      'the scope of work': content(scopeOfWork: 'Install flooring'),
      'the terms': content(terms: '50% deposit'),
    };

    changes.forEach((name, changed) {
      test('is true when $name changes', () {
        expect(snapshotOf(content()).isChangedBy(changed), isTrue);
      });
    });
  });

  group('equality', () {
    test('holds for two copies of the same send', () {
      expect(snapshotOf(content()), snapshotOf(content()));
    });

    test('fails for a different send of the same content', () {
      final later = snapshotOf(content(), sentAt: DateTime(2026, 4, 23));

      expect(later, isNot(snapshotOf(content())));
    });
  });

  group('validUntil', () {
    test('is 30 days after the day of the send', () {
      final snapshot = snapshotOf(
        content(),
        sentAt: DateTime(2026, 4, 22, 23, 59),
      );

      expect(snapshot.validUntil, DateTime(2026, 5, 22));
    });

    test('rolls over the end of a year', () {
      final snapshot = snapshotOf(content(), sentAt: DateTime(2026, 12, 20));

      expect(snapshot.validUntil, DateTime(2027, 1, 19));
    });
  });
}
