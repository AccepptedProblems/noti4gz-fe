import 'dart:math';

import 'package:flutter/painting.dart';

import 'ink.dart';
import 'rig.dart';
import 'things.dart';

/// The second shade of the paper: walls and rugs step back behind the rest.
const shade = Color(0xFFF1E6CC), grain = Color(0xFFE9DDC2), daylight = Color(0xFFFFFDF7);

List<Offset> oval(Offset c, double a, double b, [int n = 40]) => [
  for (var i = 0; i < n; i++) c + Offset(cos(i * 2 * pi / n) * a, sin(i * 2 * pi / n) * b),
];

Paint _brush(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

List<Offset> _box(double l, double t, double r, double b) => [
  Offset(l, t),
  Offset(r, t),
  Offset(r, b),
  Offset(l, b),
];

/// Wall, skirting board and floorboards, in screen units.
void paintShell(Canvas canvas, Size size, double wall, double s) {
  final pen = Pen(canvas, width: 1.9);
  pen.flat(_box(0, 0, size.width, size.height), paper);
  pen.flat(_box(0, 0, size.width, wall), shade);
  var row = 0;
  for (var y = wall + 34 * s; y < size.height + 20; y += 34 * s, row++) {
    canvas.drawPath(
      Path()..addPolygon([Offset(0, y), Offset(size.width, y)], false),
      _brush(grain, 1.6),
    );
    for (var x = (row * 137 % 260) * s; x < size.width; x += 260 * s) {
      canvas.drawPath(
        Path()..addPolygon([Offset(x, y - 34 * s), Offset(x, y)], false),
        _brush(grain, 1.6),
      );
    }
  }
  pen.flat(_box(0, wall - 10 * s, size.width, wall), paper);
  pen.line(
    [Offset(-4, wall - 10 * s), Offset(size.width + 4, wall - 10 * s)],
    seed: 1300,
    weight: 0.6,
  );
  pen.line([Offset(-4, wall), Offset(size.width + 4, wall)], seed: 1301, weight: 1.1);
}

bool isNight(double hour) => hour < 6 || hour >= 18;

/// A window [w] by [h] around the origin, with the sky of that [hour].
void paintWindow(Pen pen, double w, double h, double hour) {
  final c = pen.canvas, l = -w / 2, t = -h / 2, r = w / 2, b = h / 2;
  final night = isNight(hour);
  pen.flat(_box(l, t, r, b), night ? ink : daylight);
  c.save();
  c.clipPath(Path()..addPolygon(_box(l, t, r, b), true));
  if (night) {
    c.drawCircle(Offset(w * 0.2, -h * 0.16), h * 0.15, Paint()..color = paper);
    c.drawCircle(Offset(w * 0.2 + h * 0.08, -h * 0.2), h * 0.13, Paint()..color = ink);
    for (final (x, y) in const [
      (-0.3, -0.3),
      (-0.14, 0.1),
      (-0.36, 0.22),
      (0.06, -0.34),
      (0.33, 0.2),
      (0.12, 0.26),
    ]) {
      c.drawCircle(Offset(x * w, y * h), 1.7, Paint()..color = paper);
    }
  } else {
    final k = (hour - 6) / 12,
        at = Offset(l + w * (0.14 + 0.72 * k), h * 0.16 - sin(k * pi) * h * 0.38);
    pen.loop(oval(at, h * 0.11, h * 0.11, 24), seed: 1310, weight: 0.8);
    for (var i = 0; i < 8; i++) {
      pen.line(
        [
          at + Offset.fromDirection(i * pi / 4 + 0.2, h * 0.16),
          at + Offset.fromDirection(i * pi / 4 + 0.2, h * 0.22),
        ],
        seed: 1312 + i,
        weight: 0.7,
      );
    }
  }
  // Hills, as gentle in a tall window as in a wide one.
  final rise = min(h, w * 0.6);
  final hills = [
    for (var i = 0; i <= 20; i++)
      Offset(l + w * i / 20, b - rise * (0.17 + 0.09 * sin(i * 0.62 + 0.8))),
  ];
  pen.flat([...hills, Offset(r, b), Offset(l, b)], night ? const Color(0xFF3A362F) : shade);
  if (!night) pen.line(hills, seed: 1322, weight: 0.6);
  c.restore();
  for (final (a, z) in [
    (Offset(0, t), Offset(0, b)),
    (Offset(l, -h * 0.08), Offset(r, -h * 0.08)),
  ]) {
    c.drawPath(Path()..addPolygon([a, z], false), _brush(ink, 6.4));
    c.drawPath(Path()..addPolygon([a, z], false), _brush(paper, 3.2));
  }
  pen.sides(_box(l, t, r, b), seed: 1325, weight: 1.2, fill: null);
  pen.sides(_box(l - 12, b, r + 12, b + 8), seed: 1330);
  for (final side in [-1.0, 1.0]) {
    Offset at(double x, double y) => Offset(side * (w / 2 + x), y);
    pen.round([
      at(16, t - 8),
      at(-w * 0.17, t - 8),
      ...curve(at(-w * 0.17, t - 8), at(-w * 0.13, h * 0.02), at(3, h * 0.14), 8),
      ...curve(at(3, h * 0.14), at(-6, h * 0.3), at(-8, b + 13), 6),
      at(18, b + 13),
      ...curve(at(18, b + 13), at(17, h * 0.3), at(13, h * 0.14), 6),
    ], seed: 1340 + side.toInt());
    pen.line([at(3, h * 0.14), at(13, h * 0.14)], seed: 1344, weight: 1.6);
    pen.line(
      curve(at(-w * 0.08, t - 4), at(-w * 0.06, -h * 0.02), at(6, h * 0.12), 8),
      seed: 1346,
      weight: 0.5,
    );
    pen.line(curve(at(4, t - 4), at(6, -h * 0.1), at(10, h * 0.12), 8), seed: 1348, weight: 0.5);
    pen.line([at(5, h * 0.2), at(5, b + 8)], seed: 1350, weight: 0.5);
  }
  pen.line([Offset(l - 24, t - 9), Offset(r + 24, t - 9)], seed: 1352, weight: 1.7);
  for (final x in [l - 26, r + 26]) {
    c.drawCircle(Offset(x, t - 9), 3.6, Paint()..color = ink);
  }
}

/// The hours when the cat eats are marked in the color of its food.
void paintClock(Pen pen, double hour) {
  pen.round(oval(Offset.zero, 26, 26), seed: 1360, weight: 1.3, fill: daylight);
  for (var i = 0; i < 12; i++) {
    final a = i * pi / 6 - pi / 2;
    if (i == 8 || i == 0 || i == 6) {
      pen.canvas.drawCircle(Offset.fromDirection(a, 19), 4, Paint()..color = ink);
      pen.canvas.drawCircle(Offset.fromDirection(a, 19), 2.8, Paint()..color = kibble);
    } else {
      pen.canvas.drawCircle(Offset.fromDirection(a, 20), 1.1, Paint()..color = ink);
    }
  }
  pen.line(
    [Offset.zero, Offset.fromDirection(hour % 12 * pi / 6 - pi / 2, 10)],
    seed: 1365,
    weight: 1.7,
    waver: 0.2,
  );
  pen.line(
    [Offset.zero, Offset.fromDirection(hour % 1 * 2 * pi - pi / 2, 15)],
    seed: 1366,
    weight: 1,
    waver: 0.2,
  );
  pen.canvas.drawCircle(Offset.zero, 2, Paint()..color = ink);
}

void paintPicture(Pen pen) {
  pen.line(const [Offset(-12, -30), Offset(0, -42), Offset(12, -30)], seed: 1370, weight: 0.5);
  pen.sides(_box(-22, -30, 22, 26), seed: 1372, weight: 1.2, fill: daylight);
  pen.flat(oval(const Offset(0, 6), 8.5, 7), ink);
  for (final (x, y) in const [(-10.0, -4.0), (-4.0, -10.0), (4.0, -10.0), (10.0, -4.0)]) {
    pen.flat(oval(Offset(x, y), 3, 4), ink);
  }
}

/// A low bookcase against the wall.
void paintShelf(Pen pen) {
  pen.hatch(Rect.fromCenter(center: const Offset(10, 4), width: 210, height: 12), seed: 1380);
  pen.sides(_box(-95, -50, 95, -38), seed: 1384);
  pen.sides(_box(-95, -38, 95, 0), seed: 1388, weight: 1.1);
  pen.line(const [Offset(-22, -38), Offset(-22, 0)], seed: 1392, weight: 0.8);
  pen.line(const [Offset(44, -38), Offset(44, 0)], seed: 1393, weight: 0.8);
  var x = -90.0;
  for (var i = 0; i < 19; i++) {
    final wide = 5.0 + i * 7 % 5, tall = 24.0 + i * 5 % 9;
    if (x < -22 && x + wide > -25) x = -18;
    if (x < 44 && x + wide > 41) break;
    pen.sides(
      _box(x, -2 - tall, x + wide, -2),
      seed: 1400 + i * 4,
      weight: 0.6,
      fill: i % 4 == 1 ? ink : paper,
    );
    x += wide + 0.6;
  }
  pen.round(oval(const Offset(69, -16), 13, 13, 24), seed: 1480, weight: 0.8);
  pen.line(
    curve(const Offset(59, -22), const Offset(70, -8), const Offset(81, -19), 6),
    seed: 1482,
    weight: 0.5,
  );
  pen.line(
    curve(const Offset(62, -9), const Offset(66, -24), const Offset(77, -26), 6),
    seed: 1483,
    weight: 0.5,
  );
  // On top: a cactus and a cup.
  pen.round([
    ...curve(const Offset(-72, -52), const Offset(-76, -78), const Offset(-65, -79), 6),
    ...curve(const Offset(-65, -79), const Offset(-54, -78), const Offset(-58, -52), 6),
  ], seed: 1485);
  pen.line(const [Offset(-65, -74), Offset(-65, -58)], seed: 1487, weight: 0.5);
  pen.sides(const [
    Offset(-76, -58),
    Offset(-54, -58),
    Offset(-57, -44),
    Offset(-73, -44),
  ], seed: 1488);
  pen.sides(_box(62, -58, 78, -44), seed: 1492);
  pen.line(
    curve(const Offset(78, -55), const Offset(87, -52), const Offset(78, -47), 6),
    seed: 1496,
    weight: 0.8,
  );
}

void paintChair(Pen pen) {
  pen.hatch(Rect.fromCenter(center: const Offset(12, 3), width: 156, height: 20), seed: 1500);
  for (final x in [-52.0, 48.0]) {
    pen.sides(_box(x, -8, x + 6, 3), seed: 1505, fill: ink);
  }
  pen.round(
    [
      const Offset(-48, -20),
      ...curve(const Offset(-48, -84), const Offset(-48, -112), const Offset(-24, -112), 7),
      ...curve(const Offset(24, -112), const Offset(48, -112), const Offset(48, -84), 7),
      const Offset(48, -20),
    ],
    seed: 1510,
    weight: 1.1,
  );
  for (final (x, y) in const [(-17.0, -88.0), (17.0, -88.0), (0.0, -72.0)]) {
    pen.canvas.drawCircle(Offset(x, y), 2.2, Paint()..color = ink);
  }
  pen.sides(_box(-44, -26, 44, -5), seed: 1515);
  pen.round([
    ...curve(const Offset(-44, -36), const Offset(-44, -48), const Offset(-32, -48), 5),
    ...curve(const Offset(32, -48), const Offset(44, -48), const Offset(44, -36), 5),
    ...curve(const Offset(44, -32), const Offset(44, -25), const Offset(34, -25), 5),
    ...curve(const Offset(-34, -25), const Offset(-44, -25), const Offset(-44, -32), 5),
  ], seed: 1520);
  for (final side in [-1.0, 1.0]) {
    pen.round(
      [
        Offset(side * 40, -5),
        ...curve(Offset(side * 40, -50), Offset(side * 40, -66), Offset(side * 53, -66), 6),
        ...curve(Offset(side * 53, -66), Offset(side * 68, -66), Offset(side * 67, -50), 6),
        Offset(side * 64, -5),
      ],
      seed: 1525 + side.toInt(),
      weight: 1.1,
    );
  }
  // A throw pillow.
  pen.round(
    [
      ...curve(const Offset(2, -42), const Offset(8, -62), const Offset(4, -78), 6),
      ...curve(const Offset(4, -78), const Offset(20, -72), const Offset(36, -76), 6),
      ...curve(const Offset(36, -76), const Offset(33, -58), const Offset(37, -42), 6),
      ...curve(const Offset(37, -42), const Offset(20, -47), const Offset(2, -42), 6),
    ],
    seed: 1530,
    fill: ink,
  );
}

void paintLamp(Pen pen, bool lit) {
  pen.hatch(Rect.fromCenter(center: const Offset(7, 2), width: 50, height: 11), seed: 1540);
  pen.round(oval(Offset.zero, 17, 7, 24), seed: 1542, fill: ink);
  pen.line(const [Offset(0, -2), Offset(0, -112)], seed: 1544, weight: 1.6, waver: 0.4);
  pen.sides(
    const [Offset(-15, -146), Offset(15, -146), Offset(27, -110), Offset(-27, -110)],
    seed: 1546,
    weight: 1.1,
    fill: lit ? daylight : paper,
  );
  if (!lit) return;
  for (final (i, x) in [-24.0, -9.0, 9.0, 24.0].indexed) {
    pen.line([Offset(x, -102), Offset(x * 1.45, -84)], seed: 1550 + i, weight: 0.8);
  }
}

void paintPlant(Pen pen) {
  pen.hatch(Rect.fromCenter(center: const Offset(10, 2), width: 66, height: 15), seed: 1560);
  for (final (i, (a, r)) in const [
    (-2.65, 62.0),
    (-0.5, 62.0),
    (-2.2, 82.0),
    (-0.95, 82.0),
    (-1.82, 98.0),
    (-1.3, 98.0),
  ].indexed) {
    const root = Offset(0, -36);
    final tip = root + Offset.fromDirection(a, r),
        mid = root + Offset.fromDirection(a, r * 0.55) - const Offset(0, 9);
    final side = Offset.fromDirection(a + pi / 2, r * 0.27);
    pen.round(
      [...curve(root, mid + side, tip, 9), ...curve(tip, mid - side, root, 9)],
      seed: 1565 + i,
      weight: 0.9,
    );
    pen.line(curve(root, mid, Offset.lerp(root, tip, 0.88)!, 8), seed: 1575 + i, weight: 0.5);
  }
  pen.sides(
    const [Offset(-21, -34), Offset(21, -34), Offset(16, 2), Offset(-16, 2)],
    seed: 1580,
    weight: 1.1,
  );
  pen.sides(_box(-24, -42, 24, -33), seed: 1585);
}

/// Flat things on the floor.
void paintRug(Pen pen, double a) {
  final b = a * sin(View.slant);
  pen.round(oval(Offset.zero, a, b, 60), seed: 1590, weight: 0.8, fill: shade);
  pen.loop(oval(Offset.zero, a - 12, b - 8, 60), seed: 1592, weight: 0.45);
}

/// A round bed with a soft rim.
void paintCushion(Pen pen) {
  const c = Offset(2, 5);
  pen.hatch(Rect.fromCenter(center: c + const Offset(12, 8), width: 142, height: 46), seed: 1598);
  pen.round(
    hull([...oval(c + const Offset(0, 3), 64, 31), ...oval(c - const Offset(0, 7), 61, 30)]),
    seed: 1600,
    weight: 1.1,
  );
  final hollow = c - const Offset(0, 7);
  pen.round(oval(hollow, 47, 20), seed: 1602, weight: 0.8, fill: shade);
  // Tufts all around the rim.
  for (var i = 0; i < 14; i++) {
    final way = Offset(cos(i * pi / 7 + 0.2), sin(i * pi / 7 + 0.2));
    pen.line(
      [hollow + Offset(way.dx * 51, way.dy * 22.5), hollow + Offset(way.dx * 58, way.dy * 27)],
      seed: 1604 + i,
      weight: 0.6,
    );
  }
}

void paintBowlMat(Pen pen) {
  pen.round(
    [
      for (var i = 0; i < 60; i++)
        () {
          final c = cos(i * pi / 30), s = sin(i * pi / 30);
          return Offset(c.sign * pow(c.abs(), 0.45) * 78, s.sign * pow(s.abs(), 0.45) * 25);
        }(),
    ],
    seed: 1610,
    weight: 0.7,
    fill: shade,
  );
}

/// How high the top of the sink is.
const sinkTop = 94.0;

/// The tap was drawn for a unit 42 high; this is how much higher it stands now.
final _raised = Offset(0, View.project(const V3(0, sinkTop)).dy - View.project(const V3(0, 42)).dy);

/// Where water leaves the tap, over the foot of the sink, and where a bowl goes.
final spout = const Offset(2, -112) + _raised;
final underSpout = View.project(const V3(0, sinkTop - 3, -32));

/// Where the bag of kibble stands inside.
const bagInside = Offset(18, -5);

/// A kitchen unit with a basin on top, and a cupboard with the kibble below. The
/// [door] is shut at 0 and wide open at 1.
void paintSink(
  Pen pen, {
  double open = 0,
  double call = 0,
  double door = 0,
  double callDoor = 0,
  void Function(Pen)? inside,
}) {
  final c = pen.canvas;
  Offset at(double x, double y, double z) => View.project(V3(x, y, z));
  const t = sinkTop;
  pen.hatch(Rect.fromCenter(center: const Offset(12, 2), width: 124, height: 14), seed: 1150);
  pen.sides([at(-56, t, -66), at(56, t, -66), at(56, t, 0), at(-56, t, 0)], seed: 1152);
  pen.sides([at(-56, t, 0), at(56, t, 0), at(56, 0, 0), at(-56, 0, 0)], seed: 1156, weight: 1.1);
  // Drawers on the left.
  for (final (i, y) in [5.0, 33.0, 61.0].indexed) {
    pen.sides(
      [at(-51, y + 24, 0), at(-18, y + 24, 0), at(-18, y, 0), at(-51, y, 0)],
      seed: 1400 + i * 5,
      weight: 0.7,
    );
    c.drawCircle(at(-34.5, y + 12, 0), 2.2, Paint()..color = ink);
  }
  // The cupboard.
  const hinge = 52.0, wide = 65.0, low = 4.0, high = 88.0;
  if (door > 0.01) {
    pen.sides(
      [at(hinge - wide, high, 0), at(hinge, high, 0), at(hinge, low, 0), at(hinge - wide, low, 0)],
      seed: 1420,
      weight: 0.8,
      fill: ink,
    );
    if (inside != null) {
      c.save();
      c.translate(bagInside.dx, bagInside.dy);
      inside(pen);
      c.restore();
    }
  }
  final turn = door * 2.1;
  Offset leaf(double along, double y) =>
      at(hinge - wide * along * cos(turn), y, wide * along * sin(turn));
  pen.sides([leaf(1, high), leaf(0, high), leaf(0, low), leaf(1, low)], seed: 1430, weight: 0.9);
  if (door < 0.5 || turn > 1.8) {
    pen.sides(
      [leaf(0.86, high - 9), leaf(0.14, high - 9), leaf(0.14, low + 9), leaf(0.86, low + 9)],
      seed: 1436,
      weight: 0.5,
      fill: null,
    );
  }
  final knob = leaf(0.93, 48);
  if (callDoor > 0.05 && door < 0.5) {
    pen.round(oval(knob, 8.5 * callDoor, 8.5 * callDoor), seed: 1442, weight: 1.2);
  }
  c.drawCircle(knob, 2.6 + 1.4 * callDoor, Paint()..color = ink);

  pen.round(oval(at(4, t, -32), 42, 15.5), seed: 1162, weight: 0.8 + call * 1.6, fill: shade);
  final up = _raised;
  final tube = [
    at(-47, t, -46),
    const Offset(-47, -112) + up,
    ...curve(
      const Offset(-47, -112) + up,
      const Offset(-46, -136) + up,
      const Offset(-22, -136) + up,
      8,
    ),
    ...curve(const Offset(-22, -136) + up, const Offset(2, -136) + up, spout, 8),
  ];
  c.drawPath(Path()..addPolygon(tube, false), _brush(ink, 11));
  c.drawPath(Path()..addPolygon(tube, false), _brush(paper, 7.2));
  final grip = at(-30, t, -56), span = 9 * cos(open * 1.2) + 2;
  pen.line([grip, grip - const Offset(0, 9)], seed: 1170, weight: 1.4);
  pen.flat(oval(grip - const Offset(0, 11), span, 3.4, 18), ink);
}
