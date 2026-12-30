import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'pose.dart';
import 'rig.dart';

/// Resting on its cushion, out with the toy, on the way back, or off on an errand
/// of its own.
enum CatMode { resting, playing, goingHome, errand }

/// What the cat does where an errand led it.
enum Act { none, ask, eat, please, watch }

/// How the cat behaves. Knows nothing about widgets: tell it where things are,
/// then call [step] every frame.
class Cat extends ChangeNotifier {
  static const playTimeout = 30.0;
  static const _drowsyAfter = 12.0;
  static const _pounceTime = 0.38;
  static const _wakeTime = 3.5;
  static const _homeYaw = 2.45, _dizzyYaw = 1.2;

  /// How far from the toy the cat stops: its paw gets there, its face stays clear.
  static const _reach = 62.0;

  /// With nothing to look at, the face still turns a little to the viewer.
  static const _homeHeadYaw = -0.7;

  CatMode mode = CatMode.resting;

  /// The spot on the floor below the cat, as seen by a viewer at rest.
  Offset position = Offset.zero;

  /// How high above the floor the feet are.
  double lift = 0;
  double scale = 1;

  /// Which way the body points: 0 is right, a quarter turn faces the viewer.
  double yaw = _homeYaw;

  /// How far the head is turned on the neck, and tipped up.
  double headYaw = _homeHeadYaw, headPitch = _headUp;
  Pose pose = Pose.sit;
  double earTwitch = 0;

  /// Counts the drawings a hand would make of a moving cat, a few a second. In
  /// between, the lines are on their way from one to the next.
  double get take => _clock * 9;

  /// Where the toy is, or null when there is none in the room.
  Offset? toy;

  bool asleep = false;

  Offset _perch = Offset.zero;

  /// Where news lands: the cat looks there when some arrives.
  Offset _table = Offset.zero;
  Rect _ground = Rect.zero, _reachable = Rect.zero;

  /// Along the floor.
  Offset get velocity => _velocity;
  Offset _velocity = Offset.zero;
  double _idle = 0;
  double _sinceToyMoved = 10;
  double _stride = 0;
  double get clock => _clock;
  double _clock = 0;
  bool _chasing = false;
  double _awake = 0;
  double _moment = 1;

  // A leap from one spot to another; over when [_air] is 1.
  Offset _from = Offset.zero, _to = Offset.zero;
  double _fromLift = 0, _toLift = 0;
  double _air = 1, _airTime = 1, _arc = 0;
  bool get _inAir => _air < 1;

  /// The width of the table on the floor, which the cat walks around.
  (Offset, Offset)? _fence;

  /// The pot of boiling water, and how near to its middle is too near.
  Offset _pot = Offset.infinite;
  double _potReach = 0;

  /// The pot as seen at rest.
  Rect _potSeen = Rect.zero;

  /// The ends of the barbell on the floor.
  (Offset, Offset)? _bar;

  /// Just burned: stands dizzy until this runs out.
  bool get isDazed => _dazed > 0;
  double _dazed = 0;
  static const _dazeTime = 2.8;

  /// How hot the cat feels, and how dizzy, from 0 to 1.
  double heat = 0;
  double get dizziness => _inAir ? 0 : min(1, _dazed * 3);

  /// Where the toy was when the cat got burned for it. It is careful as long as
  /// the toy stays there.
  Offset? _burnedFor;

  /// Caught on the barbell, which it only gets over with a leap.
  bool get isStuck => _stuck > 0;
  double _stuck = 0;
  static const _stuckTime = 0.9;
  Offset _hurdle = Offset.zero, _across = Offset.zero;

  /// After the leap, the barbell is out of the way for a moment.
  double _free = 0;

  /// The pan, and how far it reaches from its middle.
  Offset _pan = Offset.infinite;
  double _panReach = 0;

  /// How much of the egg in the pan is left, from 0 to 1. There is a new one
  /// once the cat is back on its cushion.
  double get egg => _egg;
  double _egg = 1;
  static const _bites = 4, _biteTime = 0.45, _relishTime = 0.9;

  /// Has smelled the egg: goes to the pan and eats, whatever the toy does.
  bool get isSnacking => _snacking;
  bool _snacking = false;

  /// For how long it has been eating.
  double _eating = 0;

  /// All eaten, and very pleased.
  bool get _relishes => _eating >= _bites * _biteTime;

