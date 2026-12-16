import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

// TODO: [CA-1621] Move TapZoneScope and TapZone to CoreUI. https://ripplearc.youtrack.cloud/issue/CA-1621
/// Gives each [TapZone] inside it a tap area at least [TapZone.minSize]
/// square around the control's centre, without changing the layout. The area
/// stays inside the control's row, the nearest widget around the control
/// inside the scope that reacts to touch, such as the row's tap handler or a
/// scroll view: it moves up or down to fit the row, and a row shorter than
/// [TapZone.minSize] cuts it to the row's height. So a tap below the row goes
/// to the next row, not to the zone.
///
/// Flutter sends a tap to a widget only when the tap lands inside the box of
/// every widget above it. The unit pill is drawn 32 dp tall in a 32 dp box,
/// so a tap more than 16 dp above or below its centre misses it, even though
/// the pill reports a 48 dp tap area to screen readers. Wrap the form in a
/// scope, so the scope's box holds the whole area, and the control in a
/// [TapZone].
///
/// A tap that already lands on a [TapZone] goes there as usual. A tap that
/// lands on no zone, but inside a zone's area, goes to the nearest such zone
/// first and then to whatever is under it, so the zone's own tap wins over a
/// tap handler on the row. A zone scrolled or clipped out of view at the
/// point nearest the tap takes no tap.
///
/// Every control with its own tap inside the scope must be a [TapZone]
/// too. A plain control inside a zone's area loses taps near its edge to
/// that zone.
///
/// Example:
///
/// ```dart
/// TapZoneScope(
///   child: Row(children: [quantityField, TapZone(child: unitPill)]),
/// )
/// ```
class TapZoneScope extends SingleChildRenderObjectWidget {
  const TapZoneScope({super.key, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTapZoneScope();
}

/// A control that takes taps across at least [minSize] x [minSize] dp around
/// its centre, kept inside its row as [TapZoneScope] says, when an ancestor
/// [TapZoneScope] holds that area. Outside a scope it behaves like its child.
class TapZone extends SingleChildRenderObjectWidget {
  /// The smallest tap area: the Android minimum, which also meets the iOS
  /// minimum of 44 dp.
  static const double minSize = CoreSpacing.space12;

  const TapZone({super.key, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTapZone();
}

class _RenderTapZoneScope extends RenderProxyBox {
  final Set<_RenderTapZone> _zones = {};

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) return false;
    final zone = _zoneAroundMiss(position);
    if (zone != null) {
      result.addWithPaintTransform(
        transform: zone.getTransformTo(this),
        position: position,
        hitTest: (result, local) =>
            zone.hitTest(result, position: zone._nearestInside(local)),
      );
    }
    final isHit = hitTestChildren(result, position: position) || zone != null;
    if (isHit) result.add(BoxHitTestEntry(this, position));
    return isHit;
  }

  _RenderTapZone? _zoneAroundMiss(Offset position) {
    if (_zones.isEmpty) return null;
    final probe = BoxHitTestResult();
    hitTestChildren(probe, position: position);
    // A tap on a zone, or inside one, needs no help.
    if (probe.path.any((entry) => entry.target is _RenderTapZone)) return null;
    _RenderTapZone? nearest;
    var nearestDistance = double.infinity;
    for (final zone in _zones) {
      final area = zone._areaIn(this);
      if (!area.contains(position)) continue;
      final distance = (area.center - position).distanceSquared;
      if (distance < nearestDistance && _isShownNear(zone, position)) {
        nearest = zone;
        nearestDistance = distance;
      }
    }
    return nearest;
  }

  bool _isShownNear(_RenderTapZone zone, Offset position) {
    final toScope = zone.getTransformTo(this);
    final toZone = Matrix4.tryInvert(toScope);
    if (toZone == null) return false;
    final inZone = zone._nearestInside(
      MatrixUtils.transformPoint(toZone, position),
    );
    final probe = BoxHitTestResult();
    hitTestChildren(
      probe,
      position: MatrixUtils.transformPoint(toScope, inZone),
    );
    return probe.path.any((entry) => entry.target == zone);
  }
}

class _RenderTapZone extends RenderProxyBox {
  _RenderTapZoneScope? _scope;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    var node = parent;
    while (node != null && node is! _RenderTapZoneScope) {
      node = node.parent;
    }
    _scope = node as _RenderTapZoneScope?;
    _scope?._zones.add(this);
  }

  @override
  void detach() {
    _scope?._zones.remove(this);
    _scope = null;
    super.detach();
  }

  Rect _areaIn(RenderBox scope) {
    final drawn = MatrixUtils.transformRect(
      getTransformTo(scope),
      Offset.zero & size,
    );
    final area = Rect.fromCenter(
      center: drawn.center,
      width: math.max(drawn.width, TapZone.minSize),
      height: math.max(drawn.height, TapZone.minSize),
    );
    final row = _rowIn(scope);
    if (row == null) return area;
    final top = math.max(row.top, math.min(area.top, row.bottom - area.height));
    return Rect.fromLTRB(
      area.left,
      top,
      area.right,
      math.min(row.bottom, top + area.height),
    );
  }

  Rect? _rowIn(RenderBox scope) {
    for (var node = parent; node != null && node != scope; node = node.parent) {
      if (node is RenderPointerListener) {
        return MatrixUtils.transformRect(
          node.getTransformTo(scope),
          Offset.zero & node.size,
        );
      }
    }
    return null;
  }

  Offset _nearestInside(Offset local) {
    // Box.contains excludes the right and bottom edges, so stay just inside.
    final insideRight = math.max(0.0, size.width - precisionErrorTolerance);
    final insideBottom = math.max(0.0, size.height - precisionErrorTolerance);
    return Offset(
      local.dx.clamp(0.0, insideRight),
      local.dy.clamp(0.0, insideBottom),
    );
  }
}
