
// Adapted from Wonderous (c) 2022 gskinner.com, MIT.
// See docs/design/ui_system.md for the license notice.

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

class BlendMask extends SingleChildRenderObjectWidget {
  const BlendMask({
    super.key,
    required this.blendModes,
    this.opacity = 1,
    required Widget super.child,
  }) : assert(opacity >= 0 && opacity <= 1);

  final List<BlendMode> blendModes;
  final double opacity;

  @override
  RenderBlendMask createRenderObject(BuildContext context) =>
      RenderBlendMask(blendModes, opacity);

  @override
  void updateRenderObject(BuildContext context, RenderBlendMask renderObject) {
    renderObject.updateConfiguration(blendModes, opacity);
  }
}

class RenderBlendMask extends RenderProxyBox {
  RenderBlendMask(List<BlendMode> blendModes, double opacity)
    : _blendModes = List.unmodifiable(blendModes),
      _opacity = opacity;

  List<BlendMode> _blendModes;
  double _opacity;

  void updateConfiguration(List<BlendMode> blendModes, double opacity) {
    if (listEquals(_blendModes, blendModes) && _opacity == opacity) return;
    _blendModes = List.unmodifiable(blendModes);
    _opacity = opacity;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final content = child;
    if (content == null) return;
    // Widget con có lớp compositing có thể đổi canvas ghi lệnh vẽ.
    if (_blendModes.isEmpty || content.needsCompositing) {
      super.paint(context, offset);
      return;
    }

    context.setWillChangeHint();
    final canvas = context.canvas;
    final saveCount = canvas.getSaveCount();
    final alpha = (_opacity * 255).round();
    try {
      for (final blendMode in _blendModes) {
        canvas.saveLayer(
          offset & size,
          Paint()
            ..blendMode = blendMode
            ..color = Color.fromARGB(alpha, 255, 255, 255),
        );
      }
      super.paint(context, offset);
    } finally {
      while (canvas.getSaveCount() > saveCount) {
        canvas.restore();
      }
    }
  }
}
