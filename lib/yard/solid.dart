import 'dart:math';
import 'dart:ui';

import 'rig.dart';

/// 0 below 0, 1 above 1, and a smooth way between.
double smooth(double t) {
  final k = t.clamp(0.0, 1.0);
  return k * k * (3 - 2 * k);
}

/// A simple convex body as the viewer sees it: x and y on screen, z toward the
/// viewer.
abstract class Solid {
  /// Set by [probe]: how far the point is outside the outline, below 0 inside,
  /// and how near to the viewer the surface is there.
  double gap = 0, front = 0;
  void probe(double x, double y);

  /// Set by [reach]: the point of the outline furthest in a direction.
  double sx = 0, sy = 0, sz = 0;

  /// Returns how far the outline reaches toward ([nx], [ny]).
  double reach(double nx, double ny);
}

/// The hull of two balls.
class Cone extends Solid {
  Cone(V3 a, this._ar, V3 b, this._br, [double lean = 0]) {
    final p = View.project(a), q = View.project(b);
    _ax = p.dx;
    _ay = p.dy;
    _az = View.depth(a) + lean;
    _dx = q.dx - p.dx;
    _dy = q.dy - p.dy;
    _dz = View.depth(b) + lean - _az;
    _length = sqrt(_dx * _dx + _dy * _dy);
  }

  final double _ar, _br;
  late final double _ax, _ay, _az, _dx, _dy, _dz, _length;

  @override
  void probe(double x, double y) {
    final px = x - _ax, py = y - _ay, dr = _br - _ar;
    final along = px * _dx + py * _dy, flat = _length * _length - dr * dr;
    if (flat < 1e-6) {
      // Seen end on, one ball hides the other.
      final nearA = _height(px, py, 0), nearB = _height(px, py, 1);
      front = max(nearA, nearB);
      gap = min(_off(px, py, 0), _off(px, py, 1));
      return;
    }
    final middle = _ar * dr + along;
    final best = _ar * _ar - px * px - py * py + middle * middle / flat;
    final lift = best > 0 ? _dz * sqrt(best / (flat * (flat + _dz * _dz))) : 0.0;
    front = _height(px, py, _share(middle / flat + lift));
    final slope = dr / _length, aside = (px * _dy - py * _dx).abs() / _length;
    gap = _off(
      px,
      py,
      _share((along / _length + aside * slope / sqrt(1 - slope * slope)) / _length),
    );
  }

  static double _share(double t) => t < 0 ? 0 : (t > 1 ? 1 : t);

  /// How far outside the ball at [t] on the way from one end to the other.
  double _off(double px, double py, double t) {
    final ex = px - _dx * t, ey = py - _dy * t;
    return sqrt(ex * ex + ey * ey) - (_ar + (_br - _ar) * t);
  }

  double _height(double px, double py, double t) {
    final r = _ar + (_br - _ar) * t, ex = px - _dx * t, ey = py - _dy * t;
    final inside = r * r - ex * ex - ey * ey;
    return _az + _dz * t + (inside > 0 ? sqrt(inside) : 0);
  }

  @override
  double reach(double nx, double ny) {
    final a = _ax * nx + _ay * ny + _ar;
    final b = (_ax + _dx) * nx + (_ay + _dy) * ny + _br;
    final t = a >= b ? 0.0 : 1.0, r = a >= b ? _ar : _br;
    sx = _ax + _dx * t + nx * r;
    sy = _ay + _dy * t + ny * r;
    sz = _az + _dz * t;
    return max(a, b);
  }
}

/// An ellipsoid with the half axes [a], [b] and [c].
class Egg extends Solid {
  /// Set by [probe]: how near the middle of the body is there.
  double middle = 0;

  Egg(V3 center, V3 a, V3 b, V3 c, [double lean = 0]) {
    final middle = View.project(center);
    _x = middle.dx;
    _y = middle.dy;
    _z = View.depth(center) + lean;
    for (final axis in [a, b, c]) {
      final p = View.project(axis), z = View.depth(axis);
      _xx += p.dx * p.dx;
      _xy += p.dx * p.dy;
      _yy += p.dy * p.dy;
      _zx += z * p.dx;
      _zy += z * p.dy;
      _zz += z * z;
    }
    _area = max(_xx * _yy - _xy * _xy, 1e-9);
    _tiltX = (_yy * _zx - _xy * _zy) / _area;
    _tiltY = (_xx * _zy - _xy * _zx) / _area;
    _bulge = max(0, _zz - _tiltX * _zx - _tiltY * _zy);
  }

  late final double _x, _y, _z, _area, _tiltX, _tiltY, _bulge;
  double _xx = 0, _xy = 0, _yy = 0, _zx = 0, _zy = 0, _zz = 0;

  @override
  void probe(double x, double y) {
    final dx = x - _x, dy = y - _y;
    final q = (_yy * dx * dx - 2 * _xy * dx * dy + _xx * dy * dy) / _area;
    middle = _z + _tiltX * dx + _tiltY * dy;
    front = middle + sqrt(max(0, 1 - q) * _bulge);
    gap = q < 1e-6 ? -sqrt(min(_xx, _yy)) : sqrt(dx * dx + dy * dy) * (1 - 1 / sqrt(q));
  }

