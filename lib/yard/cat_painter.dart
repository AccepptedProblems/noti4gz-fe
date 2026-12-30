import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/rendering.dart';

import 'ink.dart';
import 'pose.dart';
import 'rig.dart';
import 'solid.dart';

/// The colors of the cat: pink skin with the darker blotches of a sphinx.
const _skin = Color(0xFFF7C9BD);
const _blotch = Color(0xFFC08E8B);
const _blush = Color(0xFFEE9C98);

/// The skin of a cat that has just burned itself.
const _hot = Color(0xFFF09488);

class _CatPen extends Pen {
  const _CatPen(super.canvas, {super.width, required this.skin});

  final Color skin;
}

/// Draws a sphinx standing at the origin. The skeleton lives in space: it is
/// turned to [yaw] (0 is right, a quarter turn faces the viewer) and then
/// projected, so every part keeps its shape from any side.
///
/// Which part hides which is settled point by point, by how near each one is.
/// Never by drawing whole parts in some order: they would swap places in a
/// single frame as the cat turns.
///
/// [headYaw] and [headPitch] turn the head on the neck. [line] is the
/// thickness of the pen. The lines drift as [take] goes on.
///
/// [heat] reddens the cat and makes it steam. With [dizziness], its eyes turn to
/// spirals and stars circle around its head as [clock] runs. Both go from 0 to 1.
void paintSphinx(
  Canvas canvas,
  Pose pose, {
  double yaw = 0,
  double headYaw = 0,
  double headPitch = 0,
  double earTwitch = 0,
  double heat = 0,
  double dizziness = 0,
  double clock = 0,
  double line = 1.7,
  double take = 0,
}) {
  final pen = _CatPen(canvas, width: line, skin: Color.lerp(_skin, _hot, min(1, heat * 1.4))!);
  final body = Frame.turned(const V3(0, 0), yaw);
  final head = Frame.turned(body.at(pose.head), yaw + headYaw, headPitch - pose.nod);
  final parts = <_Part>[
    _Torso(body, pose, take),
    _Tail(body, pose),
    for (final (foot, side) in [(pose.hindNear, 1.0), (pose.hindFar, -1.0)])
      _Leg(body, pose.hip, foot, side, take, hind: true),
    for (final (foot, side) in [(pose.foreNear, 1.0), (pose.foreFar, -1.0)])
      _Leg(body, pose.chest, foot, side, take, hind: false),
    _Head(head, lids: pose.lids, dizzy: dizziness > 0.3 ? clock : null, take: take),
    _Ear(head, -1, 0, take),
    _Ear(head, 1, earTwitch, take),
  ];

  final crown = View.project(body.at(pose.head)) - const Offset(0, 34);
  if (dizziness > 0) _stars(pen, crown, clock, dizziness, behind: true);
  // The outline around the whole cat, then the skin, all of one color. The skin
  // sits a little to the upper left, so the line grows heavier below, as if
  // pressed.
  for (final part in parts) {
    canvas.drawPath(part.path, _stroke(ink, pen.width * 2));
  }
  for (final part in parts) {
    canvas.drawPath(
      part.path.shift(Offset(-pen.width, -pen.width) * _press),
      Paint()..color = pen.skin,
    );
  }
  for (final part in parts) {
    _decorate(pen, part, parts);
  }
  final lines = Path();
  for (final part in parts) {
    _outline(lines, pen.width, part, parts);
  }
  canvas.drawPath(lines, Paint()..color = ink);
  if (dizziness > 0) _stars(pen, crown, clock, dizziness, behind: false);
  if (heat > 0.2) _steam(pen, crown, clock, heat);
}

const _press = 0.18;

/// Stars going round above the head.
void _stars(Pen pen, Offset middle, double clock, double size, {required bool behind}) {
  for (var i = 0; i < 4; i++) {
    final turn = clock * 4.5 + i * pi / 2;
    if ((sin(turn) < 0) != behind) continue;
    final at = middle + Offset(cos(turn) * 36, sin(turn) * 10);
    pen.round(
      [
        for (var k = 0; k < 10; k++)
          at +
              Offset.fromDirection(k * pi / 5 - pi / 2 + turn * 0.3, (k.isEven ? 7.5 : 3.4) * size),
      ],
      seed: 670 + i,
      weight: 0.6,
    );
  }
}

