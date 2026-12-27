import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

/// Lays a message over the bottom of the document and tells the document how
/// tall the message is, so its end can scroll above the message.
class DocumentWithMessage extends StatefulWidget {
  /// The message. It takes no height while nothing is shown.
  final Widget message;

  /// Builds the document for the height the message has now.
  final Widget Function(double messageHeight) documentBuilder;

  /// Creates the area.
  const DocumentWithMessage({
    super.key,
    required this.message,
    required this.documentBuilder,
  });

  @override
  State<DocumentWithMessage> createState() => _DocumentWithMessageState();
}

class _DocumentWithMessageState extends State<DocumentWithMessage> {
  double _messageHeight = 0;

  void _measured(double height) {
    if (mounted) setState(() => _messageHeight = height);
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: widget.documentBuilder(_messageHeight)),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: _HeightReporter(onChanged: _measured, child: widget.message),
      ),
    ],
  );
}

class _HeightReporter extends SingleChildRenderObjectWidget {
  final ValueChanged<double> onChanged;

  const _HeightReporter({required this.onChanged, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeightReporter(onChanged);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderHeightReporter renderObject,
  ) => renderObject.onChanged = onChanged;
}

class _RenderHeightReporter extends RenderProxyBox {
  ValueChanged<double> onChanged;
  double _reported = 0;

  _RenderHeightReporter(this.onChanged);

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _reported) return;
    _reported = height;
    SchedulerBinding.instance.addPostFrameCallback((_) => onChanged(height));
  }
}