  /// Eating right where the toy is, which would hide the egg.
  bool get eatsUnderToy {
    final target = toy;
    return _eating > 0 && target != null && _far(target, _pan) < _panReach + 30 * scale;
  }

  /// Something other than the toy to catch, and what happens then.
  Offset? _lure;
  VoidCallback? onCaught;
  double _pressing = 0;

  /// Leaping at the lure, or with a paw on it.
  bool get catching => _catching;
  bool _catching = false;

  bool get isHome => mode == CatMode.resting;

  /// Out in the room with the toy, or walking back from it.
  bool get isOut => mode == CatMode.playing || mode == CatMode.goingHome;

  /// Sitting still on its cushion.
  bool get sits => isHome;

  /// Where the cat is in the room.
  V3 get place3 => V3(position.dx, lift, View.onFloor(position).dy);

  /// Nothing left to animate, so frames can stop.
  bool get settled =>
      (sits || arrived && act == Act.watch) &&
      _moment >= 1 &&
      _awake <= 0 &&
      _toss <= 0 &&
      (near < 0.01 || comeNear) &&
      _poseSettled;
  bool _poseSettled = false;

  void place({
    required Offset perch,
    required Rect ground,
    Rect? toyArea,
    required double scale,
    Offset table = Offset.zero,
    (Offset, Offset)? fence,
    List<Rect> solids = const [],
    Offset pot = Offset.infinite,
    double potReach = 0,
    Rect potSeen = Rect.zero,
    (Offset, Offset)? bar,
    Offset pan = Offset.infinite,
    double panReach = 0,
  }) {
    final moved = perch != _perch || ground != _ground;
    _perch = perch;
    _ground = ground;
    _reachable = toyArea ?? ground;
    _table = table;
    _fence = fence;
    _solids = solids;
    _pot = pot;
    _potReach = potReach;
    _potSeen = potSeen;
    _bar = bar;
    _pan = pan;
    _panReach = panReach;
    if (moved) {
      _stuck = 0;
      // The pan is somewhere else now: walk there again.
      _eating = 0;
      unlure();
    }
    this.scale = scale;
    if (isHome) {
      position = perch;
    } else if (moved && isOut && !_inAir && lift == 0) {
      position = _clamp(position);
    }
    final held = toy;
    if (held != null) toy = _within(_reachable, held);
  }

  /// Gets up to play with a toy at [at].
  void play(Offset at) {
    asleep = false;
    if (!isOut) {
      final from = position;
      mode = CatMode.playing;
      comeNear = false;
      act = Act.none;
      // Called by touching the cat itself: put the toy in front of it.
      if (View.onFloor(at - from).distance < 160 * scale) {
        final side = at.dx >= from.dx && from.dx + 150 * scale <= _ground.right ? 150 : -150;
        at = from + Offset(side.toDouble(), 26) * scale;
      }
    }
    moveToy(at);
  }

  void moveToy(Offset at) {
    if (!isOut) return;
    if (mode == CatMode.goingHome) mode = CatMode.playing;
    unlure();
    toy = _within(_reachable, at);
    // Led away from the pot, it forgets.
    if (_burnedFor case final last? when _far(last, toy!) > 60 * scale) _burnedFor = null;
    _idle = 0;
    _sinceToyMoved = 0;
  }

  void dropToy() {
    toy = null;
    _idle = 0;
  }

  /// Has the cat, when it is out, run to what is [at] this spot and leap on it.
  void lure(Offset at) {
    if (!isOut || at == _lure) return;
    moveToy(at);
    toy = null;
    _lure = at;
  }

  void unlure() {
    _lure = null;
    _catching = false;
  }

  /// Leaps onto the toy.
  void pounce() {
    final target = toy;
    if (mode != CatMode.playing || _inAir || lift > 0 || isDazed || _snacking || target == null) {
      return;
    }
    final landing = _beside(target);
    // Not through the table: it runs around that.
    if (_isFenced(position, landing)) return;
    _stuck = 0;
    _leap(landing, 0, _pounceTime, 30);
    _faceToward(target);
  }

  /// Back to its cushion, or with [plain] is there at once.
  void goHome({bool plain = false}) {
    toy = null;
    unlure();
    _stopSnacking();
    comeNear = false;
    act = Act.none;
    if (isHome) return;
    mode = CatMode.goingHome;
    asleep = false;
    if (plain) _settle();
  }

