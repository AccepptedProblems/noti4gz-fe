import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart' hide View;

import 'cat.dart';
import 'cat_painter.dart';
import 'ink.dart';
import 'layout.dart';
import 'life.dart';
import 'props_painter.dart';
import 'rig.dart';
import 'room.dart';
import 'things.dart';
import 'toy_painter.dart';

const _line = 1.9;

/// Draws something around its own foot, which stands [at] this spot.
void _at(Canvas canvas, Offset at, double scale, void Function(Pen) paint) {
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.scale(scale);
  paint(Pen(canvas, width: _line / scale));
  canvas.restore();
}

/// The part of the room behind everything else, which only changes with the time.
class RoomPainter extends CustomPainter {
  const RoomPainter({required this.layout, required this.time});

  final YardLayout layout;

  /// The hour of the day.
  final double time;

  @override
  void paint(Canvas canvas, Size size) {
    final s = layout.scale, w = size.width, wall = layout.wall, roomy = layout.roomy;
    void at(Offset spot, void Function(Pen) paint) => _at(canvas, spot, s, paint);
    canvas.clipRect(Offset.zero & size);
    paintShell(canvas, size, wall, s);
    final top = layout.safe.top + 26, sill = wall - (roomy ? 72 : 34) * s;
    final wide = min((roomy ? 200 : 130) * s, w * 0.36);
    if (sill > top + 20) {
      at(
        Offset(w * (roomy ? 0.47 : 0.5), (sill + top) / 2),
        (pen) => paintWindow(pen, wide / s, (sill - top) / s, time),
      );
    }
    final hung = wall - layout.safe.top;
    at(
      Offset(w * (roomy ? 0.27 : 0.15), layout.safe.top + hung * (roomy ? 0.42 : 0.5)),
      (pen) => paintClock(pen, time),
    );
    at(
      Offset(w * (roomy ? 0.79 : 0.84), layout.safe.top + hung * (roomy ? 0.36 : 0.62)),
      paintPicture,
    );
    if (roomy) at(Offset(w * 0.47, wall + 12 * s), paintShelf);
    at(layout.perch + Offset(14, 8) * s, (pen) => paintRug(pen, min(205, w * 0.4 / s)));
    at(layout.perch, paintCushion);
    at((layout.waterHome + layout.foodHome) / 2, paintBowlMat);
  }

  @override
  bool shouldRepaint(RoomPainter old) =>
      old.time != time || old.layout.size != layout.size || old.layout.safe != layout.safe;
}

/// Pictures of things that look the same in every frame, so that they are drawn
/// line by line only once.
class Stills {
  final _pictures = <String, ui.Picture>{};
  YardLayout? _layout;

  void show(Canvas canvas, YardLayout layout, String name, Offset at, void Function(Pen) paint) {
    if (_layout?.scale != layout.scale) clear();
    _layout = layout;
    final picture = _pictures[name] ??= () {
      final recorder = ui.PictureRecorder();
      _at(Canvas(recorder), Offset.zero, layout.scale, paint);
      return recorder.endRecording();
    }();
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.drawPicture(picture);
    canvas.restore();
  }

  void clear() {
    for (final picture in _pictures.values) {
      picture.dispose();
    }
    _pictures.clear();
  }
}

/// Draws what the cat can walk around, and the cat, the nearest last.
class YardPainter extends CustomPainter {
  YardPainter({required this.layout, required this.life, required this.stills, required this.night})
    : super(repaint: life.cat);

  final YardLayout layout;
  final CatLife life;
  final Stills stills;
  final bool night;

