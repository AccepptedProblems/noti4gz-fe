import 'dart:math';

import 'package:flutter/painting.dart';

import 'ink.dart';
import 'rig.dart';

/// What the cat longs for has a color. Everything else stays ink on paper.
const apple = Color(0xFFD8402F), appleDark = Color(0xFFB02D22);
const waterBlue = Color(0xFF9CCFDD), kibble = Color(0xFFB9804D);

List<Offset> ring(V3 c, double r, [int n = 30]) => [
  for (var i = 0; i < n; i++)
    View.project(c + V3(cos(i * 2 * pi / n) * r, 0, sin(i * 2 * pi / n) * r)),
];

const tableTop = 56.0, plateTop = tableTop + 6;

/// A small round table with three legs and a plate.
void paintTable(Pen pen) {
  pen.hatch(Rect.fromCenter(center: const Offset(12, 4), width: 124, height: 40), seed: 900);
  for (final (i, a) in [-1.75, 0.55, 2.55].indexed) {
    final foot = V3(cos(a) * 40, 0, sin(a) * 34), top = V3(cos(a) * 28, tableTop - 4, sin(a) * 24);
    final f = View.project(foot), t = View.project(top);
    pen.sides([
      t + const Offset(-4, 0),
      t + const Offset(4, 0),
      f + const Offset(3, 0),
      f + const Offset(-3, 0),
    ], seed: 905 + i * 5);
  }
  pen.round(
    hull([...ring(const V3(0, tableTop), 58), ...ring(const V3(0, tableTop - 7), 58)]),
    seed: 925,
    weight: 1.1,
  );
  pen.loop(ring(const V3(0, tableTop), 58), seed: 926, weight: 0.7);
  for (final (i, z) in [-22.0, 24.0].indexed) {
    pen.line(
      [
        View.project(V3(-34.0 + i * 6, tableTop, z)),
        View.project(V3(-8.0 + i * 22, tableTop, z + 1)),
      ],
      seed: 930 + i,
      weight: 0.5,
    );
  }
}

void paintPlate(Pen pen) {
  pen.round(
    hull([...ring(const V3(0, tableTop + 1), 22), ...ring(const V3(0, plateTop), 37)]),
    seed: 940,
  );
  pen.loop(ring(const V3(0, plateTop - 1), 26), seed: 942, weight: 0.6);
}

/// Where the middle of the apple is, over the foot of the table.
final appleSeat = View.project(const V3(0, plateTop)) - const Offset(0, 21);
const appleRadius = 26.0;

/// Around its middle, with how many notices are unread.
void paintApple(Pen pen, String count) {
  double off(double t, double at) => atan2(sin(t - at), cos(t - at)).abs();
  Offset skin(double t, [double k = 1]) {
    final top = exp(-pow(off(t, 0), 2) / 0.13), low = exp(-pow(off(t, pi), 2) / 0.08);
    final r = appleRadius * k * (1 - 0.24 * top - 0.08 * low);
    return Offset(sin(t) * r * 1.07 * (1 + 0.05 * cos(t)), -cos(t) * r * 0.95);
  }

  final body = [for (var i = 0; i < 44; i++) skin(i * pi / 22)];
  pen.flat(body, apple);
  // Its shaded side.
  pen.flat([
    for (var i = 0; i <= 16; i++) skin(1.2 + i * 0.13),
    for (var i = 16; i >= 0; i--) skin(1.2 + i * 0.13, 0.86 + 0.14 * (i / 8 - 1).abs()),
  ], appleDark);
  pen.loop(body, seed: 950, weight: 1.05);
  pen.line(
    [const Offset(-17, -9), const Offset(-14.5, -14.5), const Offset(-9.5, -17.5)],
    seed: 953,
    weight: 0.1,
  );
  pen.canvas.drawOval(
    Rect.fromCenter(center: const Offset(-14, -12), width: 5, height: 7),
    Paint()..color = paper,
  );
  pen.line(
    curve(const Offset(0, -18), const Offset(0, -27), const Offset(4, -33), 6),
    seed: 955,
    weight: 1.5,
  );
  final leaf = [
    ...curve(const Offset(3, -27), const Offset(10, -39), const Offset(23, -33), 7),
    ...curve(const Offset(23, -33), const Offset(15, -22), const Offset(3, -27), 7),
  ];
  pen.round(leaf, seed: 957, weight: 0.8);
  pen.line([const Offset(6, -28), const Offset(17, -32)], seed: 959, weight: 0.5);
  final size = count.length > 2 ? 17.0 : 22.0;
  paintWord(pen.canvas, count, const Offset(0, 2.5), size: size, color: const Color(0xFFFFFFFF));
}

const bowlTop = 15.0;