/// Wisps rising beside the ears.
void _steam(Pen pen, Offset crown, double clock, double heat) {
  for (final (i, x) in const [-34.0, 2.0, 36.0].indexed) {
    final rise = (clock * 0.9 + i * 0.37) % 1;
    final from = crown + Offset(x, -8 - rise * 16);
    final length = (6 + 10 * min(1, heat * 1.5) * (1 - rise)).round();
    pen.line(
      [
        for (var k = 0; k <= length; k++)
          from + Offset(sin(k * 0.75 + i + clock * 3) * 3.4, -k * 1.9),
      ],
      seed: 680 + i,
      weight: 0.7,
      waver: 0.4,
    );
  }
}

abstract class _Part {
  /// Together the shape of this part.
  List<Blob> get blobs;

  late final Path path = () {
    final path = Path();
    for (final blob in blobs) {
      path.addPolygon(blob.outline, true);
    }
    return path;
  }();
  late final Rect bounds = path.getBounds();

  /// What is on the skin. Drawn only where no other part is in front.
  void decorate(_CatPen pen);

  /// How near to the viewer the surface is at a point of the grid that all parts
  /// share. It falls off outside the outline, down to [_nowhere].
  double height(int i, int j) {
    final column = i - _firstColumn, row = j - _firstRow;
    if (column < 0 || row < 0 || column >= _columns || row >= _rows) return _nowhere;
    final at = row * _columns + column;
    if (!_heights[at].isNaN) return _heights[at];
    final x = i * _grid, y = j * _grid;
    var high = _nowhere;
    for (final blob in blobs) {
      if (!blob.isNear(x, y, _grid * 1.5)) continue;
      blob.probe(x, y);
      high = max(high, blob.front - 2 * max(0, blob.gap));
    }
    return _heights[at] = high;
  }

  late final int _firstColumn = (bounds.left / _grid).floor() - 1;
  late final int _firstRow = (bounds.top / _grid).floor() - 1;
  late final int _columns = (bounds.right / _grid).ceil() + 2 - _firstColumn;
  late final int _rows = (bounds.bottom / _grid).ceil() + 2 - _firstRow;
  late final _heights = Float64List(_columns * _rows)..fillRange(0, _columns * _rows, double.nan);
}

const _grid = 2.8, _nowhere = -200.0;

