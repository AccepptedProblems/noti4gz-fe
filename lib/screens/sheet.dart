import 'package:flutter/widgets.dart';

import '../yard/ink.dart';

/// A sheet of paper with a hand-drawn edge. The same [seed] keeps the same edge.
class Sheet extends StatelessWidget {
  const Sheet({super.key, required this.child, this.seed = 0, this.width = 1.4});

  final Widget child;
  final int seed;
  final double width;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(foregroundPainter: _Edge(seed, width), child: child);
}

class _Edge extends CustomPainter {
  const _Edge(this.seed, this.width);

  final int seed;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final area = (Offset.zero & size).deflate(width / 2 + 1);
    Pen(canvas, width: width).sides(
      [area.topLeft, area.topRight, area.bottomRight, area.bottomLeft],
      seed: seed % 9973,
      fill: null,
    );
  }

  @override
  bool shouldRepaint(_Edge old) => old.seed != seed || old.width != width;
}
