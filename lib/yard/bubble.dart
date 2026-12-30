import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../screens/sheet.dart';
import 'ink.dart';
import 'life.dart';

/// What the cat says, in a balloon that stays over its head.
class SpeechBubble extends StatelessWidget {
  const SpeechBubble(this.life, this.bubble, {super.key});

  final CatLife life;
  final Bubble bubble;

  static const _beak = 13.0;

  @override
  Widget build(BuildContext context) => CustomSingleChildLayout(
    delegate: _OverHead(life, bubble),
    child: IgnorePointer(
      ignoring: !bubble.canWait && bubble.word?.yes == null,
      child: InFront(
        child: TweenAnimationBuilder(
          // Grows out of the cat's mouth.
          tween: Tween(begin: life.calm ? 1.0 : 0.6, end: 1.0),
          duration: const Duration(milliseconds: 130),
          builder: (context, size, child) =>
              Transform.scale(scale: size, alignment: Alignment.bottomCenter, child: child),
          child: CustomPaint(
            painter: _Balloon(life, bubble),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10 + _beak),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      bubble.text,
                      textWidthBasis: TextWidthBasis.longestLine,
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1.4,
                        fontWeight: FontWeight.w500,
                        color: ink,
                      ),
                    ),
                  ),
                  if (bubble.canWait || bubble.word?.yes != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          if (bubble.word?.yes case final yes?)
                            _button(yes, life.agree, filled: true),
                          if (bubble.canWait) _button('Để sau', life.putOff),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _button(String text, VoidCallback onTap, {bool filled = false}) => Sheet(
    seed: filled ? 1230 : 1220,
    child: Material(
      color: filled ? ink : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: filled ? paper : ink,
            ),
          ),
        ),
      ),
    ),
  );

  /// Where the balloon goes when it is of this [size], and where in it the beak ends.
  static (Offset, Offset) _place(CatLife life, Bubble bubble, Size size) {
    final layout = life.layout;
    final tip = life.head - Offset(0, 47 * life.catScale);
    final least = layout.safe.left + 8;
    final most = layout.size.width - layout.safe.right - size.width - 8;
    final left = max(least, min(most, tip.dx - size.width / 2));
    var top = max(layout.safe.top + 8, tip.dy - size.height);
    if (bubble.word != null) {
      // It may stay for long, so it must not hide what can be touched. There is
      // room on the wall above.
      final things = [
        layout.appleArea,
        for (final activity in Activity.values) layout.propsArea(activity).getBounds(),
      ];
      final area = Offset(left, top) & size;
      if (things.any((thing) => area.contains(thing.center))) {
        final above = things.map((thing) => thing.top).reduce(min) - size.height;
        top = max(layout.safe.top + 8, min(top, above));
      }
    }
    final beak = Offset(
      max(26, min(size.width - 26, tip.dx - left)),
      max(size.height, tip.dy - top),
    );
    return (Offset(left, top), beak);
  }
}

class _OverHead extends SingleChildLayoutDelegate {
  _OverHead(this.life, this.bubble) : super(relayout: life.cat);

  final CatLife life;
  final Bubble bubble;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(maxWidth: min(constraints.maxWidth - 16, 262.0));

  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      SpeechBubble._place(life, bubble, childSize).$1;

  @override
  bool shouldRelayout(_OverHead old) => false;
}

class _Balloon extends CustomPainter {
  _Balloon(this.life, this.bubble) : super(repaint: life.cat);

  final CatLife life;
  final Bubble bubble;

  @override
  void paint(Canvas canvas, Size size) {
    const r = 13.0;
    final w = size.width - 1, h = size.height - SpeechBubble._beak;
    final beak = SpeechBubble._place(life, bubble, size).$2;
    List<Offset> corner(double x, double y, double from) => [
      for (var i = 0; i <= 5; i++) Offset(x, y) + Offset.fromDirection(from + i * pi / 10, r),
    ];
    Pen(canvas, width: 1.9).round([
      ...corner(1 + r, 1 + r, pi),
      ...corner(w - r, 1 + r, pi * 1.5),
      ...corner(w - r, h - r, 0),
      Offset(beak.dx + 9, h),
      beak + const Offset(1, 0),
      Offset(beak.dx - 7, h),
      ...corner(1 + r, h - r, pi / 2),
    ], seed: 1210);
  }

  @override
  bool shouldRepaint(_Balloon old) => false;
}
