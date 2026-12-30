import 'dart:math';
import 'dart:ui';

/// A point or direction in space. On the cat: x forward, y up, z to one side.
/// In the room: x right, y up, z toward the viewer.
class V3 {
  const V3(this.x, this.y, [this.z = 0]);

  final double x, y, z;

  V3 operator +(V3 o) => V3(x + o.x, y + o.y, z + o.z);
  V3 operator -(V3 o) => V3(x - o.x, y - o.y, z - o.z);
  V3 operator *(double k) => V3(x * k, y * k, z * k);

  double dot(V3 o) => x * o.x + y * o.y + z * o.z;
  V3 cross(V3 o) => V3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get length => sqrt(dot(this));
  V3 get unit => this * (1 / max(length, 1e-9));

  static V3 lerp(V3 a, V3 b, double t) => a + (b - a) * t;
}

/// How the room is looked at: from above at a slant, without perspective.
abstract final class View {
  static const slant = 0.6;
  static final double _sin = sin(slant), _cos = cos(slant);

  /// The way from one spot on the floor to another, undoing the slant.
  static Offset onFloor(Offset screen) => Offset(screen.dx, screen.dy / _sin);
  static Offset fromFloor(Offset floor) => Offset(floor.dx, floor.dy * _sin);

  static Offset project(V3 p) => Offset(p.x, p.z * _sin - p.y * _cos);

  /// Larger is closer to the viewer.
  static double depth(V3 p) => p.z * _cos + p.y * _sin;

  /// 1 when a surface looks straight at the viewer, below 0 when it faces away.
  static double facing(V3 normal) => normal.y * _sin + normal.z * _cos;
}

/// Turns points on the cat, or on its head, into points in the room.
class Frame {
  const Frame._(this.origin, this.forward, this.up, this.side);

  /// [yaw] 0 looks right, a quarter turn looks at the viewer. [pitch] looks up.
  factory Frame.turned(V3 origin, double yaw, [double pitch = 0]) {
    final c = cos(yaw), s = sin(yaw), cp = cos(pitch), sp = sin(pitch);
    return Frame._(origin, V3(cp * c, sp, cp * s), V3(-sp * c, cp, -sp * s), V3(-s, 0, c));
  }

  final V3 origin, forward, up, side;

  V3 turn(V3 d) => forward * d.x + up * d.y + side * d.z;
  V3 at(V3 p) => origin + turn(p);
}

/// The outline of an ellipsoid as seen by the viewer. [radii] are along the
/// frame's forward, up and side.
List<Offset> ellipsoid(Frame frame, V3 center, V3 radii, [int points = 32]) {
  final middle = View.project(frame.at(center));
  final a = View.project(frame.forward) * radii.x;
  final b = View.project(frame.up) * radii.y;
  final c = View.project(frame.side) * radii.z;
  return [for (var i = 0; i < points; i++) _support(middle, a, b, c, i * 2 * pi / points)];
}

Offset _support(Offset middle, Offset a, Offset b, Offset c, double angle) {
  final nx = cos(angle), ny = sin(angle);
  double along(Offset v) => v.dx * nx + v.dy * ny;
  final p = along(a), q = along(b), r = along(c);
  return middle + (a * p + b * q + c * r) / max(sqrt(p * p + q * q + r * r), 1e-9);
}

/// The outline of a ball: always a circle.
List<Offset> ball(V3 center, double radius, [int points = 24]) {
  final middle = View.project(center);
  return [
    for (var i = 0; i < points; i++)
      middle + Offset(cos(i * 2 * pi / points), sin(i * 2 * pi / points)) * radius,
  ];
}

/// The convex outline around [points]. All outlines run the same way round, so
/// several of them added to one path fill as a single shape.
List<Offset> hull(List<Offset> points) {
  final sorted = [...points]
    ..sort((a, b) => a.dx != b.dx ? a.dx.compareTo(b.dx) : a.dy.compareTo(b.dy));
  double turn(Offset o, Offset a, Offset b) =>
      (a.dx - o.dx) * (b.dy - o.dy) - (a.dy - o.dy) * (b.dx - o.dx);
  List<Offset> half(Iterable<Offset> run) {
    final out = <Offset>[];
    for (final p in run) {
      while (out.length > 1 && turn(out[out.length - 2], out.last, p) <= 0) {
        out.removeLast();
      }
      out.add(p);
    }
    return out..removeLast();
  }

  return [...half(sorted), ...half(sorted.reversed)];
}

/// Whether the line from [a] to [b] meets the one from [c] to [d].
bool crosses(Offset a, Offset b, Offset c, Offset d) {
  double side(Offset p, Offset q, Offset r) =>
      (q.dx - p.dx) * (r.dy - p.dy) - (q.dy - p.dy) * (r.dx - p.dx);
  return side(a, b, c) * side(a, b, d) < 0 && side(c, d, a) * side(c, d, b) < 0;
}
