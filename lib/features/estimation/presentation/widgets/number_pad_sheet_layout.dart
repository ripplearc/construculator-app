import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// The material or equipment cost sheet: [header] pinned at the top,
/// [controls] (the app's own number pad while it is up, or else the button)
/// at the bottom, [panel] pinned on top of the controls, and the form
/// scrolling in the height left (storyboard CUJ 4, "When a keyboard comes
/// up"). It is as tall as its content, up to the height it is given, as in a
/// bottom sheet.
///
/// On a phone too short to pin the panel and still show [minFormHeight] of
/// the form, the panel scrolls with the form instead (Sabona, 2026-11-17).
/// It is pinned again as soon as it fits: when the sheet grows, when the
/// card gets shorter, or when the save-error line drawn with [controls] goes
/// away.
class NumberPadSheetLayout extends StatefulWidget {
  /// The sheet's title row, pinned at the top.
  final Widget header;

  /// Builds the scrolling form. While the panel does not fit it gets
  /// [panel] as `scrollingPanel`, to put at the end of the form; otherwise
  /// null.
  final Widget Function(Widget? scrollingPanel) form;

  /// The summary card, pinned on top of [controls] while it fits.
  final Widget panel;

  /// The number pad or the button, and anything drawn with it, pinned at the
  /// bottom.
  final Widget controls;

  /// The least height of the form to keep in view, about one field row.
  final double minFormHeight;

  const NumberPadSheetLayout({
    super.key,
    required this.header,
    required this.form,
    required this.panel,
    required this.controls,
    required this.minFormHeight,
  });

  @override
  State<NumberPadSheetLayout> createState() => _NumberPadSheetLayoutState();
}

class _NumberPadSheetLayoutState extends State<NumberPadSheetLayout> {
  bool _panelScrolls = false;
  final _scrolledPanel = _PanelHeight();

  @override
  Widget build(BuildContext context) {
    return _PinnedSheet(
      minFormHeight: widget.minFormHeight,
      scrolledPanel: _panelScrolls ? _scrolledPanel : null,
      panelResizes: _scrolledPanel.resizes,
      onPanelScrollsChanged: _setPanelScrolls,
      children: [
        KeyedSubtree(key: const ValueKey(_Slot.header), child: widget.header),
        KeyedSubtree(
          key: const ValueKey(_Slot.form),
          child: widget.form(
            _panelScrolls
                ? _MeasuredPanel(
                    height: _scrolledPanel,
                    onResized: _relayoutLater,
                    child: widget.panel,
                  )
                : null,
          ),
        ),
        if (!_panelScrolls)
          KeyedSubtree(key: const ValueKey(_Slot.panel), child: widget.panel),
        KeyedSubtree(
          key: const ValueKey(_Slot.controls),
          child: widget.controls,
        ),
      ],
    );
  }

  void _setPanelScrolls(bool scrolls) =>
      _relayoutLater(() => _panelScrolls = scrolls);

  void _relayoutLater([VoidCallback? change]) {
    // Called during layout, where setState is not allowed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(change ?? () {});
    });
  }
}

enum _Slot { header, form, panel, controls }

class _PanelHeight {
  double value = 0;
  int resizes = 0;
}

class _MeasuredPanel extends SingleChildRenderObjectWidget {
  final _PanelHeight height;
  final VoidCallback onResized;

  const _MeasuredPanel({
    required this.height,
    required this.onResized,
    required super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasuredPanel(height, onResized);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMeasuredPanel renderObject,
  ) {
    renderObject
      ..height = height
      ..onResized = onResized;
  }
}

class _RenderMeasuredPanel extends RenderProxyBox {
  _PanelHeight height;
  VoidCallback onResized;

  _RenderMeasuredPanel(this.height, this.onResized);

  @override
  void performLayout() {
    super.performLayout();
    if (size.height == height.value) return;
    height
      ..value = size.height
      ..resizes += 1;
    // The form is a relayout boundary, so the sheet's layout does not run
    // again by itself when only the card changes.
    onResized();
  }
}

class _PinnedSheet extends MultiChildRenderObjectWidget {
  final double minFormHeight;
  final _PanelHeight? scrolledPanel;
  final int panelResizes;
  final ValueChanged<bool> onPanelScrollsChanged;

