import 'dart:math';

import 'package:flutter/rendering.dart';

/// The app is drawn with black ink on ivory paper. Only the cat and people's
/// pictures have colors.
const ink = Color(0xFF1A1815);
const paper = Color(0xFFFBF5E6);

/// Draws lines the way a hand does: they waver, swell and thin out.
///
/// The same [seed] always gives the same line. A new [take] redraws every line
/// slightly differently, which makes a moving drawing look alive.
class Pen {
  const Pen(this.canvas, {this.width = 2, this.take = 0});

  final Canvas canvas;
  final double width;
  final int take;

  /// A line through [points].
  void line(List<Offset> points, {int seed = 0, double weight = 1, double waver = 1}) {
    final path = _walk(points, 5);
    if (path.length < 2) return;
    final random = seed * 31 + take * 977;
    final left = <Offset>[], right = <Offset>[];
    for (var i = 0; i < path.length; i++) {
      final ahead = path[min(i + 1, path.length - 1)] - path[max(i - 1, 0)];
      final along = ahead / max(ahead.distance, 1e-6);
      final normal = Offset(-along.dy, along.dx);
      final end = min(i, path.length - 1 - i);
      final thick = width * weight * (0.8 + 0.4 * wobble(random + 5, i * 0.21));
      final half = thick / 2 * (end == 0 ? 0.45 : (end == 1 ? 0.8 : 1));
      final middle = path[i] + normal * ((wobble(random, i * 0.27) - 0.5) * 1.7 * waver);
      left.add(middle + normal * half);
      right.add(middle - normal * half);
    }
    canvas.drawPath(Path()..addPolygon([...left, ...right.reversed], true), Paint()..color = ink);
  }

  /// A closed curve.
  void loop(List<Offset> points, {int seed = 0, double weight = 1}) =>
      line([...points, points[0], points[1 % points.length]], seed: seed, weight: weight);

  /// A shape with straight sides, each drawn on its own so the corners cross a
  /// little, filled with [fill].
  void sides(List<Offset> corners, {int seed = 0, double weight = 1, Color? fill = paper}) {
    if (fill != null) flat(corners, fill);
    for (var i = 0; i < corners.length; i++) {
      final a = corners[i], b = corners[(i + 1) % corners.length];
      final length = (b - a).distance;
      if (length < 1) continue;
      final over = (b - a) / length * min(1.5, length * 0.03);
      line([a - over, b + over], seed: seed + i, weight: weight);
    }
  }

  /// A curved shape, filled with [fill].
  void round(List<Offset> outline, {int seed = 0, double weight = 1, Color? fill = paper}) {
    if (fill != null) flat(outline, fill);
    loop(outline, seed: seed, weight: weight);
  }

  void flat(List<Offset> outline, Color color) =>
      canvas.drawPath(Path()..addPolygon(outline, true), Paint()..color = color);

  /// A shadow: slanted strokes inside [area].
  void hatch(Rect area, {int seed = 0, double gap = 7}) {
    final count = (area.width / gap).floor();
    for (var i = 1; i < count; i++) {
      final across = i / count * 2 - 1;
      final half = area.height / 2 * sqrt(max(0, 1 - across * across));
      if (half < 1.5) continue;
      final x = area.center.dx + across * area.width / 2;
      line(
        [
          Offset(x + half * 0.7, area.center.dy - half),
          Offset(x - half * 0.7, area.center.dy + half),
        ],
        seed: seed + i,
        weight: 0.55,
        waver: 0.5,
      );
    }
  }
}

/// Points along [points], at most [step] apart, corners included.
List<Offset> _walk(List<Offset> points, double step) {
  final out = <Offset>[if (points.isNotEmpty) points.first];
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1], b = points[i];
    final pieces = max(1, ((b - a).distance / step).ceil());
    // A curve comes as many short pieces; drop those too close to see.
    if ((b - out.last).distance < 0.8 && i < points.length - 1) continue;
    for (var k = 1; k <= pieces; k++) {
      out.add(Offset.lerp(a, b, k / pieces)!);
    }
  }
  return out;
}

/// Smooth noise between 0 and 1.
double wobble(int seed, double t) {
  final i = t.floor();
  final f = t - i;
  return _random(seed, i) + (_random(seed, i + 1) - _random(seed, i)) * f * f * (3 - 2 * f);
}

// Kept under 2^53 so the web gives the same numbers as phones.
double _random(int seed, int i) {
  final x = sin(seed * 12.9898 + i * 78.233) * 43758.5453;
  return x - x.floorToDouble();
}

/// Points on a curve through [a] and [b], pulled toward [via].
List<Offset> curve(Offset a, Offset via, Offset b, [int pieces = 12]) => [
  for (var i = 0; i <= pieces; i++)
    a * ((1 - i / pieces) * (1 - i / pieces)) +
        via * (2 * i / pieces * (1 - i / pieces)) +
        b * (i / pieces * (i / pieces)),
];