Paint _stroke(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// Adds the outline of [part] where it is in front of the others. The line thins
/// out to nothing where the part grows out of another one or goes behind it.
void _outline(Path lines, double width, _Part part, List<_Part> all) {
  // How far a part has to stand out for a full line.
  const relief = 5.0;
  final near = [
    for (final other in all)
      if (other != part && other.bounds.inflate(width * 2).overlaps(part.bounds)) other,
  ];
  for (final blob in part.blobs) {
    // From where to where the line shows at [p], 0 being the skin's edge and 1
    // the full width. It never lies on the skin of what hides it.
    (double, double) shown(Rim p) {
      final x = p.x + p.nx * width, y = p.y + p.ny * width;
      var from = 0.0, to = 1.0;
      void hide(Blob by, {required bool always}) {
        if (!by.isNear(p.x, p.y, 0) && !by.isNear(x, y, 0)) return;
        by.probe(x, y);
        final far = by.gap;
        by.probe(p.x, p.y);
        final close = by.gap;
        if (far >= 0 && close >= 0) return;
        final hidden = always ? 1.0 : smooth((by.front - p.z) / relief + 1);
        final edge = close * far < 0 ? close / (close - far) : 0.0;
        if (close < 0) from = max(from, hidden * (far < 0 ? 1 : edge));
        if (far < 0) to = min(to, 1 - hidden * (1 - edge));
      }

      for (final other in part.blobs) {
        if (other != blob) hide(other, always: true);
      }
      for (final other in near) {
        if (from >= to) break;

        for (final blob in other.blobs) {
          hide(blob, always: false);
        }
      }
      if (from < to) return (from, to);
      return ((from + to) / 2, (from + to) / 2);
    }

    final outer = <Offset>[], inner = <Offset>[];
    void add(Rim p, (double, double) shown) {
      final skin = -_press * width * (p.nx + p.ny);
      Offset at(double t) {
        final out = skin + (width - skin) * t;
        return Offset(p.x + p.nx * out, p.y + p.ny * out);
      }

      inner.add(at(shown.$1));
      outer.add(at(shown.$2));
    }

    // Looks closer where the line ends, so that it ends in the same place
    // wherever the points of the outline are.
    void between(Rim a, (double, double) atA, Rim b, (double, double) atB, int more) {
      if (more == 0 || max((atA.$1 - atB.$1).abs(), (atA.$2 - atB.$2).abs()) < 0.15) return;
      final middle = a.to(b, 0.5), here = shown(middle);
      between(a, atA, middle, here, more - 1);
      add(middle, here);
      between(middle, here, b, atB, more - 1);
    }

    final all = [for (final p in blob.rim) shown(p)];
    for (var i = 0; i < all.length; i++) {
      final next = (i + 1) % all.length;
      add(blob.rim[i], all[i]);
      between(blob.rim[i], all[i], blob.rim[next], all[next], 5);
    }
    lines.addPolygon([...outer, outer.first, inner.first, ...inner.reversed], true);
  }
}

/// Draws what is on the skin of [part], less what the others hide.
void _decorate(_CatPen pen, _Part part, List<_Part> all) {
  final canvas = pen.canvas;
  final hiding = <(_Part, Path?)>[];
  for (final other in all) {
    if (other == part || !other.bounds.overlaps(part.bounds)) continue;
    final (some, where) = _inFront(other, part);
    if (some) hiding.add((other, where));
  }
  if (hiding.isEmpty) {
    canvas.save();
  } else {
    canvas.saveLayer(part.bounds.inflate(1), Paint());
  }
  canvas.save();
  canvas.clipPath(part.path);
  part.decorate(pen);
  canvas.restore();
  for (final (other, where) in hiding) {
    canvas.save();
    if (where != null) canvas.clipPath(where);
    canvas.drawPath(other.path, Paint()..blendMode = BlendMode.dstOut);
    canvas.restore();
  }
  canvas.restore();
}

/// Whether [a] is in front of [b] anywhere they overlap, and where that is when
/// it is not everywhere.
(bool, Path?) _inFront(_Part a, _Part b) {
  final area = a.bounds.intersect(b.bounds);
  final left = (area.left / _grid).floor(), top = (area.top / _grid).floor();
  final columns = (area.right / _grid).ceil() - left, rows = (area.bottom / _grid).ceil() - top;
  double x(num i) => (left + i) * _grid;
  double y(num j) => (top + j) * _grid;
  var some = false, every = true;
  final ahead = [
    for (var j = 0; j <= rows; j++)
      [
        for (var i = 0; i <= columns; i++)
          () {
            final near = a.height(left + i, top + j);
            // Where [a] is not, it is behind, whatever is there.
            final by = near == _nowhere ? _nowhere : near - b.height(left + i, top + j);
            by > 0 ? some = true : every = false;
            return by;
          }(),
      ],
  ];
  if (!some || every) return (some, null);

  final where = Path();
  for (var j = 0; j < rows; j++) {
    for (var i = 0; i < columns; i++) {
      bool whole(int i) =>
          ahead[j][i] > 0 && ahead[j][i + 1] > 0 && ahead[j + 1][i] > 0 && ahead[j + 1][i + 1] > 0;
      if (whole(i)) {
        final from = i;
        while (i + 1 < columns && whole(i + 1)) {
          i++;
        }
        where.addRect(Rect.fromLTRB(x(from), y(j), x(i + 1), y(j + 1)));
        continue;
      }
      final corners = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)];
      final piece = <Offset>[];
      for (var k = 0; k < 4; k++) {
        final (ai, aj) = corners[k];
        final (bi, bj) = corners[(k + 1) % 4];
        final p = ahead[aj][ai], q = ahead[bj][bi];
        if (p > 0) piece.add(Offset(x(ai), y(aj)));
        if (p > 0 != q > 0) {
          final t = p / (p - q);
          piece.add(Offset(x(ai + (bi - ai) * t), y(aj + (bj - aj) * t)));
        }
      }
      if (piece.length > 2) where.addPolygon(piece, true);
    }
  }
  return (true, where);
}

