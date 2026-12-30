import 'dart:convert';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/animation.dart' show Curves;
import 'package:flutter/foundation.dart';

import 'cat.dart';
import 'layout.dart';
import 'rig.dart';

/// Something the app has to tell. The cat says it whenever it has nothing else to
/// say at home, for as long as it holds.
class Word {
  const Word(this.text, {this.yes, this.onYes, this.onLater});

  final String text;

  /// What the button says that does something about it.
  final String? yes;
  final VoidCallback? onYes, onLater;
}

/// What the cat says.
class Bubble {
  Bubble(this.text, this._left, {this.about, this.word});

  final String text;

  /// The bowl it asks the user to fill.
  final Dish? about;
  final Word? word;
  double _left;

  bool get asks => about != null;

  /// Whether the user can put it off.
  bool get canWait => asks || word?.onLater != null;
}

/// An apple on its way from the cat's paws to the plate.
class Apple {
  Apple(this.from, this.sender);

  final Offset from;
  final String sender;
  double way = 0;
}

enum Dish { water, food }

/// How far a bowl has got: at home or in hand, on its way somewhere, being filled.
class Bowl {
  Bowl(this.full);

  /// From 0 to 1.
  double full;
  Offset at = Offset.zero;
  bool held = false;

  /// From 0 to 1 while it is being filled, or null.
  double? filling;
  double _slide = 1, _before = 0;
  Offset _from = Offset.zero;

  bool get isFilling => filling != null;

  /// Under the tap or beside the bag, not just on its way there.
  bool get isThere => isFilling && _slide >= 1;
  bool get rests => !held && !isFilling && _slide >= 1;

  void _go() {
    held = false;
    _from = at;
    _slide = 0;
  }
}

/// The days of the cat: it gets hungry at mealtimes and thirsty in between, says
/// so, and brings the news as apples. Knows nothing about widgets. Tell it the
/// time with [check], and call [step] every frame until it is [settled].
class CatLife {
  CatLife({DateTime Function()? now, this.onStir, this.onSave}) : _now = now ?? DateTime.now {
    _filledAt = _now();
    _eaten = _meal(_filledAt).$1;
  }

  final DateTime Function() _now;

  /// Something is about to move, so frames are needed.
  final VoidCallback? onStir;

  /// Something changed that is worth keeping until the next time.
  final ValueChanged<String>? onSave;

  final cat = Cat();
  late YardLayout layout;

  /// Moves at once from place to place, for those who want no animations.
  bool calm = false;

  // Time

  static const _meals = {8: 'sáng', 12: 'trưa', 18: 'tối'};

  /// A full bowl of water lasts half an hour. The cat goes to drink by itself, and
  /// the third time only a last drop is left.
  static const _sipEvery = Duration(minutes: 10), _askEvery = Duration(minutes: 30);
  static const _levels = [1.0, 0.55, 0.18, 0.0];

  double get clock => _clock;
  double _clock = 0;

  /// The latest mealtime and which meal it is.
  static (String, String) _meal(DateTime now) {
    final hour = _meals.keys.where((h) => h <= now.hour).lastOrNull;
    final day = hour == null ? DateTime(now.year, now.month, now.day - 1) : now;
    return ('${day.year}-${day.month}-${day.day} ${hour ?? 18}', _meals[hour ?? 18]!);
  }

  // Needs

  final water = Bowl(1), food = Bowl(0);
  Bowl bowl(Dish which) => which == Dish.water ? water : food;

  bool hungry = false, thirsty = false;

  /// The last meal it has had, and the last one it has asked for.
  String? _eaten, _askedMeal;
  late DateTime _filledAt;
  DateTime? _askedWater;
  int _sips = 0;

  /// The cupboard with the kibble.
  bool cupboard = false;

  /// How far its door is open by now, and how much the tap and the cupboard call
  /// for a bowl, from 0 to 1.
  double door = 0, tapCall = 0, bagCall = 0;

  /// How much the apple still rocks, and for how long hearts still rise.
  double wobble = 0, hearts = 0;

  Bubble? bubble;
  Word? _word;
  final apples = <Apple>[];

  /// How many notices are unread, as the apple on the plate says. Once all are
  /// read there is no apple.
  int unread = 0;

  /// How much of the apple is there, from 0 to 1: it shrinks away when all is read.
  double fruit = 0;
  int _unreadSoon = 0;

  final _later = <(double, VoidCallback)>[];

  /// What the cat does next, unless it begins something else first.
  (double, VoidCallback)? _plan;
  bool _consuming = false;
  Offset Function() _errand = () => Offset.zero;

