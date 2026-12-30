import 'dart:math';

import 'package:flutter/widgets.dart' hide View;

import '../models.dart';
import 'cat.dart';
import 'props_painter.dart';
import 'rig.dart';
import 'room.dart';
import 'things.dart';

/// Where everything stands in a room of a given size: the wall at the back with
/// its furniture, the training and cooking corner to the left, the table with the
/// news to the right, the cat's cushion in the middle, and its bowls at the front
/// next to the sink. All spots are where a thing touches the floor, as seen.
class YardLayout {
  YardLayout(this.size, this.safe) {
    final w = size.width, bottom = size.height - safe.bottom;
    final s = scale = min(w / 460, size.height / 540).clamp(0.62, 1.4);
    // Below the button in the corner.
    final top = safe.top + 56, tall = bottom - top;
    table = Offset(min(w * 0.79, w - safe.right - 70 * s), top + max(tall * 0.36, 118 * s));
    final corner = Offset(safe.left + max(w * 0.07, 40 * s), top + max(96 * s, tall * 0.4));
    props = V3(corner.dx, 0, View.onFloor(corner).dy);
    wall = min(top + tall * 0.24, corner.dy - 72 * s);
    perch = Offset(w * 0.47, top + tall * 0.6);
    final front = bottom - 32 * s;
    sink = Offset(max(w / 2 - 350 * s, safe.left + 62 * s), front);
    waterHome = Offset(w / 2 - 34 * s, front);
    foodHome = Offset(w / 2 + 34 * s, front);
    chair = Offset(w * 0.92, wall + 62 * s);
    lamp = Offset(w * 0.675, wall + 24 * s);
    plant = Offset(w - safe.right - 58 * s, bottom - 38 * s);
    ground = Rect.fromLTRB(
      safe.left + 30 * catScale,
      wall + 16 * s,
      max(w - safe.right - 30 * catScale, safe.left + 30 * catScale + 1),
      bottom - 6,
    );
    button = Rect.fromLTWH(w - safe.right - 56, safe.top, 56, 56);
  }

  final Size size;
  final EdgeInsets safe;
  late final double scale;

  /// Where the wall meets the floor.
  late final double wall;

  /// The spot that the weights and the cookware are placed from.
  late final V3 props;

  late final Offset table, perch, sink, waterHome, foodHome, chair, lamp, plant;

  /// Where the cat's feet can go. The toy goes anywhere.
  late final Rect ground;

  /// Around the button in the corner.
  late final Rect button;

  /// Room enough for a lamp, an armchair, a bookcase and a plant.
  bool get roomy => size.width >= 620;

  double get catScale => scale * 1.035;

  static Offset _seen(V3 floor) => View.fromFloor(Offset(floor.x, floor.z));

  Offset get propsSeen => _seen(props);
  Offset get pot => _seen(props + Props.potFoot * scale);
  Offset get pan => _seen(props + Props.panFoot * scale);
  Offset get dumbbell => _seen(props + Props.dumbbellFoot * scale);

  /// The ends of the barbell on the floor.
  (Offset, Offset) get bar =>
      (_seen(props + Props.barEnds.$1 * scale), _seen(props + Props.barEnds.$2 * scale));

  /// Whether [at] is on the viewer's side of the barbell.
  bool isBeforeBar(Offset at) {
    final (a, b) = bar;
    final along = b - a, way = at - a;
    return (along.dx * way.dy - along.dy * way.dx) * along.dx.sign > 0;
  }

  // Where to touch

  Path propsArea(Activity activity) =>
      Path()..addPolygon([for (final p in propsOutlines[activity]!) propsSeen + p * scale], true);

  Activity? activityAt(Offset p) =>
      Activity.values.where((a) => propsArea(a).contains(p)).firstOrNull;

  Offset get apple => table + appleSeat * scale;
  Rect get appleArea => _around(apple, 84, 84);
  Rect bowlArea(Offset bowl) => _around(bowl - Offset(0, 6 * scale), 64, 46);
  Rect get tapArea => _onSink(-56, -182, 56, -80);

  /// The door of the cupboard under the sink, which swings to the right.
  Rect doorArea({required bool open}) => open ? _onSink(50, -76, 92, 28) : _onSink(-14, -76, 54, 0);
  Rect get cupboardArea => _onSink(-14, -76, 50, 0);

  Rect _onSink(double l, double t, double r, double b) =>
      Rect.fromLTRB(l * scale, t * scale, r * scale, b * scale).shift(sink);

  Rect _around(Offset middle, double w, double h) =>
      Rect.fromCenter(center: middle, width: max(44, w * scale), height: max(44, h * scale));

  // The bowls

  /// Where a bowl stands under the tap, and where it stands to be filled with kibble.
  Offset get underTap => sink + underSpout * scale;
  Offset get byBag => sink + const Offset(-6, 7) * scale;
  Offset get bag => sink + bagInside * scale;

  bool isAtTap(Offset at) => (at - underTap).distance < 48 * scale;
  bool isAtBag(Offset at) => Rect.fromLTRB(
    bag.dx - 46 * scale,
    bag.dy - 66 * scale,
    bag.dx + 60 * scale,
    bag.dy + 30 * scale,
  ).contains(at);

  /// The width of the table on the floor.
  (Offset, Offset) get tableEdge => (table - Offset(60 * scale, 0), table + Offset(60 * scale, 0));

  /// Furniture that the cat cannot be in or behind.
  List<Rect> get solids {
    final s = scale;
    return [
      if (roomy) Rect.fromLTRB(chair.dx - 92 * s, 0, chair.dx + 92 * s, chair.dy + 10 * s),
      // As near to the pot as the cat goes by itself.
      Rect.fromLTRB(-1, 0, props.x + 58 * s, propsSeen.dy - 28 * s),
      Rect.fromLTRB(-1, sink.dy - 52 * s, sink.dx + 86 * s, size.height + 1),
    ];
  }

  /// Tells [cat] where everything is.
  void arrange(Cat cat) {
    final s = scale, pot = this.pot;
    cat.place(
      perch: perch,
      ground: ground,
      toyArea: Offset.zero & size,
      scale: catScale,
      table: table - Offset(0, 60 * s),
      fence: tableEdge,
      solids: solids,
      pot: pot,
      potReach: Props.potRadius * s + 24 * catScale,
      potSeen: Rect.fromLTRB(
        pot.dx - Props.potRadius * s,
        pot.dy - 42 * s,
        pot.dx + Props.potRadius * s,
        pot.dy + 16 * s,
      ),
      bar: bar,
      pan: pan,
      panReach: Props.panRadius * s,
    );
  }
}