/// A blotch lying on the skin at [point], which faces along [normal].
void _blot(Canvas canvas, V3 point, V3 normal, double radius, int seed) {
  final seen = smooth(View.facing(normal) / 0.25);
  if (seen == 0) return;
  final side = normal.cross(normal.y.abs() > 0.9 ? const V3(1, 0) : const V3(0, 1)).unit;
  final up = side.cross(normal);
  canvas.drawPath(
    Path()..addPolygon([
      for (var i = 0; i < 26; i++)
        () {
          final angle = i * pi / 13;
          // Two waves that meet where the outline closes.
          final r =
              seen *
              radius *
              (1 + 0.2 * sin(angle * 2 + seed) + 0.13 * sin(angle * 3 + seed * 2.3));
          return View.project(point + side * (cos(angle) * r * 1.2) + up * (sin(angle) * r));
        }(),
    ], true),
    Paint()..color = _blotch,
  );
}

/// A fold in the skin. Follows [points], each with the direction its skin
/// faces, and thins out where that turns away.
void _fold(_CatPen pen, List<(V3, V3)> points, {double weight = 0.7}) {
  final at = [for (final (point, _) in points) View.project(point)];
  final left = <Offset>[], right = <Offset>[];
  for (var i = 0; i < at.length; i++) {
    final along = at[min(i + 1, at.length - 1)] - at[max(i - 1, 0)];
    final normal = Offset(-along.dy, along.dx) / max(along.distance, 1e-6);
    final end = i == 0 || i == at.length - 1 ? 0.5 : 1.0;
    final seen = smooth((View.facing(points[i].$2) - 0.15) / 0.35);
    final half = normal * (pen.width * weight * end * seen / 2);
    left.add(at[i] + half);
    right.add(at[i] - half);
  }
  pen.canvas.drawPath(Path()..addPolygon([...left, ...right.reversed], true), Paint()..color = ink);
}

class _Torso extends _Part {
  _Torso(this._body, this._pose, double take) {
    final hip = _body.at(_pose.hip), chest = _body.at(_pose.chest);
    // The round belly every sphinx has.
    final belly = _body.at(V3.lerp(_pose.hip, _pose.chest, 0.48) + const V3(0, -2.5));
    final neck = _body.at(V3.lerp(_pose.chest, _pose.head, 0.7) + const V3(-2, 0));
    blobs = [
      Blob([Cone(hip, 14.5, belly, 16)], 1, take),
      Blob([Cone(belly, 16, chest, 13.5)], 1, take),
      Blob([Cone(chest, 12.5, neck, 9)], 1, take),
    ];
  }

  final Frame _body;
  final Pose _pose;
  @override
  late final List<Blob> blobs;

  @override
  void decorate(_CatPen pen) {
    for (final (i, (along, round, size)) in const [
      (0.05, 0.75, 9.0),
      (0.42, -0.35, 8.0),
      (0.62, 1.15, 5.0),
      (0.1, -1.2, 7.0),
      (0.95, -0.9, 6.0),
    ].indexed) {
      final (point, out) = _back(along, round);
      _blot(pen.canvas, point, out, size, i + 1);
    }
    // Rolls of skin over the shoulders, running around the spine.
    for (final along in [0.76, 0.95]) {
      _fold(pen, [for (var i = -8; i <= 8; i++) _back(along, i * 0.1)]);
    }
  }

  /// A point on the back: [along] from hip to chest, [round] from the spine.
  (V3, V3) _back(double along, double round) {
    final spine = (_pose.chest - _pose.hip).unit;
    const across = V3(0, 0, 1);
    final out = across.cross(spine) * cos(round) + across * sin(round);
    final at = V3.lerp(_pose.hip, _pose.chest, along) + out * 14 - spine * (round.abs() * 1.6);
    return (_body.at(at), _body.turn(out));
  }
}

class _Tail extends _Part {
  _Tail(Frame body, Pose pose) {
    final base = pose.hip + const V3(-10, 4);
    final (a, b, tip) = pose.tail;
    V3 at(double t) {
      final u = 1 - t;
      return base * (u * u * u) + a * (3 * u * u * t) + b * (3 * u * t * t) + tip * (t * t * t);
    }

    final points = [for (var i = 0; i <= 18; i++) body.at(at(i / 18))];
    _line = [for (final p in points) View.project(p)];
    blobs = [
      for (var i = 0; i < 18; i += 2)
        Blob([Cone(points[i], _thick, points[i + 2], _thick)], 0, 0, points: 16),
    ];
  }

