import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Lays out [child] as is and tells [onHeightChanged] its height after each
/// layout that changes it, again when it moves under a new parent, and null
/// once it leaves the screen.
///
/// The call comes during layout or while the tree is being changed, where
/// Flutter does not allow `setState`. `MaterialCostFormFields` waits for the
/// end of the frame before it passes the height on.
class HeightReporter extends SingleChildRenderObjectWidget {
  /// Told the child's new height, or null when it leaves the screen.
  final ValueChanged<double?> onHeightChanged;

  const HeightReporter({
    super.key,
    required this.onHeightChanged,
    required super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderHeightReporter(onHeightChanged);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderHeightReporter renderObject,
  ) {
    renderObject.onHeightChanged = onHeightChanged;
  }
}

/// The render object of [HeightReporter].
class RenderHeightReporter extends RenderProxyBox {
  /// Told the child's new height, or null when it leaves the screen.
  ValueChanged<double?> onHeightChanged;
  double? _reportedHeight;

  /// Creates a render object that reports to [onHeightChanged].
  RenderHeightReporter(this.onHeightChanged);

  @override
  void performLayout() {
    super.performLayout();
    if (size.height == _reportedHeight) return;
    _reportedHeight = size.height;
    onHeightChanged(size.height);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    // A child moved under a new parent keeps its size and may skip layout.
    if (hasSize) {
      _reportedHeight = size.height;
      onHeightChanged(size.height);
    }
  }

  @override
  void detach() {
    _reportedHeight = null;
    onHeightChanged(null);
    super.detach();
  }
}
