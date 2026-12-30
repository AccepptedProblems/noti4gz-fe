import 'dart:math';
import 'dart:ui';

import '../models.dart';
import 'ink.dart';
import 'rig.dart';

/// The corner for training and cooking: weights, a pot and a pan. They always
/// stand together, placed from one spot on the floor, and span about -35 to 195
/// across.
abstract final class Props {
  static const potFoot = V3(2, 0, -104), panFoot = V3(18, 0, 34), dumbbellFoot = V3(104, 0, 40);

  /// The floor below the nearest plate of the barbell.
  static const barFoot = V3(164, 0, -38);

  /// Of the pot, with its lid.
  static const potRadius = 27.0;
  static const panRadius = 24.0;

  // The bar runs away from the viewer, to the left, so that a leap over it lands
  // clear of the pot either way.
  static const _turn = 0.576;
  static final _bar = V3(-cos(_turn), 0, -sin(_turn));

  /// The floor below the two ends of the barbell.
  static final barEnds = (barFoot + _bar * -16, barFoot + _bar * 134);

  static void paintPot(Pen pen) => _pot(pen, potFoot);

  /// With this much of the [egg] left, from 0 to 1.
  static void paintPan(Pen pen, {double egg = 1}) => _pan(pen, panFoot, egg);

  static void paintBarbell(Pen pen) {
    final bar = _bar, near = barFoot + const V3(0, 29), far = near + bar * 112;
    pen.hatch(
      Rect.fromCenter(center: View.project(barFoot + bar * 118), width: 60, height: 17),
      seed: 400,
    );
    pen.hatch(
      Rect.fromCenter(center: View.project(barFoot) + const Offset(12, 3), width: 66, height: 19),
      seed: 420,
    );
    _rod(pen, far, far + bar * 22, 2.4, 430);
    _plate(pen, far, bar, 29, 10, 434);
    _plate(pen, far - bar * 8, bar, 21, 7, 438);
    _rod(pen, near + bar * 14, far - bar * 9, 2.4, 442);
    _plate(pen, near + bar * 8, bar, 21, 7, 446);
    _plate(pen, near - bar * 3, bar, 29, 10, 450);
    _rod(pen, near - bar * 16, near - bar * 4, 2.4, 454);
  }

  /// On its side.
  static void paintDumbbell(Pen pen) {
    final at = dumbbellFoot + const V3(0, 9);
    final along = V3(cos(-0.35), 0, -sin(-0.35));
    pen.hatch(
      Rect.fromCenter(center: View.project(at - const V3(-4, 9)), width: 52, height: 10),
      seed: 460,
    );
    // The end that faces away first.
    _plate(pen, at - along * 20, along, 9.5, 9, 464);
    _rod(pen, at - along * 11, at + along * 11, 2.6, 468);
    _plate(pen, at + along * 20, along * -1, 9.5, 9, 472);
  }
}

void _rod(Pen pen, V3 from, V3 to, double r, int seed) {
  final a = View.project(from), b = View.project(to);
  final side = (b - a) / (b - a).distance;
  final normal = Offset(-side.dy, side.dx) * r;
  pen.flat([a + normal, b + normal, b - normal, a - normal], paper);
  pen.line([a + normal, b + normal], seed: seed);
  pen.line([a - normal, b - normal], seed: seed + 1);
}

void _plate(Pen pen, V3 middle, V3 axis, double r, double thick, int seed) {
  const up = V3(0, 1);
  final out = up.cross(axis).unit;
  List<Offset> disc(V3 c, double r) => [
    for (var i = 0; i < 30; i++)
      View.project(c + up * (cos(i * pi / 15) * r) + out * (sin(i * pi / 15) * r)),
  ];
  pen.round(hull([...disc(middle, r), ...disc(middle + axis * thick, r)]), seed: seed);
  pen.loop(disc(middle, r), seed: seed + 1, weight: 0.9);
  if (r > 15) pen.loop(disc(middle, r * 0.62), seed: seed + 2, weight: 0.6);
  pen.flat(disc(middle, r * 0.2), ink);
}

