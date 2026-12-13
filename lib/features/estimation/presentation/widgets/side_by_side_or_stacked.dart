import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

// TODO: [CA-1621] Move SideBySideOrStacked to CoreUI. https://ripplearc.youtrack.cloud/issue/CA-1621
/// Two buttons side by side at equal widths, or one above the other at full
/// width when either needs more than half the width.
///
/// A button label that does not fit is cut off with "…", so at a large text
/// size, such as 2.0, the pair is stacked and both labels stay whole. Each
/// child is measured by its max intrinsic width, so a child must be able to
/// report one, which a `LayoutBuilder` cannot. It reports its own intrinsic
/// sizes and dry layout too, so a parent that measures first, such as
/// `IntrinsicHeight`, gets the size it lays out at.
class SideBySideOrStacked extends MultiChildRenderObjectWidget {
  /// The space between the two children, across or down.
  final double spacing;

  SideBySideOrStacked({
    super.key,
    required this.spacing,
    required Widget first,
    required Widget second,
  }) : super(children: [first, second]);

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSideBySideOrStacked(spacing);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderSideBySideOrStacked).spacing = spacing;
  }
}

class _SideBySideParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderSideBySideOrStacked extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _SideBySideParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _SideBySideParentData> {
  _RenderSideBySideOrStacked(this._spacing);

  double _spacing;

  set spacing(double value) {
    if (value == _spacing) return;
    _spacing = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _SideBySideParentData) {
      child.parentData = _SideBySideParentData();
    }
  }

  bool _fitsSideBySide(double width) {
    final half = (width - _spacing) / 2;
    return getChildrenAsList().every(
      (child) => child.getMaxIntrinsicWidth(double.infinity) <= half,
    );
  }

  double _heightAt(
    double width,
    double Function(RenderBox child, double width) heightOf,
  ) {
    final children = getChildrenAsList();
    if (_fitsSideBySide(width)) {
      final half = (width - _spacing) / 2;
      return children.map((child) => heightOf(child, half)).reduce(math.max);
    }
    return children
            .map((child) => heightOf(child, width))
            .reduce((sum, height) => sum + height) +
        _spacing * (children.length - 1);
  }

  @override
  double computeMinIntrinsicWidth(double height) => getChildrenAsList()
      .map((child) => child.getMinIntrinsicWidth(height))
      .reduce(math.max);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      getChildrenAsList()
              .map((child) => child.getMaxIntrinsicWidth(height))
              .reduce(math.max) *
          2 +
      _spacing;

  @override
  double computeMinIntrinsicHeight(double width) =>
      _heightAt(width, (child, width) => child.getMinIntrinsicHeight(width));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _heightAt(width, (child, width) => child.getMaxIntrinsicHeight(width));

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final width = constraints.maxWidth;
    final height = _heightAt(
      width,
      (child, width) =>
          child.getDryLayout(BoxConstraints.tightFor(width: width)).height,
    );
    return constraints.constrain(Size(width, height));
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final children = getChildrenAsList();
    if (_fitsSideBySide(width)) {
      final half = (width - _spacing) / 2;
      var height = 0.0;
      for (final (index, child) in children.indexed) {
        child.layout(
          BoxConstraints.tightFor(width: half),
          parentUsesSize: true,
        );
        (child.parentData as _SideBySideParentData).offset = Offset(
          index * (half + _spacing),
          0,
        );
        height = math.max(height, child.size.height);
      }
      size = constraints.constrain(Size(width, height));
      return;
    }
    var top = 0.0;
    for (final child in children) {
      child.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
      (child.parentData as _SideBySideParentData).offset = Offset(0, top);
      top += child.size.height + _spacing;
    }
    size = constraints.constrain(Size(width, top - _spacing));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