  /// Eating or drinking, which nothing interrupts.
  bool get isBusy => cat.mode == CatMode.errand && _consuming;
  bool get isPouring => water.isFilling || food.isFilling;

  /// Thinks of what it still lacks.
  bool get longs => (hungry || thirsty) && bubble == null && (cat.isHome || cat.isOut);

  /// Nothing left to animate, so frames can stop.
  bool get settled =>
      cat.settled &&
      (bubble?._left ?? double.infinity).isInfinite &&
      apples.isEmpty &&
      _later.isEmpty &&
      _plan == null &&
      !_hasWord &&
      water.rests &&
      food.rests &&
      wobble <= 0 &&
      (fruit - (unread > 0 ? 1 : 0)).abs() < 0.01 &&
      hearts <= 0 &&
      (door - (cupboard ? 1 : 0)).abs() < 0.01 &&
      tapCall < 0.01 &&
      bagCall < 0.01;

  // Kept until the next time

  void _save() => onSave?.call(
    jsonEncode({
      'filled': _filledAt.millisecondsSinceEpoch,
      'askedWater': _askedWater?.millisecondsSinceEpoch,
      'food': food.full,
      'eaten': _eaten,
      'askedMeal': _askedMeal,
    }),
  );

  /// Goes on from what was [saved] the last time, however long ago.
  void restore(String saved) {
    final Object? kept;
    try {
      kept = jsonDecode(saved);
    } on FormatException {
      return;
    }
    if (kept case {
      'filled': final int filled,
      'food': final num full,
      'eaten': final String eaten,
    }) {
      _filledAt = DateTime.fromMillisecondsSinceEpoch(filled);
      food.full = full.toDouble().clamp(0, 1);
      _eaten = eaten;
      if (kept case {'askedMeal': final String asked}) _askedMeal = asked;
      if (kept case {'askedWater': final int asked}) {
        _askedWater = DateTime.fromMillisecondsSinceEpoch(asked);
      }
      _sips = _sipsDue;
      water.full = _levels[_sips];
      thirsty = water.full <= 0;
    }
  }

  // Places

  /// Everything is somewhere else after a change of the window.
  void arrange(YardLayout to) {
    layout = to;
    to.arrange(cat);
    cat.redirect(_errand());
    for (final which in Dish.values) {
      final bowl = this.bowl(which);
      if (!bowl.held && !bowl.isFilling) bowl.at = _home(which);
    }
  }

  Offset _home(Dish which) => which == Dish.water ? layout.waterHome : layout.foodHome;
  Offset _source(Dish which) => which == Dish.water ? layout.underTap : layout.byBag;

  /// How large the cat is by now: it may have come close.
  double get catScale => layout.catScale * (1 + 0.42 * cat.near);
  Offset get feet => cat.position + View.project(V3(0, cat.lift));
  Offset get head =>
      feet + View.project(Frame.turned(const V3(0, 0), cat.yaw).at(cat.pose.head)) * catScale;

  // Telling

  void say(String text, {double secs = 4.5, Dish? about}) {
    bubble = Bubble(text, secs, about: about);
    onStir?.call();
  }

  /// Has the cat say [word] from now on, or no longer.
  void tell(Word? word) {
    if (word?.text == _word?.text) return;
    _word = word;
    if (bubble?.word != null) bubble = null;
    onStir?.call();
  }

  /// About to say what the app has to tell.
  bool get _hasWord => _word != null && bubble == null && _plan == null && cat.isHome;

  void _after(double secs, VoidCallback then) {
    _later.add((_clock + secs, then));
    onStir?.call();
  }

  /// Only if the cat has not begun something else by then.
  void _next(double secs, VoidCallback then) {
    _plan = (_clock + secs, then);
    onStir?.call();
  }

  /// Says how something is done, and brings back an open question afterwards.
  void _hint(String text) {
    if (isBusy) return;
    final open = bubble;
    say(text, secs: 2.4);
    if (open == null || !open.asks) return;
    final mine = bubble;
    _after(2.3, () {
      if (identical(bubble, mine)) bubble = open;
    });
  }

  void _go(
    Offset Function() spot,
    double facing,
    Act act,
    VoidCallback then, {
    bool close = false,
  }) {
    _plan = null;
    _consuming = act == Act.eat;
    _errand = spot;
    bubble = null;
    cat.send(spot(), facing, act, then, close: close, plain: calm);
    onStir?.call();
  }

  void _goHome() {
    _consuming = false;
    cat.goHome(plain: calm);
    onStir?.call();
  }

  void _ask(String text, Dish about) {
    say(text, secs: 14, about: about);
    _next(14, () {
      _letBe();
      _goHome();
    });
  }