  static const _thick = 3.2;

  late final List<Offset> _line;
  @override
  late final List<Blob> blobs;

  @override
  void decorate(_CatPen pen) {
    Path part(int from, int to) => Path()..addPolygon(_line.sublist(from, to), false);
    pen.canvas.drawPath(part(15, 19), _stroke(_blotch, _thick * 2 + 1));
    pen.canvas.drawPath(part(9, 11), _stroke(_blotch, _thick * 2 + 1)..strokeCap = StrokeCap.butt);
  }
}

class _Leg extends _Part {
  _Leg(this._body, V3 joint, this._foot, this._side, double take, {required this.hind}) {
    final top = joint + V3(hind ? 2 : 1, hind ? -2 : -5, _side * (hind ? 8 : 7));
    final ankle = _foot + const V3(-1, 5.5);
    // Hind knees point forward, elbows back; straighter when stretched.
    final bend = max(0.0, 1 - (_foot - top).length / 30) * 11 + 2;
    final knee = V3.lerp(top, ankle, 0.5) + V3(hind ? bend : -bend * 0.6, bend * 0.2, _side);
    _thigh = V3.lerp(top, knee, 0.3);
    // Drawn a little further out than it is, so that a leg toward the viewer
    // stands out from the body and one on the far side stays behind it.
    final lean = 9 * View.depth(_body.side * _side + _body.forward * (hind ? -1 : 1));
    final seed = (hind ? 40 : 60) + _side.toInt();
    blobs = [
      Blob([Cone(_body.at(_thigh), hind ? 11.5 : 6.5, _body.at(knee), 6, lean)], seed, take),
      Blob([Cone(_body.at(knee), 6, _body.at(ankle), 5.4, lean)], seed, take, points: 24),
      Blob(
        [Egg(_body.at(_paw), _body.forward * 8.5, _body.up * 5.2, _body.side * 6.4, lean)],
        seed,
        take,
        points: 24,
      ),
    ];
  }

  final Frame _body;
  final V3 _foot;
  final double _side;
  final bool hind;
  late final V3 _thigh;
  @override
  late final List<Blob> blobs;

  V3 get _paw => _foot + const V3(2.5, 4.8);

  @override
  void decorate(_CatPen pen) {
    if (hind == (_side > 0)) {
      final out = _body.turn(V3(hind ? -0.3 : 0.4, 0.1, _side).unit);
      final at = _body.at(_thigh + V3(hind ? -3 : 1, -5, _side * 6));
      _blot(pen.canvas, at, out, hind ? 5 : 4, 8);
    }
    for (final turn in [-0.42, 0.42]) {
      _fold(pen, [
        for (var i = 0; i <= 6; i++)
          () {
            final rise = -0.1 + i / 12;
            final out = V3(cos(rise) * cos(turn), sin(rise), cos(rise) * sin(turn));
            final at = V3(out.x * 8.5, out.y * 5.2, out.z * 6.4);
            return (_body.at(_paw + at), _body.turn(out));
          }(),
      ], weight: 0.6);
    }
  }
}

/// The head is drawn nearer than it is, so that it keeps its round outline over
/// the neck.
const _headLean = 12.0;

class _Head extends _Part {
  _Head(this._frame, {required this.lids, required this.dizzy, required double take}) {
    V3 cheek(double side) => _frame.at(V3(3, -6, side * 11.5));
    Egg egg(V3 center, V3 radii) => Egg(
      _frame.at(center),
      _frame.forward * radii.x,
      _frame.up * radii.y,
      _frame.side * radii.z,
      _headLean,
    );
    // Round, with cheeks a little wider than the brow, and a small muzzle.
    blobs = [
      Blob(
        [egg(const V3(0, 0), _radii), Cone(cheek(-1), 12.5, cheek(1), 12.5, _headLean)],
        80,
        take,
        points: 44,
      ),
      Blob([egg(const V3(13, -7), const V3(9, 7.5, 10))], 80, take),
    ];
    middle = View.project(_frame.origin);
  }

  static const _radii = V3(20, 19.5, 23.5);

