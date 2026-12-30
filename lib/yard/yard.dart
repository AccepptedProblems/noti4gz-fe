import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../platform/platform.dart' as platform;
import '../screens/sheet.dart';
import 'bubble.dart';
import 'cat.dart';
import 'ink.dart';
import 'layout.dart';
import 'life.dart';
import 'room.dart';
import 'yard_painter.dart';

/// The home screen's scene: the room of a cat, which tells the user what it needs
/// and brings the news as an apple on the table. Touching the apple opens the
/// notices. Touching the cat makes it chase the pointer. Its bowls are dragged to
/// the tap and to the bag of kibble in the cupboard. Touching the weights or the
/// cookware is for sharing a photo.
class Yard extends StatefulWidget {
  const Yard({
    super.key,
    required this.notices,
    required this.corner,
    required this.onCorner,
    required this.onActivity,
    this.busy = false,
    this.word,
    this.batterySaver = false,
    required this.newest,
    required this.unread,
    this.now,
  });

  /// What is in the window that the apple opens. Call the argument to close it.
  final Widget Function(VoidCallback close) notices;

  /// Shown in the top right corner.
  final Widget corner;

  /// The cat, led there, has caught what is in the corner.
  final VoidCallback onCorner;

  /// The weights or the cookware were touched.
  final ValueChanged<Activity> onActivity;

  /// Something in front of the room has the user's attention, so the cat asks for
  /// nothing.
  final bool busy;

  /// What the cat has to tell from the app.
  final Word? word;

  /// Draws the cat 30 times a second instead of as often as the screen can.
  final bool batterySaver;

  /// The latest notice; the cat brings an apple when there is a newer one.
  final Noti? newest;

  final int unread;

  /// Tells the time, for tests.
  final DateTime Function()? now;

  @override
  State<Yard> createState() => YardState();
}

class YardState extends State<Yard> with TickerProviderStateMixin {
  static const _playedKey = 'played_with_cat', _lifeKey = 'cat_life';
  static const _fidgetEvery = Duration(seconds: 5);
  static const _fidgetsBeforeSleep = 10;

  /// A little short of a 30th of a second, to be in time for the frame after it.
  static const _restBetweenFrames = Duration(milliseconds: 26);

  /// How far a finger moves before a touch on a bowl becomes a drag.
  static const _dragSlop = 6.0;

  @visibleForTesting
  late final life = CatLife(
    now: widget.now,
    onStir: _wake,
    onSave: (saved) => platform.writeValue(_lifeKey, saved).ignore(),
  );

  @visibleForTesting
  Cat get cat => life.cat;