  /// Not now. The cat stays hungry or thirsty, but does not insist.
  void putOff() {
    final said = bubble;
    if (said == null || !said.canWait) return;
    if (said.word case final word?) {
      word.onLater!();
      return say('Vâng, để sau nhé.', secs: 2.2);
    }
    _letBe();
    cat.act = Act.none;
    say('Vâng… tôi đợi được.', secs: 2.2);
    _next(1.8, _goHome);
  }

  /// Does something about what the app had to tell.
  void agree() {
    final word = bubble?.word;
    if (word == null) return;
    say('Vâng ạ!', secs: 1.6);
    word.onYes?.call();
  }

  /// Whoever has no time for one need has none for the other either.
  void _letBe() {
    final now = _now();
    if (hungry) _askedMeal = _meal(now).$1;
    if (water.full <= 0.05) _askedWater = now;
    _save();
  }

  // Hunger and thirst

  /// Looks at the time. Only a cat that is [free] to does something about it.
  void check({bool free = true}) {
    final now = _now();
    final (meal, name) = _meal(now);
    if (meal != _eaten) hungry = true;
    if (water.full <= 0.05 && water.rests) thirsty = true;
    if (!free || !cat.sits || (bubble?.asks ?? false) || !water.rests || !food.rests) return;
    if (hungry && food.full > 0.1) {
      say('Tới bữa $name rồi! Trong bát còn hạt, tôi ăn nhé.', secs: 2);
      return _next(1.4, _eat);
    }
    if (hungry && _askedMeal != meal) {
      _askedMeal = meal;
      _save();
      return _askForFood(name);
    }
    if (water.full <= 0.05) {
      if (_askedWater case final asked? when now.difference(asked) < _askEvery) return;
      return _askForWater();
    }
    if (_sipsDue > _sips) _sip();
  }

  int get _sipsDue =>
      (_now().difference(_filledAt).inSeconds ~/ _sipEvery.inSeconds).clamp(0, _levels.length - 1);

  void _askForFood(String meal) => _go(
    () => layout.foodHome + const Offset(6, -30) * layout.scale,
    pi / 2 - 0.15,
    Act.ask,
    () => _ask(
      thirsty
          ? 'Tôi vừa đói vừa khát… $_howToFeed cho tôi ăn $meal trước nhé!'
          : 'Tôi đói… $_howToFeed cho tôi ăn $meal với!',
      Dish.food,
    ),
  );

  String get _howToFeed => cupboard ? 'Kéo bát vào tủ' : 'Mở tủ dưới vòi nước';

  void _askForWater() {
    _askedWater = _now();
    _save();
    thirsty = true;
    _go(
      () => Offset(
        layout.size.width / 2,
        layout.size.height - layout.safe.bottom - 60 * layout.scale,
      ),
      pi / 2 - 0.12,
      Act.ask,
      () => _ask(
        'Hết nước mất rồi… Kéo bát tới vòi giúp tôi, rồi bạn cũng uống một ly nhé!',
        Dish.water,
      ),
      close: true,
    );
  }

  void _eat() {
    _go(() => layout.foodHome + const Offset(48, 1) * layout.scale, pi, Act.eat, () {
      say('Nhăm nhăm…', secs: 3.4);
      for (var i = 1; i <= 4; i++) {
        _after(i * 0.85, () => food.full = 1 - i / 4);
      }
      _next(3.6, () {
        hungry = false;
        _eaten = _meal(_now()).$1;
        _save();
        _thank('No căng bụng! Cảm ơn bạn nhé.', 3.6, hearts: 2.6);
      });
    });
  }

  void _drinkTo(double level, VoidCallback then) {
    _go(() => layout.waterHome + const Offset(-48, 1) * layout.scale, 0, Act.eat, () {
      say('Tóp tép, tóp tép…', secs: 2.6);
      final from = water.full;
      for (var i = 1; i <= 4; i++) {
        _after(i * 0.65, () => water.full = from + (level - from) * i / 4);
      }
      _next(2.9, () {
        _consuming = false;
        then();
      });
    });
  }

  /// Nothing is asked of the user for this.
  void _sip() {
    _sips = _sipsDue;
    _drinkTo(min(water.full, _levels[_sips]), () {
      if (water.full <= 0.05) return _askForWater();
      _thank('Đã khát!', 1.8);
    });
  }

  void _thank(String text, double secs, {double hearts = 0}) {
    _consuming = false;
    cat.thank();
    this.hearts = hearts;
    say(text, secs: secs + 0.2);
    _next(secs, _goHome);
  }

  // Filling the bowls

