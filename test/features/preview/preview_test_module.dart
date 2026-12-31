import 'package:construculator/features/preview/domain/repositories/preview_lines_repository.dart';
import 'package:construculator/features/preview/preview_module.dart';
import 'package:flutter_modular/flutter_modular.dart';

/// The Preview module with the cost lines of an estimate supplied by a test,
/// so a test does not have to seed cost items.
class PreviewTestModule extends PreviewModule {
  /// The lines every estimate reads.
  final PreviewLinesRepository previewLines;

  /// Creates the module with [previewLines] bound.
  PreviewTestModule(super.appBootstrap, this.previewLines);

  @override
  void bindCostLines(Injector i) {
    i.addInstance<PreviewLinesRepository>(previewLines);
  }
}
