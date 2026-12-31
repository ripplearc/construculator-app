import 'package:construculator/features/preview/presentation/bloc/preview_bloc/preview_bloc.dart';
import 'package:construculator/features/preview/preview_routes_module.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/fake_app_bootstrap_factory.dart';

void main() {
  tearDown(Modular.destroy);

  group('PreviewRoutesModule', () {
    // TODO: [CA-1611] Remove the skip when the app binds MarkupLinesRepository. https://ripplearc.youtrack.cloud/issue/CA-1611
    test(
      'gives the route a PreviewBloc the app can build',
      () {
        Modular.init(PreviewRoutesModule(FakeAppBootstrapFactory.create()));

        expect(Modular.get<PreviewBloc>(), isA<PreviewBloc>());
      },
      skip:
          'CA-1611 binds MarkupLinesRepository; until then the route cannot '
          'build its bloc',
    );
  });
}
