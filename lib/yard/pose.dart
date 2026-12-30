import 'dart:ui';

import 'rig.dart';

/// Where the cat's joints are in space, for a cat standing at the origin and
/// looking along x. "Near" is the side with positive z. The cat is about 100
/// units long. Poses blend by moving every joint; turning is separate.
class Pose {
  const Pose({
    required this.hip,
    required this.chest,
    required this.head,
    required this.hindNear,
    required this.hindFar,
    required this.foreNear,
    required this.foreFar,
    required this.tail,
    this.lids = 0,
    this.nod = 0,
  });

  final V3 hip, chest, head;
  final V3 hindNear, hindFar, foreNear, foreFar;

  /// Two control points and the tip.
  final (V3, V3, V3) tail;

  /// 0 is wide open, 1 is asleep.
  final double lids;

  /// How far the head tips forward, in radians.
  final double nod;

  static const stand = Pose(
    hip: V3(-16, 24),
    chest: V3(11, 25),
    head: V3(20, 50),
    hindNear: V3(-17, 0, 9),
    hindFar: V3(-17, 0, -9),
    foreNear: V3(12, 0, 8),
    foreFar: V3(12, 0, -8),
    tail: (V3(-38, 27), V3(-52, 45), V3(-42, 68)),
  );

  static const sit = Pose(
    hip: V3(-11, 16),
    chest: V3(3, 27),
    head: V3(8, 55),
    hindNear: V3(3, 0, 14),
    hindFar: V3(3, 0, -14),
    foreNear: V3(13, 0, 6),
    foreFar: V3(13, 0, -6),
    tail: (V3(-32, 2, 0), V3(-42, 2, 14), V3(-32, 6, 32)),
  );

  static const swat = Pose(
    hip: V3(-12, 16),
    chest: V3(4, 27),
    head: V3(9, 54),
    hindNear: V3(2, 0, 14),
    hindFar: V3(2, 0, -14),
    foreNear: V3(34, 24, 5),
    foreFar: V3(14, 0, -5),
    tail: (V3(-32, 4), V3(-46, 8, 4), V3(-50, 28, 8)),
  );

  /// Up on its hind legs, both front paws on something high.
  static const reach = Pose(
    hip: V3(-10, 18),
    chest: V3(9, 33),
    head: V3(6, 57),
    hindNear: V3(2, 0, 14),
    hindFar: V3(2, 0, -14),
    foreNear: V3(41, 62, 8),
    foreFar: V3(45, 66, -6),
    tail: (V3(-32, 4), V3(-46, 8, 4), V3(-50, 28, 8)),
  );

  /// Hanging over a bar by the chest, front paws dangling on the other side.
  static const stuck = Pose(
    hip: V3(-17, 27),
    chest: V3(12, 41),
    head: V3(23, 61),
    hindNear: V3(-18, 0, 11),
    hindFar: V3(-18, 0, -11),
    foreNear: V3(29, 21, 8),
    foreFar: V3(31, 23, -8),
    tail: (V3(-40, 34), V3(-52, 44), V3(-50, 62)),
  );

  /// Front low, with its nose down in a pan ahead.
  static const eat = Pose(
    hip: V3(-17, 24),
    chest: V3(8, 20),
    head: V3(25, 34),
    hindNear: V3(-16, 0, 10),
    hindFar: V3(-16, 0, -10),
    foreNear: V3(16, 0, 9),
    foreFar: V3(16, 0, -9),
    tail: (V3(-38, 30), V3(-50, 48), V3(-40, 66)),
    nod: 0.3,
  );

  static const crouch = Pose(
    hip: V3(-18, 24),
    chest: V3(11, 16),
    head: V3(24, 34),
    hindNear: V3(-17, 0, 10),
    hindFar: V3(-17, 0, -10),
    foreNear: V3(24, 0, 9),
    foreFar: V3(24, 0, -9),
    tail: (V3(-40, 30), V3(-54, 30), V3(-60, 44)),
  );

  static const leap = Pose(
    hip: V3(-18, 26),
    chest: V3(11, 31),
    head: V3(26, 51),
    hindNear: V3(-38, 10, 8),
    hindFar: V3(-35, 5, -8),
    foreNear: V3(35, 20, 7),
    foreFar: V3(38, 26, -7),
    tail: (V3(-42, 34), V3(-56, 42), V3(-70, 36)),
  );

  static const lie = Pose(
    hip: V3(-19, 15),
    chest: V3(10, 15),
    head: V3(20, 39),
    hindNear: V3(-6, 0, 15),
    hindFar: V3(-6, 0, -15),
    foreNear: V3(29, 0, 8),
    foreFar: V3(29, 0, -8),
    tail: (V3(-42, 4), V3(-58, 3, 4), V3(-58, 20, 8)),
  );

  static const sleep = Pose(
    hip: V3(-19, 15),
    chest: V3(9, 15),
    head: V3(23, 23),
    hindNear: V3(-6, 0, 15),
    hindFar: V3(-6, 0, -15),
    foreNear: V3(30, 0, 9),
    foreFar: V3(30, 0, -9),
    tail: (V3(-42, 4), V3(-54, 3, 12), V3(-42, 4, 28)),
    lids: 1,
    nod: 0.2,
  );

  Pose copyWith({
    V3? hip,
    V3? chest,
    V3? head,
    V3? hindNear,
    V3? hindFar,
    V3? foreNear,
    V3? foreFar,
    (V3, V3, V3)? tail,
    double? lids,
    double? nod,
  }) => Pose(
    hip: hip ?? this.hip,
    chest: chest ?? this.chest,
    head: head ?? this.head,
    hindNear: hindNear ?? this.hindNear,
    hindFar: hindFar ?? this.hindFar,
    foreNear: foreNear ?? this.foreNear,
    foreFar: foreFar ?? this.foreFar,
    tail: tail ?? this.tail,
    lids: lids ?? this.lids,
    nod: nod ?? this.nod,
  );

  static Pose lerp(Pose a, Pose b, double t) {
    V3 at(V3 p, V3 q) => V3.lerp(p, q, t);
    return Pose(
      hip: at(a.hip, b.hip),
      chest: at(a.chest, b.chest),
      head: at(a.head, b.head),
      hindNear: at(a.hindNear, b.hindNear),
      hindFar: at(a.hindFar, b.hindFar),
      foreNear: at(a.foreNear, b.foreNear),
      foreFar: at(a.foreFar, b.foreFar),
      tail: (at(a.tail.$1, b.tail.$1), at(a.tail.$2, b.tail.$2), at(a.tail.$3, b.tail.$3)),
      lids: lerpDouble(a.lids, b.lids, t)!,
      nod: lerpDouble(a.nod, b.nod, t)!,
    );
  }
}
