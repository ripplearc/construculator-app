import 'package:construculator/libraries/router/routes/preview_routes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('preview_routes', () {
    test('previewPathOf puts the estimate id after the preview path', () {
      expect(previewPathOf('estimate-1'), '/preview/estimate-1');
    });
  });
}