  void _settle() {
    mode = CatMode.resting;
    position = _perch;
    lift = 0;
    _air = 1;
    _dazed = _stuck = heat = 0;
    _velocity = Offset.zero;
    _poseSettled = false;
    _egg = 1;
  }

  /// A small movement, so a resting cat still looks alive.
  void fidget() => _moment = 0;

  void sleep() {
    asleep = sits;
    _poseSettled = false;
  }

  /// While the cat sits, its head follows a pointer that is [at] this far from
  /// its feet on screen.
  void watch(Offset? at) {
    if (!sits) return;
    if (at != null) asleep = false;
    _watched = at;
    _poseSettled = false;
  }

  Offset? _watched;

  void step(double elapsed) {
    // After a long pause, count the time but do not jump across the room.
    final dt = min(elapsed, 0.05);
    _clock += dt;
    _sinceToyMoved += elapsed;
    if (_moment < 1) _moment = min(1, _moment + dt / 0.9);
    if (_awake > 0) _awake = max(0, _awake - elapsed);

    if (mode == CatMode.playing) _idle += elapsed;
    if (heat > 0) heat = max(0, heat - dt / 2.4);
    if (_inAir) {
      _fly(dt);
    } else if (isDazed) {
      _dazed = max(0, _dazed - dt);
      _burnedFor = toy;
      _heading = _dizzyYaw;
    } else if (isStuck) {
      _struggle(dt);
    } else {
      _free = max(0, _free - dt);
      switch (mode) {
        case CatMode.resting:
          position = _perch;
        case CatMode.playing:
          if (_idle >= playTimeout) {
            goHome();
          } else {
            if (!_snacking && _smellsEgg) _snacking = true;
            _snacking ? _snack(dt) : _chase(dt);
            if (!_inAir && !isStuck && !_careful && _touchesPot) _burn();
          }
        case CatMode.goingHome:
          if (_walkTo(_perch, dt, 2)) _settle();
        case CatMode.errand:
          if (_there) {
            _slow(dt);
          } else if (_walkTo(_spot, dt, 3, hurry: 1.25)) {
            _arrive();
          }
      }
    }

    _blend(dt);
    notifyListeners();
  }

  // Errands: the cat goes somewhere for a reason of its own.

  Act act = Act.none;
  bool _there = false;
  Offset _spot = Offset.zero;
  double _facing = 0;
  VoidCallback? _onThere;

  /// Hungry or thirsty for a while: the eyes droop.
  bool weary = false;

  /// How close to the screen it has come, from 0 to 1.
  double near = 0;
  bool comeNear = false;

  double _toss = 0, _tossYaw = 0;
  bool get arrived => mode == CatMode.errand && _there;

  void send(
    Offset spot,
    double facing,
    Act then,
    VoidCallback onThere, {
    bool close = false,
    bool plain = false,
  }) {
    toy = null;
    unlure();
    _stopSnacking();
    asleep = false;
    _stuck = _dazed = 0;
    mode = CatMode.errand;
    _spot = spot;
    _facing = facing;
    act = then;
    _there = false;
    comeNear = close;
    _onThere = onThere;
    if (plain) {
      position = spot;
      lift = 0;
      _air = 1;
      near = close ? 1 : 0;
    }
  }

  /// The window has changed, and with it the place of the errand.
  void redirect(Offset spot) {
    if (mode != CatMode.errand) return;
    _spot = spot;
    if (_there) position = spot;
  }

  void _arrive() {
    _there = true;
    _velocity = Offset.zero;
    _heading = _facing;
    final then = _onThere;
    _onThere = null;
    then?.call();
  }

  /// Turns to the viewer, very pleased.
  void thank() {
    act = Act.please;
    _facing = 1.2;
  }

  /// Throws something toward [at].
  void toss(Offset at) {
    asleep = false;
    _awake = _wakeTime;
    _toss = 0.75;
    _tossYaw = View.onFloor(at - position).direction;
  }

  // Moving

  void _leap(Offset to, double high, double time, double arc) {
    _from = position;
    _to = to;
    _fromLift = lift;
    _toLift = high;
    _air = 0;
    _airTime = time;
    _arc = arc;
    _chasing = false;
    final way = View.onFloor(to - position);
    if (way.distance > 1) _heading = way.direction;
  }

