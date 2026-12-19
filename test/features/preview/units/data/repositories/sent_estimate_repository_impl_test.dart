import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/preview_module.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../../utils/start_test_session.dart';

void main() {
  setUp(() {
    Modular.init(PreviewModule(FakeAppBootstrapFactory.create()));
    startTestSession();
  });

  tearDown(Modular.destroy);

  test(
    'reads every estimate as never sent, until a send keeps a copy',
    () async {
      final repository = Modular.get<SentEstimateRepository>();

      final result = await repository.getLastSentSnapshot('any-estimate');

      expect(result.isRight(), isTrue);
      expect(result.getRightOrNull(), isNull);
    },
  );
}