  const _PinnedSheet({
    required this.minFormHeight,
    required this.scrolledPanel,
    required this.panelResizes,
    required this.onPanelScrollsChanged,
    required super.children,
  });

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPinnedSheet(
    minFormHeight,
    scrolledPanel,
    panelResizes,
    onPanelScrollsChanged,
  );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPinnedSheet renderObject,
  ) {
    renderObject
      ..minFormHeight = minFormHeight
      ..scrolledPanel = scrolledPanel
      ..panelResizes = panelResizes
      ..onPanelScrollsChanged = onPanelScrollsChanged;
  }
}

class _SheetSlot extends ContainerBoxParentData<RenderBox> {}

class _RenderPinnedSheet extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _SheetSlot>,
        RenderBoxContainerDefaultsMixin<RenderBox, _SheetSlot> {
  double _minFormHeight;
  _PanelHeight? scrolledPanel;
  int _panelResizes;
  ValueChanged<bool> onPanelScrollsChanged;

  _RenderPinnedSheet(
    this._minFormHeight,
    this.scrolledPanel,
    this._panelResizes,
    this.onPanelScrollsChanged,
  );

  set minFormHeight(double value) {
    if (value == _minFormHeight) return;
    _minFormHeight = value;
    markNeedsLayout();
  }

  set panelResizes(int value) {
    if (value == _panelResizes) return;
    _panelResizes = value;
    markNeedsLayout();
  }

  ({RenderBox header, RenderBox form, RenderBox? panel, RenderBox controls})
  get _slots {
    final children = getChildrenAsList();
    return (
      header: children.first,
      form: children[1],
      panel: scrolledPanel == null ? children[2] : null,
      controls: children.last,
    );
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _SheetSlot) child.parentData = _SheetSlot();
  }

  Size _sizeFor(BoxConstraints constraints, ChildLayouter layoutChild) {
    final width = constraints.maxWidth;
    final rows = BoxConstraints.tightFor(width: width);
    final slots = _slots;
    final panel = slots.panel;
    final pinned =
        layoutChild(slots.header, rows).height +
        (panel == null ? 0.0 : layoutChild(panel, rows).height) +
        layoutChild(slots.controls, rows).height;
    // The form is as tall as its content, so the sheet is too (storyboard
    // CUJ 4 screen 4). A taller form fills what is left and scrolls.
    final form = layoutChild(
      slots.form,
      BoxConstraints(
        minWidth: width,
        maxWidth: width,
        minHeight: math.max(0.0, constraints.minHeight - pinned),
        maxHeight: math.max(0.0, constraints.maxHeight - pinned),
      ),
    );
    return constraints.constrain(Size(width, pinned + form.height));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _sizeFor(constraints, ChildLayoutHelper.dryLayoutChild);

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) => null;

  double _stackedHeight(double Function(RenderBox child) height) =>
      getChildrenAsList().fold(0.0, (total, child) => total + height(child));

  double _widestWidth(double Function(RenderBox child) width) =>
      getChildrenAsList().fold(0.0, (widest, child) {
        return math.max(widest, width(child));
      });

  @override
  double computeMinIntrinsicHeight(double width) =>
      _stackedHeight((child) => child.getMinIntrinsicHeight(width));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _stackedHeight((child) => child.getMaxIntrinsicHeight(width));

  @override
  double computeMinIntrinsicWidth(double height) =>
      _widestWidth((child) => child.getMinIntrinsicWidth(double.infinity));

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _widestWidth((child) => child.getMaxIntrinsicWidth(double.infinity));

  @override
  void performLayout() {
    size = _sizeFor(constraints, ChildLayoutHelper.layoutChild);
    final slots = _slots;
    final header = slots.header.size.height;
    final controls = slots.controls.size.height;
    final pinnedPanel = slots.panel;
    final scrolled = scrolledPanel;
    // The card is inside the form while it scrolls: laying the form out
    // measured it, so the fit test uses its height from this same layout.
    final panel = scrolled?.value ?? pinnedPanel?.size.height ?? 0;
    final fits =
        constraints.maxHeight - header - panel - controls >= _minFormHeight;
    if (fits == (scrolled != null)) onPanelScrollsChanged(!fits);
    _place(slots.header, 0);
    _place(slots.form, header);
    if (pinnedPanel != null) {
      _place(pinnedPanel, header + slots.form.size.height);
    }
    _place(slots.controls, size.height - controls);
  }

  void _place(RenderBox child, double top) =>
      (child.parentData as _SheetSlot).offset = Offset(0, top);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}