  void _fly(double dt) {
    _air = min(1, _air + dt / _airTime);
    final t = _smooth(_air);
    position = Offset.lerp(_from, _to, t)!;
    lift = _fromLift + (_toLift - _fromLift) * t + 4 * _air * (1 - _air) * _arc * scale;
    if (_air < 1) return;
    position = _to;
    lift = _toLift;
    _velocity = Offset.zero;
  }

  /// Along the floor.
  static double _far(Offset from, Offset to) => View.onFloor(to - from).distance;

  /// Whether the cat minds the pot. Only a toy makes it forget, once.
  bool get _careful {
    return mode != CatMode.playing || toy == null || _snacking || _burnedFor != null;
  }

  /// Against the pot, or with a paw out for a toy in front of it.
  bool get _touchesPot {
    if (_far(position, _pot) < _potReach) return true;
    final target = toy;
    return target != null && !_chasing && _potSeen.contains(target);
  }

  /// Ouch: springs away from the pot, then stands there dizzy.
  void _burn() {
    final way = View.onFloor(position - _pot);
    final away = way.distance < 1 ? const Offset(0, 1) : way / way.distance;
    _velocity = Offset.zero;
    // Straight away from it, or to a side when the table is in the way.
    final landing =
        [0.0, 0.6, -0.6, 1.2, -1.2]
            .map((turn) => Offset.fromDirection(away.direction + turn, 80 * scale))
            .map((leap) => _clamp(position + View.fromFloor(leap)))
            .where((spot) => !_isFenced(position, spot))
            .firstOrNull ??
        position;
    _leap(landing, 0, 0.36, 46);
    heat = 1;
    _dazed = _dazeTime;
    _burnedFor = toy;
  }

  /// Passing close by the pan, or led to it.
  bool get _smellsEgg {
    final target = toy;
    if (_egg <= 0 || target == null) return false;
    return _far(position, _pan) < _panReach + 32 * scale ||
        !_chasing && _far(target, _pan) < _panReach * 1.3;
  }

  /// Walks to the free side of the pan and eats the egg, bite by bite.
  void _snack(double dt) {
    const side = Offset(0.96, -0.28);
    if (_eating == 0) {
      if (!_walkTo(_clamp(_pan + View.fromFloor(side * (47 * scale))), dt, 3)) return;
      _velocity = Offset.zero;
      // Goes on where it left off.
      _eating = (1 - _egg) * _bites * _biteTime;
    }
    _heading = (-side).direction;
    _eating += dt;
    _egg = min(_egg, max(0, 1 - (_eating / _biteTime).floor() / _bites));
    if (_eating > _bites * _biteTime + _relishTime) _stopSnacking();
  }

  void _stopSnacking() {
    _snacking = false;
    _eating = 0;
  }

  /// Where the way to [spot] meets the barbell, between its plates.
  Offset? _hurdleTo(Offset spot) {
    if (_bar case (final a, final b) when _free <= 0 && crosses(position, spot, a, b)) {
      double cross(Offset p, Offset q) => p.dx * q.dy - p.dy * q.dx;
      final way = spot - position, along = b - a;
      final t = -cross(a - position, way) / cross(along, way);
      return a + along * t.clamp(0.34, 0.65);
    }
    return null;
  }

  void _getStuck(Offset hurdle) {
    final (a, b) = _bar!;
    final along = View.onFloor(b - a);
    var over = Offset(-along.dy, along.dx) / along.distance;
    final way = View.onFloor(hurdle - position);
    if (over.dx * way.dx + over.dy * way.dy < 0) over = -over;
    _hurdle = hurdle;
    _across = over;
    _stuck = _stuckTime;
    _velocity = Offset.zero;
    _heading = over.direction;
  }

  void _struggle(double dt) {
    position = Offset.lerp(
      position,
      _hurdle - View.fromFloor(_across * (13 * scale)),
      _ease(dt * 12),
    )!;
    _stuck = max(0, _stuck - dt);
    if (isStuck) return;
    // Over it, or back down when the toy has moved to this side meanwhile.
    final (a, b) = _bar!;
    final target = toy;
    final back = target != null && !crosses(position, target, a, b);
    final landing = _clamp(_hurdle + View.fromFloor(_across * ((back ? -52 : 50) * scale)));
    // Too close to the edge to get all the way over: do not catch on it again.
    if (!back && !crosses(position, landing, a, b)) _free = 0.6;
    _leap(landing, 0, 0.42, 48);
  }

