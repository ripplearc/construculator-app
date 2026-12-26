import 'package:construculator/features/preview/domain/repositories/markup_lines_repository.dart';
import 'package:construculator/features/preview/domain/repositories/quantity_lines_repository.dart';
import 'package:construculator/features/preview/preview_module.dart';
import 'package:construculator/features/preview/testing/fake_quantity_lines_repository.dart';
import 'package:flutter_modular/flutter_modular.dart';

/// The Preview module with the cost lines of an estimate supplied by a test,
/// because nothing in the app builds them yet.
class PreviewTestModule extends PreviewModule {
  /// The markup lines every estimate reads.
  final MarkupLinesRepository markupLines;

  /// The quantity lines every estimate reads.
  final QuantityLinesRepository quantityLines;

  /// Creates the module with [markupLines] and [quantityLines] bound.
  PreviewTestModule(
    super.appBootstrap,
    this.markupLines, {
    QuantityLinesRepository? quantityLines,
  }) : quantityLines = quantityLines ?? FakeQuantityLinesRepository();

  @override
  void binds(Injector i) {
    super.binds(i);
    i.addInstance<MarkupLinesRepository>(markupLines);
    i.addInstance<QuantityLinesRepository>(quantityLines);
  }
}
