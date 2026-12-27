import 'package:construculator/features/preview/domain/entities/preview_send_status_entity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PreviewSendStatus', () {
    PreviewSendStatus sent({bool hasChangesSinceSend = false}) =>
        PreviewSendStatus.sent(
          sentAt: DateTime.utc(2026, 12, 1),
          sentInEarlierYear: false,
          hasChangesSinceSend: hasChangesSinceSend,
        );

    test('is equal to a status with the same values', () {
      expect(sent(), sent());
    });

    test('differs when the estimate changed since the send', () {
      expect(sent(), isNot(sent(hasChangesSinceSend: true)));
    });

    test('tells a draft from a sent estimate', () {
      expect(const PreviewSendStatus.draft().isSent, isFalse);
      expect(sent().isSent, isTrue);
    });
  });
}
