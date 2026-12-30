import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:w4gz_noti/yard/rig.dart';

void main() {
  Rect box(List<Offset> points) => Rect.fromLTRB(
    points.map((p) => p.dx).reduce(min),
    points.map((p) => p.dy).reduce(min),
    points.map((p) => p.dx).reduce(max),
    points.map((p) => p.dy).reduce(max),
  );

  test('turning a point keeps its distance and its height', () {
    const point = V3(20, 50, 8);
    for (var yaw = 0.0; yaw < 2 * pi; yaw += 0.3) {
      final turned = Frame.turned(const V3(0, 0), yaw).at(point);
      expect(turned.length, closeTo(point.length, 1e-9));
      expect(turned.y, closeTo(point.y, 1e-9));
    }
  });

  test('a quarter turn points at the viewer, half a turn the other way', () {
    final toViewer = Frame.turned(const V3(0, 0), pi / 2).forward;
    expect(toViewer.z, closeTo(1, 1e-9));
    expect(View.facing(toViewer), greaterThan(0));
    expect(View.project(Frame.turned(const V3(0, 0), pi).forward).dx, closeTo(-1, 1e-9));
  });

  test('a ball looks the same from every side', () {
    for (final yaw in [0.0, 0.7, 2.0]) {
      final outline = box(
        ellipsoid(Frame.turned(const V3(0, 0), yaw), const V3(0, 0), const V3(9, 9, 9)),
      );
      expect(outline.width, closeTo(18, 0.2));
      expect(outline.height, closeTo(18, 0.2));
    }
  });

  test('a long body gets shorter on screen as it turns to the viewer', () {
    double width(double yaw) =>
        box(ellipsoid(Frame.turned(const V3(0, 0), yaw), const V3(0, 0), const V3(30, 8, 8))).width;
    expect(width(0), greaterThan(width(0.8)));
    expect(width(0.8), greaterThan(width(pi / 2)));
  });

  test('the hull leaves out points inside', () {
    final outline = hull(const [
      Offset(0, 0),
      Offset(10, 0),
      Offset(5, 5),
      Offset(10, 10),
      Offset(0, 10),
    ]);
    expect(outline, hasLength(4));
    expect(outline, isNot(contains(const Offset(5, 5))));
  });

  test('floor distances survive a round trip through the screen', () {
    const step = Offset(12, -7);
    final back = View.fromFloor(View.onFloor(step));
    expect((back - step).distance, lessThan(1e-9));
  });
}