  /// A way past the pot for a careful cat.
  Offset _pastPot(Offset spot) {
    final way = View.onFloor(spot - position), pot = View.onFloor(_pot - position);
    if (way.distance < 1 || !pot.isFinite) return spot;
    final t = (way.dx * pot.dx + way.dy * pot.dy) / way.distanceSquared;
    if (t <= 0 || t >= 1) return spot;
    final off = way * t - pot;
    if (off.distance >= _potReach) return spot;
    final side = off.distance < 1 ? Offset(-way.dy, way.dx) / way.distance : off / off.distance;
    return position + View.fromFloor(pot + side * (_potReach * 1.3));
  }

  void _catch(Offset lure, double dt) {
    _idle = 0;
    if (_catching) {
      _slow(dt);
      _pressing += dt;
      if (_pressing < 0.4) return;
      goHome();
      onCaught?.call();
      return;
    }
    // Lands just below it, a paw's length to the side.
    final landing = lure + const Offset(-40, 60) * scale;
    if (!_walkTo(_clamp(landing + const Offset(-80, 50) * scale), dt, 8, hurry: 1.4)) return;
    _leap(landing, 0, _pounceTime, 30);
    _heading = -0.35;
    _catching = true;
    _pressing = 0;
  }

  void _chase(double dt) {
    final lure = _lure;
    if (lure != null) return _catch(lure, dt);
    final target = toy;
    if (target == null) {
      _slow(dt);
      return;
    }
    // Stop within paw's reach, and only set off again once the toy is clearly
    // away, or out of sight behind the cat.
    final gap = View.onFloor(target - position);
    if (gap.distance > 90 * scale || (gap.dy < 0 && gap.dx.abs() < 26 * scale)) _chasing = true;
    if (_chasing && !_walkTo(_beside(target), dt, 6)) return;
    _chasing = false;
    _slow(dt);
    _faceToward(target);
  }

  /// Returns whether the cat has arrived. Speeds are along the floor.
  bool _walkTo(Offset spot, double dt, double within, {double hurry = 1}) {
    if (_careful && _far(spot, _pot) < _potReach) {
      // As near as it dares.
      final way = View.onFloor(position - _pot);
      spot = _pot + View.fromFloor(way / max(1, way.distance) * (_potReach * 1.05));
    }
    final gap = View.onFloor(spot - position);
    if (gap.distance <= within) return true;
    var next = _around(spot);
    if (mode == CatMode.playing) next = _pastSolids(next);
    final hurdle = _hurdleTo(next);
    if (hurdle != null) {
      // Counting the step it is about to take, so that it never runs past.
      if (_far(position, hurdle) < 15 * scale + _velocity.distance * dt) {
        _getStuck(hurdle);
        return false;
      }
      next = hurdle;
    } else if (_careful) {
      next = _pastPot(next);
    }
    final way = View.onFloor(next - position);
    final speed = min(480 * scale, 60 + gap.distance * 3.6) * hurry;
    _velocity = Offset.lerp(_velocity, way / way.distance * speed, _ease(dt * 9))!;
    final move = _velocity * dt;
    var step = move.distance >= way.distance ? next : position + View.fromFloor(move);
    if (mode == CatMode.playing) step = _clamp(step);
    // Still turning, it would drift through the table: head the right way at once.
    if (lift == 0 && _isFenced(position, step) && !_isFenced(position, next)) {
      _velocity = way / way.distance * _velocity.distance;
      step = position + (next - position) * min(1, move.distance / way.distance);
    }
    position = step;
    _stride += move.distance / (11 * scale);
    _heading = way.direction;
    return false;
  }

  /// Whether the table stands between these.
  bool _isFenced(Offset from, Offset to) {
    final fence = _fence;
    return fence != null && crosses(from, to, fence.$1, fence.$2);
  }

  /// Where to go first on the way to [spot]: past the nearer end of the table
  /// when that is in between.
  Offset _around(Offset spot) {
    if (_fence case (final a, final b) when crosses(position, spot, a, b)) {
      final past = (b - a) / _far(a, b) * (30 * scale);
      double cost(Offset end) =>
          _far(position, end) +
          _far(end, spot) +
          (_ground.contains(end) ? 0 : 1e5) +
          (_clamp(end) == end ? 0 : 1e4);
      final left = a - past, right = b + past;
      return _clamp(cost(left) <= cost(right) ? left : right);
    }
    return spot;
  }

  void _slow(double dt) => _velocity = Offset.lerp(_velocity, Offset.zero, _ease(dt * 14))!;