/// A bowl with [full], from 0 to 1, of water or of kibble.
void paintBowl(Pen pen, {required bool wet, required double full, double clock = 0}) {
  pen.hatch(
    Rect.fromCenter(center: const Offset(7, 3), width: 70, height: 24),
    seed: wet ? 1000 : 1040,
  );
  pen.round(
    hull([...ring(const V3(0, 0), 29), ...ring(const V3(0, bowlTop), 25)]),
    seed: wet ? 1010 : 1050,
    weight: 1.1,
  );
  const mouth = V3(0, bowlTop);
  pen.round(ring(mouth, 25), seed: 1012, weight: 0.9);
  if (full > 0.02) {
    final level = ring(const V3(0, bowlTop - 2.5), 14 + 8 * full);
    if (wet) {
      pen.round(level, seed: 1014, weight: 0.5, fill: waterBlue);
      final r = 5 + 3 * sin(clock * 3);
      pen.loop(ring(V3(-3, bowlTop - 2.5, 1), r * (0.6 + 0.4 * full)), seed: 1016, weight: 0.4);
    } else {
      final count = (26 * full).ceil();
      final heap = [for (var i = 0; i < count; i++) (i * 2.399, sqrt((i + 0.5) / 26) * 20)]
        ..sort((a, b) => (sin(a.$1) * a.$2).compareTo(sin(b.$1) * b.$2));
      for (final (a, r) in heap) {
        final at = View.project(V3(cos(a) * r, bowlTop - 1 + (1 - r / 20) * 9 * full, sin(a) * r));
        paintKibble(pen.canvas, at);
      }
    }
  }
  final badge = View.project(const V3(0, 6, 28));
  if (wet) {
    paintDrop(pen, badge + const Offset(0, 1), 5);
  } else {
    paintFish(pen, badge, 7);
  }
}

void paintKibble(Canvas canvas, Offset at) {
  canvas.drawOval(Rect.fromCenter(center: at, width: 8.4, height: 7), Paint()..color = ink);
  canvas.drawOval(
    Rect.fromCenter(center: at - const Offset(0.4, 0.5), width: 6.2, height: 4.8),
    Paint()..color = kibble,
  );
}

List<Offset> dropShape(Offset at, double r) => [
  at + Offset(0, -r * 1.7),
  for (var i = 0; i <= 14; i++) at + Offset.fromDirection(-0.45 + i / 14 * (pi + 0.9), r),
];
void paintDrop(Pen pen, Offset at, double r) =>
    pen.round(dropShape(at, r), seed: 1090, weight: 0.65, fill: waterBlue);

void paintFish(Pen pen, Offset at, double r) {
  pen.round(
    [
      ...curve(at + Offset(-r, 0), at + Offset(0, -r * 1.1), at + Offset(r * 0.8, 0), 7),
      at + Offset(r * 1.5, -r * 0.55),
      at + Offset(r * 1.5, r * 0.55),
      ...curve(at + Offset(r * 0.8, 0), at + Offset(0, r * 1.1), at + Offset(-r, 0), 7),
    ],
    seed: 1095,
    weight: 0.65,
    fill: kibble,
  );
}

/// The bag of kibble around its bottom middle, 70 high.
void paintBag(Pen pen) {
  pen.sides(const [Offset(21, -54), Offset(29, -48), Offset(29, -3), Offset(21, 2)], seed: 1100);
  pen.sides(
    const [Offset(-23, -54), Offset(21, -54), Offset(23, 2), Offset(-25, 2)],
    seed: 1105,
    weight: 1.1,
  );
  pen.sides(const [
    Offset(-23, -66),
    Offset(21, -66),
    Offset(21, -54),
    Offset(-23, -54),
  ], seed: 1110);
  pen.line(const [Offset(-20, -60), Offset(18, -60)], seed: 1115, weight: 0.5);
  pen.round(
    [for (var i = 0; i < 24; i++) Offset(cos(i * pi / 12) * 15 - 1, sin(i * pi / 12) * 15 - 29)],
    seed: 1118,
    weight: 0.7,
    fill: ink,
  );
  pen.flat([
    ...curve(const Offset(-10, -29), const Offset(-2, -38), const Offset(5, -29), 7),
    const Offset(10, -33),
    const Offset(10, -25),
    ...curve(const Offset(5, -29), const Offset(-2, -20), const Offset(-10, -29), 7),
  ], paper);
  paintWord(pen.canvas, 'HẠT', const Offset(-1, -6.5), size: 9);
}

void paintStream(Pen pen, Offset spout, double length, double clock) {
  double sway(double y) => sin(y * 0.2 - clock * 16) * 1.1;
  final left = [for (var y = 0.0; y <= length; y += 5) spout + Offset(-4 + sway(y), y)];
  final right = [for (var y = 0.0; y <= length; y += 5) spout + Offset(4 + sway(y + 4), y)];
  if (left.length < 2) return;
  pen.flat([...left, ...right.reversed], waterBlue);
  pen.line(left, seed: 1180, weight: 0.5, waver: 0.3);
  pen.line(right, seed: 1181, weight: 0.5, waver: 0.3);
  for (var i = 0; i < 4; i++) {
    final k = (clock * 2.6 + i * 0.25) % 1, side = i.isEven ? 1 : -1;
    pen.canvas.drawCircle(
      spout + Offset(side * (5 + k * 13), length - 12 * sin(k * pi)),
      1.8,
      Paint()..color = ink,
    );
  }
}

void paintHeart(Pen pen, Offset at, double r) {
  pen.round(
    [
      for (var i = 0; i < 26; i++)
        () {
          final t = i * pi / 13;
          return at +
              Offset(
                pow(sin(t), 3) * r,
                -(13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t)) / 16 * r,
              );
        }(),
    ],
    seed: 1190,
    weight: 0.7,
    fill: const Color(0xFFEE9C98),
  );
}

/// A bold word with its middle at [at].
void paintWord(Canvas canvas, String word, Offset at, {required double size, Color color = ink}) {
  final painter = TextPainter(
    text: TextSpan(
      text: word,
      style: TextStyle(
        fontFamily: 'Roboto',
        fontSize: size,
        fontWeight: FontWeight.w700,
        height: 1,
        color: color,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  painter.paint(canvas, at - painter.size.center(Offset.zero));
  painter.dispose();
}