  final Frame _frame;
  final double lids;

  /// How far the spirals in its eyes have turned, or null when it sees clearly.
  final double? dizzy;
  late final Offset middle;
  @override
  late final List<Blob> blobs;

  /// A point on the skull and the way it faces. [around] is 0 at the nose.
  (V3, V3) _at(double around, double rise) {
    final d = V3(cos(rise) * cos(around), sin(rise), cos(rise) * sin(around));
    final normal = V3(d.x / _radii.x, d.y / _radii.y, d.z / _radii.z).unit;
    return (_frame.at(V3(d.x * _radii.x, d.y * _radii.y, d.z * _radii.z)), _frame.turn(normal));
  }

  @override
  void decorate(_CatPen pen) {
    final canvas = pen.canvas;
    for (final (i, (around, rise, size)) in const [
      (0.95, 0.42, 9.5),
      (-1.5, -0.1, 7.0),
      (-0.35, 1.15, 5.0),
      (2.7, 0.3, 9.0),
    ].indexed) {
      final (point, normal) = _at(around, rise);
      _blot(canvas, point, normal, size, i + 11);
    }

    for (final (rise, width) in [(0.62, 0.27), (0.84, 0.22)]) {
      _fold(pen, [
        for (var i = -8; i <= 8; i++) _at(i / 8 * width, rise - 0.12 * (1 - (i / 8) * (i / 8))),
      ]);
    }
    for (final side in [-1.0, 1.0]) {
      _eye(pen, side);
    }
    _on(canvas, _frame.at(const V3(22.4, -4.6)), _frame.turn(const V3(0.94, 0.34)), () {
      canvas.drawPath(
        Path()
          ..moveTo(-3.2, -1.6)
          ..quadraticBezierTo(0, -2.7, 3.2, -1.6)
          ..quadraticBezierTo(2.2, 1.3, 0, 1.8)
          ..quadraticBezierTo(-2.2, 1.3, -3.2, -1.6),
        Paint()..color = ink,
      );
    });
    _on(canvas, _frame.at(const V3(21, -9.6)), _frame.turn(const V3(0.95, -0.3)), () {
      canvas.drawPath(
        Path()
          ..moveTo(-4.6, 0.4)
          ..quadraticBezierTo(-2.2, 3.4, 0, -0.4)
          ..quadraticBezierTo(2.2, 3.4, 4.6, 0.4),
        _stroke(ink, pen.width * 0.85),
      );
    });
  }

  /// Draws flat on the skin at [point], so it narrows as the skin turns away.
  void _on(Canvas canvas, V3 point, V3 normal, void Function() draw) {
    final seen = smooth(View.facing(normal) / 0.2);
    if (seen == 0) return;
    final up = (_frame.up - normal * normal.dot(_frame.up)).unit;
    final down = View.project(up) * -seen;
    final right = View.project(up.cross(normal)) * seen;
    final at = View.project(point);
    canvas.save();
    canvas.transform(
      Float64List.fromList([
        right.dx, right.dy, 0, 0, //
        down.dx, down.dy, 0, 0, //
        0, 0, 1, 0, //
        at.dx, at.dy, 0, 1,
      ]),
    );
    draw();
    canvas.restore();
  }

