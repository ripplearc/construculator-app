import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Keeps the heights of the field rows of a cost form and writes the tallest
/// one to a notifier at the end of each frame that changes a height.
///
/// Each row sits in a `HeightReporter` that calls [reporterFor] with a key of
/// its own, such as an enum value.
class TallestFieldRowTracker {
  final ValueNotifier<double>? Function() _tallest;
  final _heights = <Object, double>{};
  bool _isWriteScheduled = false;

  /// Creates a tracker that writes to the notifier [tallest] returns. It is
  /// asked again at the end of the frame, and returns null when there is
  /// nothing to write to, such as after the form is gone.
  TallestFieldRowTracker(ValueNotifier<double>? Function() tallest)
    : _tallest = tallest;

  /// The `HeightReporter.onHeightChanged` callback for [row].
  ValueChanged<double?> reporterFor(Object row) => (height) {
    switch (height) {
      case null:
        _heights.remove(row);
      case final height:
        _heights[row] = height;
    }
    _writeAfterLayout();
  };

  void _writeAfterLayout() {
    if (_isWriteScheduled || _tallest() == null) return;
    _isWriteScheduled = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        _isWriteScheduled = false;
        _tallest()?.value = _heights.values.fold(0, math.max);
      })
      ..ensureVisualUpdate();
  }
}
