import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// The two parts of an [AlertAboveEditor].
enum AlertAboveEditorSlot {
  /// The editor sheet, at the bottom.
  editor,

  /// The Alert, above the editor sheet.
  alert,
}

/// An editor sheet with an Alert that ends at its top edge, over the scrim
/// (decision tree rows 505 and 525).
///
/// The editor keeps its height and its place when the Alert comes and goes.
/// With too little room above the editor, the Alert sits under the status bar
/// and may cover the handle and the title of the editor, never [editorFields]
/// or what is below them. An Alert that needs more room than that gets the
/// room there is, so it has to scroll.
class AlertAboveEditor
    extends
        SlottedMultiChildRenderObjectWidget<AlertAboveEditorSlot, RenderBox> {
  /// The Alert, or `null` while there is none.
  final Widget? alert;

  /// The editor sheet.
  final Widget editor;

  /// The box inside [editor] that holds its fields, or `null` while there is
  /// no [alert].
  final RenderBox? editorFields;

  /// The height of the status bar, which the Alert stays under.
  final double statusBarHeight;

  /// An [editor] with [alert] above it.
  const AlertAboveEditor({
    super.key,
    required this.alert,
    required this.editor,
    required this.editorFields,
    required this.statusBarHeight,
  });

  @override
  Iterable<AlertAboveEditorSlot> get slots => AlertAboveEditorSlot.values;

  @override
  Widget? childForSlot(AlertAboveEditorSlot slot) => switch (slot) {
    AlertAboveEditorSlot.editor => editor,
    AlertAboveEditorSlot.alert => alert,
  };

  @override
  SlottedContainerRenderObjectMixin<AlertAboveEditorSlot, RenderBox>
  createRenderObject(BuildContext context) =>
      _RenderAlertAboveEditor(editorFields, statusBarHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant SlottedContainerRenderObjectMixin<AlertAboveEditorSlot, RenderBox>
    renderObject,
  ) {
    if (renderObject case final _RenderAlertAboveEditor box) {
      box.update(editorFields, statusBarHeight);
    }
  }
}

class _RenderAlertAboveEditor extends RenderBox
    with SlottedContainerRenderObjectMixin<AlertAboveEditorSlot, RenderBox> {
  RenderBox? _editorFields;
  double _statusBarHeight;

  _RenderAlertAboveEditor(this._editorFields, this._statusBarHeight);

  void update(RenderBox? editorFields, double statusBarHeight) {
    if (editorFields == _editorFields && statusBarHeight == _statusBarHeight) {
      return;
    }
    _editorFields = editorFields;
    _statusBarHeight = statusBarHeight;
    markNeedsLayout();
  }

  @override
  Iterable<RenderBox> get children => [
    for (final slot in AlertAboveEditorSlot.values) ?childForSlot(slot),
  ];

  @override
  void performLayout() {
    final editor = childForSlot(AlertAboveEditorSlot.editor);
    if (editor == null) {
      size = constraints.smallest;
      return;
    }
    editor.layout(constraints.loosen(), parentUsesSize: true);
    final editorSize = editor.size;
    final room = constraints.maxHeight - _statusBarHeight;
    final roomAboveEditor = max(0.0, room - editorSize.height);

    var heightAboveEditor = 0.0;
    final alert = childForSlot(AlertAboveEditorSlot.alert);
    if (alert != null) {
      final editorHeader =
          _editorFields?.localToGlobal(Offset.zero, ancestor: editor).dy ?? 0;
      alert.layout(
        BoxConstraints(
          minWidth: editorSize.width,
          maxWidth: editorSize.width,
          maxHeight: max(0, room - editorSize.height + editorHeader),
        ),
        parentUsesSize: true,
      );
      heightAboveEditor = min(alert.size.height, roomAboveEditor);
      _place(alert, top: max(0, editorSize.height - room));
    }
    _place(editor, top: heightAboveEditor);
    size = constraints.constrain(
      Size(editorSize.width, editorSize.height + heightAboveEditor),
    );
  }

  void _place(RenderBox child, {required double top}) {
    if (child.parentData case final BoxParentData parentData) {
      parentData.offset = Offset(0, top);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final child in children) {
      if (child.parentData case final BoxParentData parentData) {
        context.paintChild(child, offset + parentData.offset);
      }
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final child in children.toList().reversed) {
      if (child.parentData case final BoxParentData parentData) {
        final isHit = result.addWithPaintOffset(
          offset: parentData.offset,
          position: position,
          hitTest: (result, transformed) =>
              child.hitTest(result, position: transformed),
        );
        if (isHit) return true;
      }
    }
    return false;
  }
}