  late final AnimationController _reading = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    reverseDuration: const Duration(milliseconds: 160),
  )..addStatusListener((_) => setState(() {}));

  /// Hears the Esc key while nothing smaller has the focus.
  final _keys = FocusNode(skipTraversal: true);

  final _stills = Stills();
  late final Ticker _ticker = createTicker(_tick);
  late final Timer _fidgets;
  Timer? _rest;
  Duration _last = Duration.zero;
  int _quiet = 0;
  int? _finger;

  /// The bowl under the finger, where that came down, and whether it has moved.
  (Dish, Offset)? _bowl;
  bool _dragging = false;

  static const _hint = Word('Chạm vào tôi để chơi cùng nhé!');

  /// The user has yet to find out that the cat plays.
  bool _new = false;
  String? _focused;
  late YardLayout _layout;
  late double _time;

  bool get _closed => _reading.isDismissed;
  DateTime get _now => (widget.now ?? DateTime.now)();
  static double _hourOf(DateTime now) => now.hour + now.minute / 60;

  @override
  void initState() {
    super.initState();
    _time = _hourOf(_now);
    life.count(widget.unread);
    cat.addListener(_onCat);
    cat.onCaught = () => widget.onCorner();
    _fidgets = Timer.periodic(_fidgetEvery, (_) => _fidget());
    _load();
  }

  Future<void> _load() async {
    Future<String?> read(String key) =>
        platform.readValue(key).catchError((Object _) => null as String?);
    final saved = await read(_lifeKey);
    final played = await platform.readValue(_playedKey).catchError((Object _) => 'unknown');
    if (!mounted) return;
    if (saved != null) life.restore(saved);
    _new = played == null;
    _tell();
    _check();
    _wake();
  }

  void _tell() => life.tell(widget.word ?? (_new ? _hint : null));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    life.calm = MediaQuery.disableAnimationsOf(context);
    // Hidden behind the settings, nobody plays: the cat is at its spot on return.
    final shown = TickerMode.valuesOf(context).enabled;
    if (!shown && cat.isOut) cat.goHome(plain: true);
    if (shown && !_inFront) _listen();
    _inFront = shown;
  }

  bool _inFront = false;

  /// Takes the keys back from what was in front of the room.
  void _listen() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _keys.requestFocus();
  });

  @override
  void didUpdateWidget(Yard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.busy && !widget.busy) _listen();
    _tell();
    final before = oldWidget.newest, now = widget.newest;
    if (before != null && now != null && now.id > before.id && !now.read) {
      _quiet = 0;
      life.bring(now.authorName, widget.unread);
    } else if (widget.unread != oldWidget.unread) {
      life.count(widget.unread);
    }
  }

  @override
  void dispose() {
    _fidgets.cancel();
    _rest?.cancel();
    _ticker.dispose();
    _reading.dispose();
    _keys.dispose();
    _stills.clear();
    cat.dispose();
    super.dispose();
  }

  // Frames run only while something moves: this window may stay open all day.

  void _wake() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = elapsed;
    life.step(dt);
    if (life.settled) {
      _ticker.stop();
    } else if (widget.batterySaver) {
      // Skipping the drawing is not enough: a frame costs something even when
      // nothing in it has changed. So ask for none.
      _ticker.muted = true;
      _rest = Timer(_restBetweenFrames, () {
        _ticker.muted = !TickerMode.valuesOf(context).enabled;
      });
    }
  }

  void _check() => life.check(free: _closed && !widget.busy && _bowl == null);

  void _fidget() {
    if (!TickerMode.valuesOf(context).enabled) return;
    final time = _hourOf(_now);
    if (time != _time) setState(() => _time = time);
    _check();
    if (!cat.sits || cat.asleep) return;
    _quiet++;
    if (life.calm) return;
    _quiet > _fidgetsBeforeSleep ? cat.sleep() : cat.fidget();
    _wake();
  }

  /// What this widget shows of the cat's life, which it is rebuilt for.
  Object? _shown;

  /// Whether the toy stands in for the mouse cursor.
  bool get _toyIsCursor =>
      _closed && cat.mode == CatMode.playing && cat.toy != null && !cat.eatsUnderToy;

  void _onCat() {
    if (cat.mode == CatMode.playing && _new) {
      _new = false;
      _tell();
      platform.writeValue(_playedKey, 'yes').ignore();
    }
    final shown = (
      cat.mode,
      _toyIsCursor,
      life.bubble,
      life.cupboard,
      life.water.full > 0.05,
      life.food.full > 0.1,
    );
    if (shown != _shown) setState(() => _shown = shown);
  }

  // The notices

  void _open() {
    if (_reading.isForwardOrCompleted) return;
    _quiet = 0;
    life.calm ? _reading.value = 1 : _reading.forward();
    life.read();
  }

  void _close() {
    if (!_reading.isForwardOrCompleted) return;
    _keys.requestFocus();
    _quiet = 0;
    life.calm ? _reading.value = 0 : _reading.reverse();
    life.doneReading();
  }

  // The weights and the cookware

  void _openActivity(Activity activity) {
    _quiet = 0;
    if (cat.isOut) {
      cat.goHome(plain: life.calm);
      _wake();
    }
    widget.onActivity(activity);
  }

  void _escape() {
    if (!_closed) {
      _close();
    } else if (cat.isOut) {
      cat.goHome(plain: life.calm);
      _wake();
    } else {
      life.putOff();
    }
  }

  // Pointer

  /// How far [at] is from the cat's feet, in the cat's own units.
  Offset _fromCat(Offset at) => (at - cat.position) / life.catScale;

  Rect get _catBody {
    final k = life.catScale;
    return Rect.fromLTRB(-50 * k, -100 * k, 50 * k, 10 * k).shift(life.feet);
  }

  void _play(Offset at) {
    _quiet = 0;
    _keys.requestFocus();
    life.play(at);
  }

  /// To play with a cat called without pointing anywhere.
  Offset get _beside => _layout.perch + Offset(150 * _layout.scale, 0);

  void _down(PointerDownEvent event) {
    if (!_closed || _bowl != null) return;
    final at = event.localPosition;
    for (final which in [Dish.food, Dish.water]) {
      final bowl = life.bowl(which);
      if (!bowl.isFilling && _layout.bowlArea(bowl.at).contains(at)) {
        _quiet = 0;
        _finger = event.pointer;
        _bowl = (which, at);
        _dragging = false;
        return;
      }
    }
    if (!(cat.isHome && _catBody.contains(at))) {
      if (_layout.appleArea.contains(at)) return _open();
      if (_layout.doorArea(open: life.cupboard).contains(at)) return life.toggleCupboard();
      if (life.cupboard && _layout.cupboardArea.contains(at)) return life.touchBag();
      if (_layout.tapArea.contains(at)) return life.touchTap();
      final activity = _layout.activityAt(at);
      if (activity != null) return _openActivity(activity);
    }
    _finger = event.pointer;
    _play(at);
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _finger) return;
    final at = event.localPosition;
    if (_bowl case (final which, final from)) {
      _dragging |= (at - from).distance > _dragSlop;
      if (_dragging) life.drag(which, at + const Offset(0, 8));
    } else if (cat.mode == CatMode.playing) {
      _layout.button.contains(at) ? _lure() : cat.moveToy(at);
    }
  }

  /// Leads a playing cat to the button in the corner.
  void _lure() {
    if (_closed && cat.mode == CatMode.playing) cat.lure(_layout.button.center);
  }

  void _up(PointerEvent event) {
    if (event.pointer != _finger) return;
    _finger = null;
    if (_bowl case (final which, _)) {
      _bowl = null;
      if (_dragging) {
        life.letGo(which);
      } else if (event is PointerUpEvent) {
        life.touchBowl(which);
      }
    }
  }

  void _hover(PointerHoverEvent event) {
    if (event.kind != PointerDeviceKind.mouse || !_closed) return;
    final at = event.localPosition;
    if (cat.sits) {
      _quiet = 0;
      cat.watch(_fromCat(at));
      _wake();
    } else if (cat.mode == CatMode.playing) {
      // On its way home, only a touch calls it back.
      cat.moveToy(at);
    }
  }

  void _leave() {
    if (!cat.sits) return;
    cat.watch(null);
    _wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return PopScope(
      canPop: _closed,
      onPopInvokedWithResult: (popped, _) {
        // Hidden behind the settings, going back is not about the notices.
        if (!popped && TickerMode.valuesOf(context).enabled) _close();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: LayoutBuilder(
          builder: (context, constraints) => _scene(constraints.biggest, padding),
        ),
      ),
    );
  }

  Widget _scene(Size size, EdgeInsets padding) {
    final layout = _layout = YardLayout(size, padding);
    life.arrange(layout);
    final toyIsCursor = _toyIsCursor;

    final room = MouseRegion(
      onExit: (_) => _leave(),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        onPointerHover: _hover,
        child: Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: RoomPainter(layout: layout, time: _time),
                ),
              ),
            ),
            Positioned.fill(
              child: MouseRegion(
                cursor: toyIsCursor ? SystemMouseCursors.none : MouseCursor.defer,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: YardPainter(
                      layout: layout,
                      life: life,
                      stills: _stills,
                      night: isNight(_time),
                    ),
                  ),
                ),
              ),
            ),
            if (_closed) ..._spots(layout),
          ],
        ),
      ),
    );

    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _escape},
      child: Focus(
        focusNode: _keys,
        includeSemantics: false,
        // Beside the room, so that touching the button is not touching the floor.
        child: Stack(
          children: [
            Positioned.fill(child: room),
            if (_closed)
              if (life.bubble case final bubble?)
                Positioned.fill(child: SpeechBubble(life, bubble, key: ObjectKey(bubble))),
            Positioned(
              top: padding.top + 8,
              right: padding.right + 8,
              child: MouseRegion(
                onEnter: (_) => _lure(),
                onExit: (_) => cat.unlure(),
                child: widget.corner,
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(child: CustomPaint(painter: FrontCatPainter(life))),
            ),
            if (!_closed) ..._window(layout),
          ],
        ),
      ),
    );
  }

  /// The notices, in one window that grows out of the apple.
  List<Widget> _window(YardLayout layout) {
    final size = layout.size, safe = layout.safe;
    final Rect area;
    if (size.width >= 760) {
      // Beside the table, so that the cat and its apple stay in sight.
      final left = max(12.0, layout.table.dx - 178 * layout.scale - 420);
      area = Rect.fromLTRB(left, safe.top + 24, left + 420, size.height - safe.bottom - 24);
    } else {
      area = Rect.fromLTRB(
        safe.left + 10,
        safe.top + 10,
        size.width - safe.right - 10,
        size.height - safe.bottom - 10,
      );
    }
    final from = layout.apple - area.center;
    return [
      FadeTransition(
        opacity: _reading,
        child: ModalBarrier(
          color: paper.withValues(alpha: 0.66),
          onDismiss: _close,
          semanticsLabel: 'Đóng thông báo',
        ),
      ),
      Positioned.fromRect(
        rect: area,
        child: ScaleTransition(
          scale: CurvedAnimation(
            parent: _reading,
            curve: Curves.easeOutBack,
            reverseCurve: Curves.easeIn,
          ),
          alignment: Alignment(from.dx / area.width * 2, from.dy / area.height * 2),
          child: FocusScope(
            autofocus: true,
            child: InFront(
              child: Sheet(
                seed: 31,
                width: 2.2,
                child: Material(
                  color: paper,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: RepaintBoundary(child: widget.notices(_close)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ];
  }

  /// Pointers are handled above; these serve keyboards and screen readers, and
  /// show what can be touched.
  List<Widget> _spots(YardLayout layout) => [
    for (final activity in Activity.values)
      _spot(
        layout.propsArea(activity).getBounds(),
        label: 'Gửi ảnh ${activity.label.toLowerCase()}',
        onTap: () => _openActivity(activity),
      ),
    _spot(
      layout.appleArea,
      label: widget.unread > 0
          ? 'Đọc thông báo, ${widget.unread} chưa đọc'
          : 'Xem lại thông báo cũ',
      name: 'apple',
      onTap: _open,
    ),
    _spot(
      layout.doorArea(open: life.cupboard),
      label: life.cupboard ? 'Đóng tủ hạt' : 'Mở tủ hạt',
      name: 'door',
      onTap: life.toggleCupboard,
    ),
    _spot(
      layout.bowlArea(layout.waterHome),
      label: life.water.full > 0.05 ? 'Lấy thêm nước cho mèo' : 'Bát nước cạn, lấy nước cho mèo',
      name: 'water',
      cursor: SystemMouseCursors.grab,
      onTap: () => life.fill(Dish.water),
    ),
    _spot(
      layout.bowlArea(layout.foodHome),
      label: life.food.full > 0.1 ? 'Bát hạt đang đầy' : 'Bát hạt trống, lấy hạt cho mèo',
      name: 'food',
      cursor: SystemMouseCursors.grab,
      onTap: () => life.fill(Dish.food),
    ),
    if (cat.isHome) _spot(_catBody, label: 'Chơi với mèo', onTap: () => _play(_beside)),
  ];

  Widget _spot(
    Rect area, {
    required String label,
    required VoidCallback onTap,
    String? name,
    MouseCursor cursor = SystemMouseCursors.click,
  }) {
    // The label of some changes while they keep the focus.
    final id = name ?? label;
    return Positioned.fromRect(
      key: ValueKey(id),
      rect: area,
      child: Semantics(
        container: true,
        button: true,
        label: label,
        onTap: onTap,
        child: FocusableActionDetector(
          mouseCursor: _toyIsCursor ? SystemMouseCursors.none : cursor,
          onShowFocusHighlight: (on) => setState(() => _focused = on ? id : null),
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => onTap()),
            // What Enter means in a browser.
            ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(onInvoke: (_) => onTap()),
          },
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: _focused == id ? Border.all(color: ink, width: 2) : null,
            ),
          ),
        ),
      ),
    );
  }
}