  /// A spot of ink with a glint. It stays round when the head tips. As it turns
  /// away it narrows, then shrinks to nothing at the edge of the face.
  void _eye(_CatPen pen, double side) {
    final canvas = pen.canvas;
    final (point, normal) = _at(side * 0.54, 0.05);
    final facing = View.facing(normal);
    final seen = smooth((facing + 0.05) / 0.5);
    if (seen == 0) return;
    final across = View.project(const V3(0, 1).cross(normal).unit).dx.abs();
    final height = 13.5 * seen;
    final width = height * min(1, 0.3 + 0.62 * across);
    final at = View.project(point);
    // Stays on the face when the head bows.
    var center = Offset(at.dx, min(at.dy, middle.dy + 8));

    // Moves inward until all of it is on the face.
    var out = 0.0;
    for (var i = 0; i < 12; i++) {
      final rim = Offset(
        cos(i * pi / 6) * (width / 2 + 1.5 * seen),
        sin(i * pi / 6) * (height / 2 + 1.5 * seen),
      );
      final p = center + rim;
      for (final blob in blobs) {
        blob.probe(p.dx, p.dy);
      }
      out = max(out, min(blobs[0].gap, blobs[1].gap));
    }
    final inward = middle - center;
    center += inward / max(1, inward.distance) * min(out, 5);

    if (dizzy case final turned?) {
      pen.line(
        [
          for (var i = 0; i <= 30; i++)
            center +
                Offset(
                      cos(i * 0.5 * side + turned * 5 * side) * width,
                      sin(i * 0.5 * side + turned * 5 * side) * height,
                    ) *
                    (i / 30 * 0.56),
        ],
        weight: 0.75,
        waver: 0.2,
      );
      return;
    }

    // Shut, it is a line that sags in the middle.
    final open = 1 - lids, sag = 3 * smooth(lids * 2 - 1) * seen;
    canvas.drawPath(
      Path()..addPolygon([
        for (var i = 0; i < 32; i++)
          () {
            final x = cos(i * pi / 16), y = sin(i * pi / 16);
            final half = height / 2 * open + pen.width / 2 * lids * seen;
            return center + Offset(x * width / 2, y * half + sag * (0.6 - x * x));
          }(),
      ], true),
      Paint()..color = ink,
    );
    final glint = 0.3 * smooth((open - 0.35) / 0.35);
    canvas.drawOval(
      Rect.fromCenter(
        center: center + Offset(-0.17 * width, -0.2 * height * open),
        width: glint * width,
        height: glint * height * open,
      ),
      Paint()..color = paper,
    );
  }
}

/// A cupped ear: an open rim in front and a rounded back.
class _Ear extends _Part {
  _Ear(Frame head, this._side, double twitch, double take) {
    V3 at(double x, double y, double z) => V3(x, y, z * _side);
    final flick = twitch * 6;
    final inner = at(4, 15, 4), outer = at(-7, 1, 22), tip = at(-3 - flick, 45, 16 + flick);
    final front = at(4, 33, 6), back = at(-8, 29, 27 + flick * 0.5);
    V3 bend(V3 a, V3 via, V3 b, double t) =>
        a * ((1 - t) * (1 - t)) + via * (2 * t * (1 - t)) + b * (t * t);
    final rim = [
      for (var i = 0; i <= 8; i++) bend(inner, front, tip, i / 8),
      for (var i = 1; i <= 8; i++) bend(tip, back, outer, i / 8),
    ];
    final cup = [at(-9, 13, 13), at(-9, 24, 17)];
    final heart = (inner + outer + tip) * (1 / 3) + at(0, -2, 1);

    // It stands behind the round of the head, and comes to lie on it as that
    // side turns to the viewer.
    final near = View.depth(head.turn(heart));
    final lean = _headLean + 4 - 40 * (1 - smooth((near - 15.5) / 6.5));

    final length = (tip - (inner + outer) * 0.5) * 0.5;
    final across = inner - outer;
    final width = (across - length.unit * across.dot(length.unit)) * 0.5;
    final flat = length.cross(width).unit;
    blobs = [
      Blob(
        [
          for (final p in rim) Cone(head.at(p), 1.6, head.at(p), 1.6, lean),
          for (final p in cup) Cone(head.at(p), 3, head.at(p), 3, lean),
        ],
        100 + _side.toInt(),
        take,
        depth: Egg(head.at(heart), head.turn(length), head.turn(width), head.turn(flat * 3), lean),
      ),
    ];

    final open = (tip - inner).cross(outer - inner).unit * -_side;
    _seen = smooth(View.facing(head.turn(open.x < 0 ? open * -1 : open)) / 0.3);
    _opening = Path()
      ..addPolygon([
        for (final p in rim) View.project(head.at(heart + (p - heart) * (0.72 * _seen))),
      ], true);
  }

  final double _side;
  late final Path _opening;
  late final double _seen;
  @override
  late final List<Blob> blobs;

  @override
  void decorate(_CatPen pen) {
    final canvas = pen.canvas;
    // One ear is dark.
    if (_side > 0) canvas.drawPath(path, Paint()..color = _blotch);
    if (_seen == 0) return;
    canvas.drawPath(_opening, Paint()..color = _blush);
    canvas.drawPath(_opening, _stroke(ink, pen.width * 0.55 * _seen));
  }
}