  void toggleCupboard() {
    if (food.isFilling) return;
    cupboard = !cupboard;
    onStir?.call();
    if (!cupboard || isBusy || food.full > 0.1) return;
    if (hungry && cat.arrived && cat.act == Act.ask) {
      return _ask('Thấy túi hạt rồi! Kéo bát vào tủ cho tôi nhé.', Dish.food);
    }
    _hint('Túi hạt ở trong này. Kéo bát vào là có hạt!');
  }

  /// Fills a bowl, as dragging it there does. Opens the cupboard first.
  void fill(Dish which) {
    final bowl = this.bowl(which);
    if (bowl.isFilling || isBusy) return;
    if (which == Dish.water && bowl.full >= 0.95 || which == Dish.food && bowl.full > 0.1) {
      return _hint('Bát còn đầy mà!');
    }
    if (which == Dish.food && !cupboard) {
      cupboard = true;
      return _after(0.5, () => fill(which));
    }
    bowl
      .._go()
      .._before = bowl.full
      ..filling = 0;
    onStir?.call();
    if (which == Dish.water ? thirsty : hungry) {
      _plan = null;
      say(which == Dish.water ? 'Nước tới rồi!' : 'Tiếng hạt kìa!', secs: 3);
    }
  }

  void _filled(Dish which) {
    final bowl = this.bowl(which);
    bowl
      ..full = 1
      ..filling = null
      .._go();
    if (which == Dish.water) {
      _filledAt = _now();
      _askedWater = null;
      _sips = 0;
      _after(0.55, () => thirsty ? _quench() : say('Đầy bát rồi, mát quá!'));
    } else {
      _after(0.5, () => cupboard = false);
      _after(0.55, () => hungry ? _eat() : say('Tôi chưa đói. Để dành tới bữa sau nhé!'));
    }
    _save();
  }

  /// After the user has brought water.
  void _quench() => _drinkTo(0.9, () {
    thirsty = false;
    _thank('Đã khát quá! Tới lượt bạn uống đấy nhé.', 4, hearts: 2.2);
  });

  /// The bowl in hand has done its work, and the finger has yet to let go.
  bool _spent = false;

  /// Moves a bowl to [at]. Reaching the tap or the bag is enough to fill it.
  void drag(Dish which, Offset at) {
    final bowl = this.bowl(which);
    if (_spent || bowl.isFilling || isBusy) return;
    final size = layout.size;
    bowl
      ..held = true
      .._slide = 1
      ..at = Offset(at.dx.clamp(20, size.width - 20), at.dy.clamp(80, size.height - 10));
    onStir?.call();
    final there = which == Dish.water
        ? bowl.full < 0.95 && layout.isAtTap(bowl.at)
        : bowl.full <= 0.1 && cupboard && layout.isAtBag(bowl.at);
    if (!there) return;
    _spent = true;
    fill(which);
  }

  void letGo(Dish which) {
    _spent = false;
    final bowl = this.bowl(which);
    if (!bowl.held) return;
    final wet = which == Dish.water;
    final atTap = layout.isAtTap(bowl.at), atBag = layout.isAtBag(bowl.at);
    if (wet ? atTap : atBag) {
      _hint(wet || bowl.full > 0.1 ? 'Bát còn đầy mà!' : 'Phải mở cửa tủ trước đã!');
    } else if (atTap) {
      _hint('Hạt ướt là tôi không ăn đâu!');
    } else if (atBag) {
      _hint('Bát này để đựng nước mà!');
    } else if ((bowl.at - _home(which)).distance > 60 * layout.scale) {
      _hint(wet ? 'Vòi nước ở góc trái kia mà!' : 'Túi hạt ở trong tủ dưới vòi nước mà!');
    }
    bowl._go();
    onStir?.call();
  }

  /// Touched but not dragged.
  void touchBowl(Dish which) => which == Dish.water
      ? _hint(
          water.full > 0.05
              ? 'Khát là tôi tự uống mà. Còn bạn, uống nước chưa?'
              : 'Kéo bát nước đặt vào chậu nhé!',
        )
      : _hint(
          food.full > 0.1
              ? 'Bát vẫn đầy mà. Tới bữa tôi ăn liền!'
              : cupboard
              ? 'Kéo bát hạt vào trong tủ nhé!'
              : 'Mở tủ dưới vòi nước trước nhé!',
        );

  void touchTap() =>
      _hint(water.full >= 0.95 ? 'Bát nước còn đầy mà!' : 'Kéo bát nước đặt vào chậu nhé!');

  void touchBag() => touchBowl(Dish.food);

  // News