/// Where to touch for each activity, as seen at rest: around the weights, and
/// around the pot and the pan.
final Map<Activity, List<Offset>> propsOutlines = {
  Activity.training: hull([
    ..._disc(const Offset(164, -45), 32),
    ..._disc(const Offset(70, -80), 30),
    ..._disc(const Offset(104, 15), 28),
  ]),
  Activity.cooking: hull([
    ..._disc(const Offset(2, -82), 37),
    ..._disc(const Offset(18, 15), 30),
    ..._disc(const Offset(62, 27), 10),
  ]),
};

List<Offset> _disc(Offset middle, double r) => [
  for (var i = 0; i < 24; i++) middle + Offset.fromDirection(i * pi / 12, r),
];

List<Offset> _ring(V3 middle, double r) => [
  for (var i = 0; i < 30; i++)
    View.project(middle + V3(cos(i * pi / 15) * r, 0, sin(i * pi / 15) * r)),
];

void _pot(Pen pen, V3 foot) {
  V3 above(double y) => foot + V3(0, y);
  Offset on(double x, double y, [double z = 0]) => View.project(foot + V3(x, y, z));
  pen.hatch(Rect.fromCenter(center: on(12, 0), width: 66, height: 20), seed: 480);
  for (final (i, side) in [-1.0, 1.0].indexed) {
    pen.round(
      [
        ...curve(on(22 * side, 25), on(40 * side, 25), on(35 * side, 18), 6),
        ...curve(on(35 * side, 18), on(30 * side, 16), on(22 * side, 18), 6),
      ],
      seed: 482 + i,
      weight: 0.8,
    );
  }
  pen.round(hull([..._ring(above(2), 22), ..._ring(above(30), 25)]), seed: 486);
  // The lid, a little ajar.
  pen.round(
    hull([..._ring(above(30), 27), for (final p in _ring(above(37), 15)) p + const Offset(1, 0)]),
    seed: 488,
  );
  pen.round(hull([...ball(above(42), 4, 12)]), seed: 490, weight: 0.9);
  // Steam.
  for (final (i, x) in [-9.0, 12.0].indexed) {
    final from = on(x, 52 + i * 4);
    pen.line(
      [for (var k = 0; k <= 12; k++) from + Offset(sin(k * 0.75 + i) * 4, -k * 2.1)],
      seed: 492 + i,
      weight: 0.65,
    );
  }
}

/// A pan with a fried egg, eaten from the right.
void _pan(Pen pen, V3 foot, double egg) {
  Offset on(double x, double z, [double y = 5]) => View.project(foot + V3(x, y, z));
  pen.hatch(Rect.fromCenter(center: on(6, 5, 0), width: 56, height: 22), seed: 500);
  const handle = V3(0.86, 0, 0.5);
  final side = Offset(-handle.z, handle.x) * 3;
  Offset grip(double along, double s) =>
      on(handle.x * along + side.dx * s, handle.z * along + side.dy * s, 7);
  pen.round([
    grip(20, 1),
    ...curve(grip(48, 1.2), grip(55, 0), grip(48, -1.2), 6),
    grip(20, -1),
  ], seed: 505);
  pen.round(
    hull([..._ring(foot, 20), ..._ring(foot + const V3(0, 7), Props.panRadius)]),
    seed: 508,
  );
  pen.loop(_ring(foot + const V3(0, 6), 20), seed: 510, weight: 0.65);
  if (egg <= 0) return;
  // Where the bites have got to, with the marks of small teeth.
  final edge = egg >= 1 ? 99.0 : -14 + 27 * egg;
  Offset white(int i) {
    final r = 11.5 + 3 * sin(i * 0.79 + 1), z = sin(i * pi / 12) * r;
    return on(min(cos(i * pi / 12) * r - 1, edge + 2.4 * sin(z * 0.9).abs()), z, 6);
  }

  pen.loop([for (var i = 0; i < 24; i++) white(i)], seed: 512, weight: 0.7);
  if (edge > 1) pen.flat(_ring(foot + const V3(-1, 8), 5), ink);
}