  /// A spot within reach of [target] as seen from the cat. Never straight below
  /// it on screen, where the cat would hide the toy, and further off above it,
  /// where the toy would hide the face.
  Offset _beside(Offset target) {
    target = _outOf(target);
    final way = View.onFloor(target - position);
    final side = way.dx >= 0 ? 1.0 : -1.0;
    final toward = way.dy < -0.2 * way.dx.abs() || way.distance < 1
        ? Offset(side, 0.25) / const Offset(1, 0.25).distance
        : way / way.distance;
    final step = View.fromFloor(toward * ((_reach + 16 * max(0, toward.dy)) * scale));
    final near = target - step;
    final fits = near.dx >= _ground.left && near.dx <= _ground.right;
    final spot = _clamp(fits ? near : target + Offset(step.dx, -step.dy));
    // No need to get over the barbell for a toy on this side.
    if (_bar case (final a, final b)
        when crosses(position, spot, a, b) && !crosses(position, target, a, b)) {
      final below = step.dy.abs();
      return [
            near,
            target + Offset(-step.dx, below),
            target + Offset(step.dx, below),
          ].map(_clamp).where((other) => !crosses(position, other, a, b)).firstOrNull ??
          spot;
    }
    return spot;
  }

  /// Where to go for something in or on furniture: always in front of that, or
  /// behind it when there is no room in front, wherever the cat is. Else it would
  /// run from one side to the other.
  Offset _outOf(Offset target) {
    for (final solid in _solids) {
      if (!solid.contains(target)) continue;
      final front = solid.bottom <= _ground.bottom;
      return Offset(target.dx, front ? solid.bottom : solid.top);
    }
    return target;
  }

  void _faceToward(Offset target) {
    final way = View.onFloor(target - position);
    if (way.distance > 12 * scale) _heading = way.direction;
  }

  double _heading = _homeYaw;
  final _turning = _Swing(), _looking = _Swing(), _nodding = _Swing();

  /// Furniture on the floor, which the cat walks around.
  List<Rect> _solids = const [];

  /// The corner to run to first, when furniture is in the way to [spot].
  Offset _pastSolids(Offset spot) {
    bool blocked(Rect solid, Offset a, Offset b) =>
        crosses(a, b, Offset(solid.left, solid.top), Offset(solid.right, solid.bottom)) ||
        crosses(a, b, Offset(solid.left, solid.bottom), Offset(solid.right, solid.top));
    for (final solid in _solids) {
      final core = solid.inflate(-1);
      if (!blocked(core, position, spot)) continue;
      final out = solid.inflate(3);
      final corners =
          [
            Offset(out.left, out.top),
            Offset(out.right, out.top),
            Offset(out.left, out.bottom),
            Offset(out.right, out.bottom),
          ].where(
            (c) => _clamp(c) == c && _far(position, c) > 4 * scale && !blocked(core, position, c),
          );
      if (corners.isEmpty) continue;
      // Best is one from where the way is free.
      double way(Offset c) =>
          _far(position, c) + _far(c, spot) + (blocked(core, c, spot) ? 1e4 : 0);
      return corners.reduce((a, b) => way(a) <= way(b) ? a : b);
    }
    return spot;
  }

  Offset _clamp(Offset p) {
    var at = _within(_ground, p);
    for (final solid in _solids) {
      if (!solid.contains(at)) continue;
      final ways = [
        Offset(solid.left, at.dy),
        Offset(solid.right, at.dy),
        Offset(at.dx, solid.bottom),
        Offset(at.dx, solid.top),
      ].where((way) => _within(_ground, way) == way);
      if (ways.isEmpty) continue;
      at = ways.reduce((a, b) => (a - at).distance <= (b - at).distance ? a : b);
    }
    return at;
  }

  static Offset _within(Rect area, Offset p) =>
      Offset(p.dx.clamp(area.left, area.right), p.dy.clamp(area.top, area.bottom));

  // Appearance