  @override
  void paint(Canvas canvas, Size size) {
    final s = layout.scale, cat = life.cat, props = layout.propsSeen;
    canvas.clipRect(Offset.zero & size);
    void still(String name, Offset at, void Function(Pen) paint) =>
        stills.show(canvas, layout, name, at, paint);

    // Each with how far down it stands.
    final things = <(double, void Function())>[
      (layout.pot.dy, () => still('pot', props, Props.paintPot)),
      (
        layout.pan.dy,
        () {
          still('pan ${cat.egg}', props, (pen) => Props.paintPan(pen, egg: cat.egg));
        },
      ),
      (layout.dumbbell.dy, () => still('dumbbell', props, Props.paintDumbbell)),
      (_barDepth, () => still('barbell', props, Props.paintBarbell)),
      (layout.table.dy, () => _paintTable(canvas)),
      (layout.sink.dy, () => _paintSink(canvas)),
      if (layout.roomy) ...[
        (layout.chair.dy, () => still('chair', layout.chair, paintChair)),
        (layout.lamp.dy, () => still('lamp $night', layout.lamp, (pen) => paintLamp(pen, night))),
        (layout.plant.dy, () => still('plant', layout.plant, paintPlant)),
      ],
      for (final which in Dish.values)
        (
          life.bowl(which).held
              ? double.infinity
              : life.bowl(which).rests
              ? life.bowl(which).at.dy
              // On its way, never behind the sink.
              : layout.sink.dy + 1,
          () => _paintBowl(canvas, which),
        ),
      if (!cat.catching) (_catDepth, () => _paintCat(canvas, life)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    for (final (_, paint) in things) {
      paint();
    }
    _paintPouring(canvas);
    if (life.water.rests) _paintWay(canvas, life.water.at, layout.underTap, life.tapCall, 34);
    if (life.food.rests && life.cupboard) {
      _paintWay(canvas, life.food.at, layout.bag + const Offset(22, -2) * s, life.bagCall, 74);
    }
    // The toy is also the mouse cursor, so nothing in the room may hide it.
    if (!cat.catching) _paintToy(canvas, cat);
    for (final apple in life.apples) {
      final t = apple.way;
      canvas.save();
      final spot = Offset.lerp(apple.from, layout.apple, t)! - Offset(0, sin(t * pi) * 90 * s);
      canvas.translate(spot.dx, spot.dy);
      canvas.rotate(t * 2 * pi);
      _at(canvas, Offset.zero, s * (0.62 + 0.38 * t), (pen) => paintApple(pen, ''));
      canvas.restore();
    }
    _paintOverHead(canvas);
  }

  double get _catDepth => life.cat.position.dy + 1;

  /// In front of the cat or behind it, depending on the side it is on.
  double get _barDepth {
    final (a, b) = layout.bar;
    final cat = life.cat, own = (a.dy + b.dy) / 2;
    final behind = cat.isStuck || cat.lift > 22 * layout.scale || layout.isBeforeBar(cat.position);
    return behind ? min(own, _catDepth - 1) : max(own, _catDepth + 1);
  }

  /// Between dim and bright while something calls, or steady for calm eyes.
  double get _beat => life.calm ? 1 : 0.6 + 0.4 * sin(life.clock * 6);

  void _paintTable(Canvas canvas) {
    stills.show(canvas, layout, 'table', layout.table, paintTable);
    _at(canvas, layout.table, layout.scale, (pen) => _paintPlate(canvas, pen));
  }

  void _paintPlate(Canvas canvas, Pen pen) {
    final rock = sin(life.wobble * 18) * life.wobble;
    final plate = View.project(const V3(0, plateTop)).dy;
    canvas.translate(0, plate);
    canvas.rotate(rock * 0.06);
    canvas.translate(0, -plate);
    paintPlate(pen);
    if (life.fruit < 0.02) return;
    canvas.translate(appleSeat.dx, appleSeat.dy + 20);
    canvas.rotate(-rock * 0.14);
    canvas.scale(life.fruit * (1 + 0.13 * sin(life.wobble * pi)));
    canvas.translate(0, -20);
    final unread = life.unread;
    paintApple(pen, unread > 99 ? '99+' : '${unread > 0 ? unread : ''}');
  }

  void _paintSink(Canvas canvas) {
    final knock = life.cupboard ? 0.0 : life.bagCall;
    final ajar = life.calm ? 0.0 : knock * 0.09 * max(0, sin(life.clock * 5));
    if (life.door < 0.01 && life.tapCall < 0.01 && knock < 0.01 && !_runs) {
      return stills.show(canvas, layout, 'sink', layout.sink, (pen) => paintSink(pen));
    }
    _at(canvas, layout.sink, layout.scale, (pen) {
      paintSink(
        pen,
        open: _runs ? 1 : 0,
        call: life.tapCall * _beat,
        door: max(life.door, ajar),
        callDoor: knock * _beat,
        inside: _bagIsOut
            ? null
            : (pen) {
                // Shuffles while a bowl is wanted here.
                if (!life.calm) canvas.rotate(sin(life.clock * 9) * 0.045 * life.bagCall);
                paintBag(pen);
              },
      );
    });
  }

  /// The bag waits until the bowl is beside it, so that it never covers the bowl.
  bool get _bagIsOut => (life.food.filling ?? 0) > 0.14;

  /// Water is coming out of the tap.
  bool get _runs {
    final bowl = life.water, t = bowl.filling;
    return bowl.isThere && t != null && t >= 0.1 && t < 0.88;
  }

  void _paintBowl(Canvas canvas, Dish which) {
    final bowl = life.bowl(which), s = layout.scale, wet = which == Dish.water;
    _at(
      canvas,
      bowl.at - Offset(0, bowl.held ? 9 * s : 0),
      s,
      (pen) => paintBowl(pen, wet: wet, full: bowl.full, clock: life.calm ? 0 : life.clock),
    );
    if (wet && _runs) {
      _at(canvas, layout.sink, s, (pen) => paintStream(pen, spout, 48, life.clock));
    }
  }

  /// The bag comes out of the cupboard, tips over the bowl and goes back.
  void _paintPouring(Canvas canvas) {
    final t = life.food.filling;
    if (t == null || !_bagIsOut) return;
    double part(double from, double to) =>
        Curves.easeInOut.transform(((t - from) / (to - from)).clamp(0, 1));
    final s = layout.scale;
    final out = part(0.14, 0.32) * (1 - part(0.8, 1));
    final tilt = part(0.24, 0.36) * (1 - part(0.74, 0.86));
    if (t > 0.34 && t < 0.78) {
      final mouth = layout.byBag + const Offset(8, -92) * s;
      for (var i = 0; i < 9; i++) {
        final fall = (life.clock * 2.1 + i / 9) % 1;
        final to = life.food.at - Offset(0, 16 * s);
        paintKibble(canvas, Offset.lerp(mouth, to, fall * fall)! + Offset(sin(i * 2.4) * 8 * s, 0));
      }
    }
    final spot = Offset.lerp(layout.bag, layout.byBag + const Offset(64, -74) * s, out)!;
    canvas.save();
    canvas.translate(spot.dx, spot.dy);
    canvas.rotate(-1.95 * tilt);
    _at(canvas, Offset.zero, s, paintBag);
    canvas.restore();
  }

  /// Dots that hop from an empty bowl to where it wants to go.
  void _paintWay(Canvas canvas, Offset from, Offset to, double call, double high) {
    if (call < 0.3) return;
    final s = layout.scale, side = (to.dx - from.dx).sign;
    final start = from + Offset(side * 34, -20) * s, end = to - Offset(side * 30, 22) * s;
    final count = max(4, ((end - start).distance / (17 * s)).round());
    final path = curve(start, (start + end) / 2 - Offset(0, high * s), end, count);
    for (final (i, dot) in path.take(count).indexed) {
      final lit = life.calm ? 0.5 : 0.5 + 0.5 * sin(life.clock * 6 - i * 0.9);
      canvas.drawCircle(dot, (1.6 + 1.5 * lit) * s * call, Paint()..color = ink);
    }
    final way = (end - path[count - 1]).direction;
    for (final turn in const [2.5, -2.5]) {
      Pen(
        canvas,
        width: 2.4 * s,
      ).line([end, end + Offset.fromDirection(way + turn, 11 * s)], seed: 1700, waver: 0.2);
    }
  }

  /// Hearts, or what the cat is still waiting for.
  void _paintOverHead(Canvas canvas) {
    final head = life.head;
    if (life.hearts > 0) {
      for (var i = 0; i < 3; i++) {
        final rise = (life.clock * 0.55 + i / 3) % 1;
        final at = Offset((i - 1) * 40.0 + sin(rise * 6 + i) * 5, -8 - rise * 40);
        _at(
          canvas,
          head + at * layout.catScale,
          layout.scale,
          (pen) => paintHeart(pen, Offset.zero, 8 * sin(rise * pi) + 1),
        );
      }
    }
    if (!life.longs) return;
    final right = head.dx + 100 * layout.scale < layout.size.width ? 1.0 : -1.0;
    _at(canvas, head, layout.scale, (pen) {
      pen.round(oval(Offset(26 * right, -24), 3, 3, 20), seed: 1200, weight: 0.7);
      pen.round(oval(Offset(34 * right, -34), 5, 4.5, 20), seed: 1201, weight: 0.8);
      final both = life.hungry && life.thirsty, middle = Offset((both ? 66 : 56) * right, -58);
      pen.round([
        for (var i = 0; i < 60; i++)
          middle +
              Offset(cos(i * pi / 30) * (both ? 36 : 23), sin(i * pi / 30) * 19) *
                  (1 + 0.09 * sin(i * pi / 30 * 9).abs()),
      ], seed: 1202);
      if (life.thirsty) paintDrop(pen, middle + Offset(both ? -15 : 0, 4), 8);
      if (life.hungry) paintFish(pen, middle + Offset(both ? 13 : -2, 0), 11);
    });
  }

  @override
  bool shouldRepaint(YardPainter old) =>
      old.layout.size != layout.size || old.layout.safe != layout.safe || old.night != night;
}

/// The cat, while it is on the button in the corner.
class FrontCatPainter extends CustomPainter {
  FrontCatPainter(this.life) : super(repaint: life.cat);

  final CatLife life;

  @override
  void paint(Canvas canvas, Size size) {
    if (!life.cat.catching) return;
    canvas.clipRect(Offset.zero & size);
    _paintCat(canvas, life);
    _paintToy(canvas, life.cat);
  }

  @override
  bool shouldRepaint(FrontCatPainter old) => false;
}

void _paintToy(Canvas canvas, Cat cat) {
  final toy = cat.toy;
  if (toy == null || cat.eatsUnderToy) return;
  _at(canvas, toy, cat.scale, (pen) {
    pen.hatch(Rect.fromCenter(center: const Offset(5, 2), width: 34, height: 11), seed: 640);
    paintToy(pen);
  });
}

void _paintCat(Canvas canvas, CatLife life) {
  final cat = life.cat, scale = life.catScale;
  // The shadow shrinks as the cat leaves the floor.
  final close = 1 - cat.lift / (110 * cat.scale);
  if (close > 0.15) {
    final along = pow(cos(cat.yaw), 2);
    final width = 58.0 + 34 * along;
    canvas.save();
    canvas.translate(cat.position.dx + 8 * scale, cat.position.dy);
    canvas.scale(scale * close);
    Pen(canvas, width: _line / scale).hatch(
      Rect.fromCenter(center: Offset.zero, width: width, height: 32.0 - 8 * along),
      seed: 650,
      // As many strokes whichever way the cat turns.
      gap: width / 11.5,
    );
    canvas.restore();
  }

  _at(canvas, life.feet, scale, (pen) {
    paintSphinx(
      canvas,
      cat.pose,
      yaw: cat.yaw,
      headYaw: cat.headYaw,
      headPitch: cat.headPitch,
      earTwitch: cat.earTwitch,
      heat: cat.heat,
      dizziness: cat.dizziness,
      clock: cat.clock,
      line: pen.width * 0.9,
      take: cat.take,
    );
  });
}
