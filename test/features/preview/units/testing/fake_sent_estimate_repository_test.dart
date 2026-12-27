import 'dart:async';

import 'package:construculator/features/preview/domain/entities/preview_content_entity.dart';
import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/features/preview/testing/fake_sent_estimate_repository.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final snapshot = SentEstimateSnapshot(
    referenceNumber: 1042,
    sentAt: DateTime(2026, 4, 22),
    content: const PreviewContent(
      estimateName: 'Bedroom 2',
      lines: [],
      markupConfiguration: MarkupConfiguration(
        overallType: MarkupType.overall,
        overallValue: MarkupValue(type: MarkupValueType.percentage, value: 10),
      ),
      showMarkup: false,
      detailLevel: EstimateDetailLevel.summary,
    ),
  );
  late FakeSentEstimateRepository fake;

  setUp(() => fake = FakeSentEstimateRepository());

  test('reads the snapshot set for an estimate', () async {
    fake.setSnapshot('a', snapshot);

    final result = await fake.getLastSentSnapshot('a');

    expect(result.getRightOrNull(), snapshot);
  });

  test('reads an estimate it was not given as never sent', () async {
    final result = await fake.getLastSentSnapshot('other');

    expect(result.isRight(), isTrue);
    expect(result.getRightOrNull(), isNull);
  });

  test('returns the failure it was given', () async {
    final failure = ServerFailure();
    fake.failure = failure;

    final result = await fake.getLastSentSnapshot('a');

    expect(result.getLeftOrNull(), failure);
  });

  test('forgets its snapshots and failure on reset', () async {
    fake
      ..setSnapshot('a', snapshot)
      ..failure = ServerFailure()
      ..reset();

    final result = await fake.getLastSentSnapshot('a');

    expect(result.getRightOrNull(), isNull);
  });

  test('waits for the hold before it answers', () async {
    final hold = Completer<void>();
    fake.hold = hold;
    final order = <String>[];
    final read = fake
        .getLastSentSnapshot('e1')
        .then((_) => order.add('answered'));
    final released = hold.future.then((_) => order.add('released'));

    expect(order, isEmpty);
    hold.complete();
    await Future.wait([read, released]);

    expect(order, unorderedEquals(['released', 'answered']));
    fake.reset();
    expect(fake.hold, isNull);
  });
}