  @override
  double reach(double nx, double ny) {
    final h = sqrt(max(1e-9, _xx * nx * nx + 2 * _xy * nx * ny + _yy * ny * ny));
    sx = _x + (_xx * nx + _xy * ny) / h;
    sy = _y + (_xy * nx + _yy * ny) / h;
    sz = _z + (_zx * nx + _zy * ny) / h;
    return _x * nx + _y * ny + h;
  }
}

/// A point of an outline: where it is, how near, and which way is out.
typedef Rim = ({double x, double y, double z, double nx, double ny});

extension RimBetween on Rim {
  Rim to(Rim o, double t) => (
    x: x + (o.x - x) * t,
    y: y + (o.y - y) * t,
    z: z + (o.z - z) * t,
    nx: nx + (o.nx - nx) * t,
    ny: ny + (o.ny - ny) * t,
  );
}

/// The hull of some [solids], with a slightly unsteady outline.
///
/// The outline is sampled by direction, always the same ones, so that it moves
/// without a jump when the solids do.
class Blob {
  /// [depth] tells how near the surface is, when that is not for [solids] to
  /// tell.
  Blob(this.solids, int seed, double take, {this.depth, int points = 32, bool steady = false}) {
    Rim reach(double angle) {
      final nx = cos(angle), ny = sin(angle);
      var far = double.negativeInfinity;
      late Solid best;
      for (final solid in solids) {
        final h = solid.reach(nx, ny);
        if (h > far) (far, best) = (h, solid);
      }
      final x = best.sx, y = best.sy;
      var z = best.sz;
      if (depth case final flat?) {
        flat.probe(x, y);
        z = flat.middle;
      }
      // By where the point is and not by its number, for a point leaps along a
      // straight side as that turns past its direction.
      final (dx, dy) = _unsteady(seed, x, y, take);
      return (x: x + dx, y: y + dy, z: z, nx: nx, ny: ny);
    }

    // Looks closer where two directions reach points far apart: there may be a
    // corner in between.
    void between(double from, Rim a, double to, Rim b, int more) {
      final far = (b.x - a.x).abs() + (b.y - a.y).abs();
      if (more == 0 || far < 2.5) {
        final pieces = max(1, (far / 2.5).ceil());
        for (var k = 0; k < pieces; k++) {
          rim.add(a.to(b, k / pieces));
        }
        return;
      }
      final half = (from + to) / 2, middle = reach(half);
      between(from, a, half, middle, more - 1);
      between(half, middle, to, b, more - 1);
    }

    final step = 2 * pi / points;
    final corners = [for (var i = 0; i < points; i++) reach(i * step)];
    for (var i = 0; i < points; i++) {
      between(i * step, corners[i], (i + 1) * step, corners[(i + 1) % points], 5);
    }
    for (final p in rim) {
      _left = min(_left, p.x);
      _right = max(_right, p.x);
      _top = min(_top, p.y);
      _bottom = max(_bottom, p.y);
    }
  }

  final List<Solid> solids;
  final Egg? depth;
  final List<Rim> rim = [];

  List<Offset> get outline => [for (final p in rim) Offset(p.x, p.y)];

  double _left = double.infinity, _top = double.infinity;
  double _right = double.negativeInfinity, _bottom = double.negativeInfinity;

  /// Whether the point is no more than [by] away from the box around this.
  bool isNear(double x, double y, double by) =>
      x > _left - by && x < _right + by && y > _top - by && y < _bottom + by;

  /// The sides of the outline, when [probe] needs them: the way out of each and
  /// how far out it is.
  late final List<(double, double, double)> _sides = [
    for (var i = 0; i < rim.length; i++) ?_side(rim[i], rim[(i + 1) % rim.length]),
  ];

  static (double, double, double)? _side(Rim p, Rim q) {
    final dx = q.x - p.x, dy = q.y - p.y, length = sqrt(dx * dx + dy * dy);
    if (length < 0.02) return null;
    return (dy / length, -dx / length, (p.x * dy - p.y * dx) / length);
  }

  /// Set by [probe], the same as for a [Solid].
  double gap = 0, front = 0;

  void probe(double x, double y) {
    gap = double.infinity;
    front = double.negativeInfinity;
    if (depth case final flat?) {
      flat.probe(x, y);
      front = flat.front;
      // By the sides themselves: the directions in [rim] are only near theirs,
      // which adds up along a side.
      gap = double.negativeInfinity;
      for (final (nx, ny, out) in _sides) {
        final far = x * nx + y * ny - out;
        if (far > gap) gap = far;
      }
      return;
    }
    for (final solid in solids) {
      solid.probe(x, y);
      gap = min(gap, solid.gap);
      front = max(front, solid.front - 2 * max(0, solid.gap));
    }
  }
}

/// How far a hand misses the point ([x], [y]). Drifts along with [take].
(double, double) _unsteady(int seed, double x, double y, double take) {
  final a = seed * 1.7 + take * 0.45, b = seed * 2.9 - take * 0.37;
  return (
    0.3 * sin(x * 0.23 + y * 0.31 + a + sin(y * 0.17 + b)),
    0.3 * sin(y * 0.27 - x * 0.19 + b + sin(x * 0.21 + a)),
  );
}