  void _blend(double dt) {
    _toss = max(0, _toss - dt);
    near += ((comeNear ? 1 : 0) - near) * _ease(dt * 5);
    final wanted = _wantedPose();
    pose = Pose.lerp(pose, wanted, _ease(dt * (_inAir ? 18 : 12)));
    // Sitting, the cat minds the viewer.
    if (sits) _heading = _homeYaw;
    if (_toss > 0) _heading = _tossYaw;
    if (arrived && _toss <= 0) _heading = _facing;
    yaw = _turning.step(yaw, yaw + _turnBetween(yaw, _heading), dt);

    final head = Frame.turned(const V3(0, 0), yaw).at(pose.head);
    var wantedYaw = sits ? _homeHeadYaw : 0.0;
    var wantedPitch = _headUp;
    final V3? way;
    if (sits) {
      final focus = _awake > 0 ? (_table - position) / scale : _watched;
      final away = focus == null ? null : focus - View.project(head);
      // The pointer floats in front of the room, far enough that the face stays
      // in view.
      way = away == null ? null : V3(away.dx, -away.dy, max(130, away.dx.abs() * 0.8));
    } else {
      final target = toy;
      final spot = target == null ? null : View.onFloor((target - position) / scale);
      way = spot == null ? null : V3(spot.dx, 0, spot.dy) - head;
    }
    if (way != null) {
      wantedYaw = _turnBetween(yaw, atan2(way.z, way.x)).clamp(-1.1, 1.1);
      final flat = sqrt(way.x * way.x + way.z * way.z);
      wantedPitch = _headUp + atan2(way.y, max(flat, 60)).clamp(-0.45, 0.35);
    }
    if (asleep) wantedPitch = _headUp;
    if (_eating > 0) {
      wantedYaw = 0;
      wantedPitch = _relishes ? _headUp : 0;
    }
    if (arrived && act == Act.eat) wantedPitch = 0;
    if (isDazed) {
      wantedYaw = sin(_clock * 4.2) * 0.4;
      wantedPitch = _headUp;
    }
    headYaw = _looking.step(headYaw, wantedYaw, dt);
    headPitch = _nodding.step(headPitch, wantedPitch, dt);
    earTwitch = sits ? _pulse(_moment, 0.5, 0.9) : 0;

    _poseSettled =
        (pose.head - wanted.head).length < 0.2 &&
        (pose.lids - wanted.lids).abs() < 0.02 &&
        _turnBetween(yaw, _heading).abs() < 0.01 &&
        _turning.isStill &&
        _looking.isStill &&
        _nodding.isStill &&
        (headYaw - wantedYaw).abs() < 0.01 &&
        (headPitch - wantedPitch).abs() < 0.01;
  }

  /// Tipped up toward the viewer, so the face is easy to see from above.
  static const _headUp = 0.22;

  Pose _wantedPose() {
    final wag = sin(_clock * 5);
    if (_toss > 0 && !_inAir) return _toss > 0.5 ? Pose.crouch : Pose.swat;
    if (arrived) {
      switch (act) {
        case Act.eat:
          final dip = cos(_clock * 11);
          return Pose.eat.copyWith(
            head: Pose.eat.head + V3(dip * 2, 2 - dip * 3),
            tail: _swing(Pose.eat, wag * 10),
          );
        case Act.please:
          return Pose.sit.copyWith(lids: 1, tail: _swing(Pose.sit, wag * 10));
        case Act.ask:
          final paw = sin(_clock * 3.2) > 0.1 ? Pose.swat : Pose.sit;
          return paw.copyWith(
            foreNear: paw == Pose.swat ? const V3(27, 27, 9) : null,
            tail: _swing(paw, wag * 8),
          );
        case Act.none:
          return Pose.sit.copyWith(tail: _swing(Pose.sit, wag * 4));
        case Act.watch:
          return Pose.sit;
      }
    }
    if (sits) {
      if (asleep) return Pose.sleep;
      const base = Pose.sit;
      final flick = _pulse(_moment, 0, 0.8);
      if (weary) {
        return base.copyWith(
          head: base.head + const V3(3, -5),
          nod: 0.12,
          lids: 0.42 + 0.58 * _pulse(_moment, 0.1, 0.5),
          tail: _swing(base, flick * 6),
        );
      }
      return base.copyWith(lids: _pulse(_moment, 0.1, 0.35), tail: _swing(base, flick * 14));
    }
    if (_inAir) return _air > 0.82 && !_catching ? Pose.crouch : Pose.leap;
    if (_catching) return Pose.reach;
    if (isDazed) {
      // Sways in a circle.
      final sway = V3(cos(_clock * 4.2) * 3, 0, sin(_clock * 4.2) * 7);
      return Pose.sit.copyWith(
        chest: Pose.sit.chest + sway * 0.4,
        head: Pose.sit.head + sway,
        tail: Pose.lie.tail,
      );
    }
    if (isStuck) {
      final kick = sin(_clock * 24);
      return Pose.stuck.copyWith(
        hip: Pose.stuck.hip + V3(0, kick * 2, kick * 2),
        hindNear: Pose.stuck.hindNear + V3(kick * 6, max(0, kick) * 12),
        hindFar: Pose.stuck.hindFar + V3(-kick * 6, max(0, -kick) * 12),
        foreNear: Pose.stuck.foreNear + V3(kick * 3, -kick * 4),
        foreFar: Pose.stuck.foreFar + V3(-kick * 3, kick * 4),
        tail: _swing(Pose.stuck, kick * 8),
      );
    }

    if (_eating > 0) {
      if (_relishes) return Pose.sit.copyWith(lids: 1, tail: _swing(Pose.sit, wag * 10));
      // Down for a bite, up a little to chew.
      final dip = cos(_eating / _biteTime * 2 * pi);
      return Pose.eat.copyWith(
        head: Pose.eat.head + V3(dip * 2, -dip * 3),
        tail: _swing(Pose.eat, wag * 10),
      );
    }

    final speed = _velocity.distance;
    if (speed > 26) return _run(min(1, speed / (260 * scale)));
    if (mode == CatMode.playing && _idle > _drowsyAfter) {
      return Pose.lie.copyWith(lids: min(0.6, (_idle - _drowsyAfter) / 12));
    }
    final target = toy;
    if (target != null && _sinceToyMoved < 1.2) {
      final paw = sin(_clock * 13) > 0 ? Pose.swat : Pose.sit;
      return paw.copyWith(tail: _swing(paw, wag * 8));
    }
    // Watching the toy, about to go again.
    if (target != null && _sinceToyMoved < 3) {
      return Pose.crouch.copyWith(
        hip: Pose.crouch.hip + V3(0, 0, sin(_clock * 16) * 1.8),
        tail: _swing(Pose.crouch, wag * 7),
      );
    }
    return Pose.sit.copyWith(tail: _swing(Pose.sit, wag * 4));
  }

