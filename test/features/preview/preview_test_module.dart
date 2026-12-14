import 'package:construculator/features/preview/domain/repositories/markup_lines_repository.dart';
import 'package:construculator/features/preview/preview_module.dart';
import 'package:flutter_modular/flutter_modular.dart';

/// The Preview module with the markup lines of an estimate supplied by a test,
/// because nothing in the app builds them yet.
class PreviewTestModule extends PreviewModule {
  /// The lines every estimate reads.
  final MarkupLinesRepository markupLines;

  /// Creates the module with [markupLines] bound.
  PreviewTestModule(super.appBootstrap, this.markupLines);

  @override
  void binds(Injector i) {
    super.binds(i);
    i.addInstance<MarkupLinesRepository>(markupLines);
  }
}
