import 'dart:math';
import 'dart:ui';

import 'ink.dart';

/// The toy: a shuttlecock for đá cầu, feathers up.
void paintToy(Pen pen) {
  List<Offset> turned(List<Offset> points, double angle) => [
    for (final p in points)
      Offset(p.dx * cos(angle) - p.dy * sin(angle), p.dx * sin(angle) + p.dy * cos(angle)),
  ];
  final feather = [
    ...curve(const Offset(0, -3), const Offset(-14, -18), const Offset(0, -31), 8),
    ...curve(const Offset(0, -31), const Offset(14, -18), const Offset(0, -3), 8),
  ];
  for (final (i, angle) in [-0.62, 0.62, 0.0].indexed) {
    pen.round(turned(feather, angle), seed: 600 + i, weight: 0.85);
    pen.line(turned(const [Offset(0, -8), Offset(0, -23)], angle), seed: 604 + i, weight: 0.55);
  }
  pen.flat([
    for (var i = 0; i < 20; i++) Offset(cos(i * pi / 10) * 9, sin(i * pi / 10) * 4.4 - 1),
  ], ink);
}