  /// So many notices are unread, without any having just arrived.
  void count(int unread) {
    _unreadSoon = unread;
    if (apples.isEmpty) this.unread = unread;
    onStir?.call();
  }

  /// Brings something new [sender] wrote, which makes it [unread] in all.
  void bring(String sender, int unread) {
    _unreadSoon = unread;
    // With many at once, a few stand for the rest.
    if (calm || apples.length > 2) {
      if (apples.isEmpty) _landed(sender);
      return;
    }
    if (!isBusy) cat.toss(layout.table);
    apples.add(Apple(head + Offset(0, 26 * layout.catScale), sender));
    onStir?.call();
  }

  void _landed(String sender) {
    unread = _unreadSoon;
    // All read while it was in the air.
    if (unread == 0) return onStir?.call();
    fruit = 1;
    wobble = calm ? 0 : 1;
    if (!isBusy && bubble?.asks != true) say('Có tin mới từ $sender!', secs: 3.2);
    onStir?.call();
  }

  /// There was something new when the user opened the notices.
  bool _hadNews = false;

  /// The user reads the news, and the cat comes along.
  void read() {
    _hadNews = _unreadSoon > 0;
    if (isBusy) return;
    _go(() => layout.table + const Offset(-118, 42) * layout.scale, -0.35, Act.watch, () {});
  }

  void doneReading() {
    if (isBusy) return;
    say(
      _unreadSoon == 0
          ? _hadNews
                ? 'Đọc hết rồi! Trên đĩa không còn quả táo nào.'
                : 'Có tin mới tôi sẽ đặt táo lên đĩa nhé.'
          : 'Còn $_unreadSoon tin nữa, tôi để trên bàn nhé.',
      secs: 3.4,
    );
    _next(calm ? 0 : 2, _goHome);
  }

  // Playing

  void play(Offset at) {
    if (isBusy) return;
    if (cat.isOut) {
      cat
        ..moveToy(at)
        ..pounce();
    } else {
      _plan = null;
      say(
        thirsty
            ? 'Chơi thì chơi… mà tôi khát.'
            : hungry
            ? 'Chơi thì chơi… mà tôi đói.'
            : 'Chơi thôi!',
        secs: 2,
      );
      cat.play(at);
    }
    onStir?.call();
  }

  // Frames

  void step(double elapsed) {
    // After a long pause, go on from where it was.
    final dt = min(elapsed, 0.05);
    _clock += dt;
    final due = [
      for (final thing in _later)
        if (thing.$1 <= _clock) thing,
    ];
    _later.removeWhere(due.contains);
    for (final (_, then) in due) {
      then();
    }
    if (_plan case (final at, final then) when at <= _clock) {
      _plan = null;
      then();
    }

    if (bubble case final said? when (said._left -= dt) <= 0) bubble = null;
    hearts = max(0, hearts - dt);
    wobble = max(0, wobble - dt * 1.4);
    if (_hasWord) bubble = Bubble(_word!.text, double.infinity, word: _word);
    double toward(double from, bool on, double pace) {
      final to = on ? 1.0 : 0.0;
      return calm ? to : from + (to - from) * min(1, dt * pace);
    }

    // Only for the bowl it asks for: where something moves, the user looks.
    final about = bubble?.about;
    tapCall = toward(tapCall, water.held || about == Dish.water && water.full < 0.05, 8);
    bagCall = toward(bagCall, food.held || about == Dish.food && food.full < 0.1, 8);
    door = toward(door, cupboard, 9);
    fruit = toward(fruit, unread > 0, 9);

    for (final apple in [...apples]) {
      apple.way += dt / 0.75;
      if (apple.way < 1) continue;
      apples.remove(apple);
      _landed(apple.sender);
    }
    for (final which in Dish.values) {
      _fillStep(which, dt);
    }
    cat
      ..weary = (hungry || thirsty) && cat.isHome
      ..step(elapsed);
  }

  void _fillStep(Dish which, double dt) {
    final bowl = this.bowl(which);
    if (bowl._slide < 1) {
      bowl._slide = min(1, bowl._slide + dt / 0.45);
      final to = bowl.isFilling ? _source(which) : _home(which);
      bowl.at = Offset.lerp(bowl._from, to, Curves.easeInOut.transform(bowl._slide))!;
      return;
    }
    if (bowl.filling case final t?) {
      final now = bowl.filling = t + dt / (which == Dish.water ? 2 : 2.6);
      final by = which == Dish.water ? (now - 0.15) / 0.7 : (now - 0.35) / 0.4;
      bowl.full = max(bowl._before, by.clamp(0, 1));
      if (now >= 1) _filled(which);
    }
  }
}