  Pose _run(double effort) {
    const base = Pose.stand;
    V3 foot(V3 at, double phase) {
      final angle = _stride + phase;
      final lift = max(0.0, cos(angle)) * (4 + 6 * effort);
      return at + V3(sin(angle) * (6 + 9 * effort), lift);
    }

    final bob = V3(0, sin(_stride * 2) * (1 + 2 * effort));
    final stretch = V3(4 * effort, -6 * effort);
    return Pose(
      hip: base.hip + bob,
      chest: base.chest - bob + V3(2 * effort, -2 * effort),
      head: base.head + stretch - bob * 0.6,
      hindNear: foot(base.hindNear, 0),
      hindFar: foot(base.hindFar, 0.7),
      foreNear: foot(base.foreNear, pi),
      foreFar: foot(base.foreFar, pi + 0.7),
      tail: _swing(
        base.copyWith(
          tail: (
            base.tail.$1 + V3(-4 * effort, 0),
            base.tail.$2 + V3(-10 * effort, -10 * effort),
            base.tail.$3 + V3(-24 * effort, -24 * effort),
          ),
        ),
        sin(_stride) * 6,
      ),
    );
  }

  (V3, V3, V3) _swing(Pose pose, double by) {
    final (a, b, tip) = pose.tail;
    return (a, b + V3(0, 0, by * 0.5), tip + V3(by * 0.3, by.abs() * 0.2, by));
  }
}

double _smooth(double t) => t * t * (3 - 2 * t);

double _ease(double amount) => 1 - exp(-amount);

/// Turns something that has weight: it gathers speed first, then slows down in
/// time, without going past.
class _Swing {
  static const _pull = 15.0;
  double _speed = 0;

  bool get isStill => _speed.abs() < 0.05;

  double step(double from, double to, double dt) {
    final gap = from - to, fade = exp(-_pull * dt);
    final push = _speed + gap * _pull;
    _speed = (_speed - push * _pull * dt) * fade;
    return to + (gap + push * dt) * fade;
  }
}

/// Rises from 0 to 1 and back while [t] goes from [start] to [end].
double _pulse(double t, double start, double end) {
  if (t <= start || t >= end) return 0;
  return sin((t - start) / (end - start) * pi);
}

/// The shorter way round from one heading to another.
double _turnBetween(double from, double to) => atan2(sin(to - from), cos(to - from));
