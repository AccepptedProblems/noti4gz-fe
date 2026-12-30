import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:w4gz_noti/yard/cat.dart';

void main() {
  const perch = Offset(200, 420);
  const ground = Rect.fromLTRB(40, 320, 360, 580);
  late Cat cat;

  void run(double seconds) {
    for (var t = 0.0; t < seconds; t += 1 / 60) {
      cat.step(1 / 60);
    }
  }

  setUp(() => cat = Cat()..place(perch: perch, ground: ground, scale: 1));

  test('rests on its cushion and lets frames stop', () {
    run(2);
    expect(cat.position, perch);
    expect(cat.settled, isTrue);
  });

  test('ignores the toy until called to play', () {
    cat.moveToy(const Offset(300, 500));
    run(1);
    expect(cat.isHome, isTrue);
    expect(cat.toy, isNull);
  });

  test('starts running as soon as it is called to play', () {
    cat.play(const Offset(60, 560));
    expect(cat.mode, CatMode.playing);
    run(0.2);
    expect((cat.position - perch).distance, greaterThan(5));
    run(3);
    expect((cat.position - const Offset(60, 560)).distance, lessThan(80));
  });

  group('on an errand', () {
    const spot = Offset(90, 540);

    test('goes there, says so once, stays, and comes back when told', () {
      var there = 0;
      cat.send(spot, 0, Act.ask, () => there++);
      run(0.2);
      expect((there, cat.arrived), (0, false));
      run(4);
      expect((there, cat.arrived), (1, true));
      expect((cat.position - spot).distance, lessThan(4));
      cat.goHome();
      run(4);
      expect((cat.mode, cat.position), (CatMode.resting, perch));
    });

    test('called to play on the way, forgets it', () {
      var there = 0;
      cat.send(spot, 0, Act.ask, () => there++);
      run(0.2);
      cat.play(const Offset(340, 330));
      run(3);
      expect((cat.mode, there), (CatMode.playing, 0));
    });

    test('called in the middle of a leap, still gets there', () {
      cat.play(const Offset(200, 450));
      run(2);
      cat.moveToy(const Offset(320, 540));
      cat.pounce();
      run(0.1);
      expect(cat.lift, greaterThan(0));
      cat.send(spot, 0, Act.ask, () {});
      run(4);
      expect((cat.arrived, cat.lift), (true, 0.0));
    });

    test('comes close to the viewer and goes back again', () {
      cat.send(spot, 0, Act.ask, () {}, close: true);
      run(4);
      expect(cat.near, greaterThan(0.95));
      cat.goHome();
      run(5);
      expect(cat.near, lessThan(0.05));
      expect(cat.settled, isTrue);
    });

    test('when plain, is there at once', () {
      cat.send(spot, 0, Act.ask, () {}, close: true, plain: true);
      cat.step(1 / 60);
      expect((cat.arrived, cat.position), (true, spot));
      cat.goHome(plain: true);
      expect((cat.isHome, cat.position), (true, perch));
    });

    test('moves along when the window changes', () {
      cat.send(spot, 0, Act.ask, () {});
      run(4);
      cat.redirect(const Offset(300, 500));
      expect(cat.position, const Offset(300, 500));
    });
  });

  test('throwing the news, looks at the table and rests again', () {
    cat.toss(const Offset(340, 400));
    run(0.1);
    expect(cat.settled, isFalse);
    run(6);
    expect((cat.isHome, cat.settled), (true, true));
  });

  test('touching the cat puts the toy in front of it, not under it', () {
    cat.play(perch - const Offset(0, 30));
    expect((cat.toy! - perch).distance, greaterThan(100));
  });

  test('follows the toy but never leaves the room', () {
    cat.play(const Offset(200, 450));
    run(1);
    for (final at in const [Offset(-500, 0), Offset(900, 900), Offset(360, 320)]) {
      cat.moveToy(at);
      for (var i = 0; i < 180; i++) {
        cat.step(1 / 60);
        expect(ground.inflate(0.01).contains(cat.position), isTrue, reason: '${cat.position}');
      }
    }
  });

  test('stays inside when the toy is against a wall', () {
    cat.play(const Offset(340, 420));
    run(2);
    cat.moveToy(const Offset(40, 420));
    run(0.4);
    // The cat is now right of the toy; put the toy at the far wall, just behind it.
    cat.place(perch: perch, ground: Rect.fromLTRB(40, 320, cat.position.dx + 1, 580), scale: 1);
    cat.moveToy(cat.position + const Offset(-1, 150));
    for (var i = 0; i < 180; i++) {
      cat.step(1 / 60);
      expect(cat.position.dx, lessThanOrEqualTo(cat.toy!.dx + 2.1));
    }
  });

  test('goes home 30 seconds after the last move', () {
    cat.play(const Offset(200, 500));
    run(20);
    cat.moveToy(const Offset(90, 400));
    run(29);
    expect(cat.mode, CatMode.playing);
    run(5);
    expect(cat.isHome, isTrue);
    expect(cat.toy, isNull);
    run(2);
    expect(cat.settled, isTrue);
  });

  test('time spent in the background counts too', () {
    cat.play(const Offset(200, 500));
    run(2);
    cat.step(31);
    run(4);
    expect(cat.isHome, isTrue);
  });

  test('playing again on the way home keeps it out', () {
    cat.play(const Offset(340, 560));
    run(2);
    cat.goHome();
    run(0.1);
    expect(cat.mode, CatMode.goingHome);
    cat.moveToy(const Offset(100, 560));
    run(2);
    expect(cat.mode, CatMode.playing);
  });

  test('turns to face where it runs', () {
    for (final (toy, yaw) in const [
      (Offset(350, 330), 0.0),
      (Offset(50, 330), pi),
      (Offset(200, 570), pi / 2),
    ]) {
      final cat = Cat()..place(perch: perch, ground: ground, scale: 1);
      cat.play(const Offset(200, 330));
      cat.moveToy(const Offset(200, 330));
      for (var i = 0; i < 120; i++) {
        cat.step(1 / 60);
      }
      cat.moveToy(toy);
      for (var i = 0; i < 24; i++) {
        cat.step(1 / 60);
      }
      expect(cos(cat.yaw - yaw), greaterThan(0.8), reason: '$toy');
    }
  });

  test('turns round without a jerk', () {
    cat.play(const Offset(350, 450));
    run(3);
    cat.moveToy(const Offset(50, 450));
    var yaw = cat.yaw, speed = 0.0;
    for (var i = 0; i < 60; i++) {
      cat.step(1 / 60);
      final now = cat.yaw - yaw;
      expect((now - speed).abs(), lessThan(0.13), reason: 'frame $i');
      (yaw, speed) = (cat.yaw, now);
    }
  });

  test('shows its back when running away from the viewer', () {
    cat.play(const Offset(200, 570));
    run(2);
    cat.moveToy(const Offset(210, 330));
    run(0.35);
    expect(sin(cat.yaw), lessThan(-0.6));
  });

  test('never settles where it hides the toy', () {
    cat.play(const Offset(200, 560));
    run(2);
    cat.moveToy(cat.position - const Offset(0, 20));
    run(3);
    expect((cat.position.dx - cat.toy!.dx).abs(), greaterThan(45));
  });

  test('is still while the toy is, even in a room too narrow to stand beside it', () {
    cat.place(perch: perch, ground: const Rect.fromLTRB(190, 320, 210, 580), scale: 1);
    cat.play(const Offset(200, 400));
    run(3);
    final before = cat.position;
    run(1);
    expect((cat.position - before).distance, lessThan(1));
  });

  test('a pounce lands by the toy', () {
    cat.play(const Offset(200, 450));
    run(2);
    cat.moveToy(const Offset(320, 540));
    cat.pounce();
    run(0.5);
    expect((cat.position - const Offset(320, 540)).distance, inInclusiveRange(35, 70));
  });

  test('keeps its place when the window is resized', () {
    cat.play(const Offset(340, 560));
    run(2);
    const smaller = Rect.fromLTRB(20, 260, 200, 380);
    cat.place(perch: const Offset(110, 320), ground: smaller, scale: 0.9);
    run(0.1);
    expect(smaller.inflate(0.01).contains(cat.position), isTrue);
    cat.goHome();
    run(3);
    expect(cat.position, const Offset(110, 320));
  });
}
