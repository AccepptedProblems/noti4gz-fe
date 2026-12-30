/// Các quy tắc của phòng mèo. Chạy sau mỗi lần sửa giao diện:
///
///     cd frontend && flutter test test/yard_rules_test.dart
///
/// Đổi quy tắc thì sửa ở đây trước, rồi mới sửa code. Tên test là quy tắc.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide View;
import 'package:w4gz_noti/models.dart';
import 'package:w4gz_noti/yard/cat.dart';
import 'package:w4gz_noti/yard/cat_painter.dart';
import 'package:w4gz_noti/yard/ink.dart';
import 'package:w4gz_noti/yard/layout.dart';
import 'package:w4gz_noti/yard/life.dart';
import 'package:w4gz_noti/yard/pose.dart';
import 'package:w4gz_noti/yard/props_painter.dart';
import 'package:w4gz_noti/yard/rig.dart' show View, crosses;
import 'package:w4gz_noti/yard/yard.dart';
import 'package:w4gz_noti/yard/yard_painter.dart';

const _sizes = {
  'cửa sổ nhỏ': Size(320, 480),
  'điện thoại': Size(390, 844),
  'máy tính': Size(1024, 768),
};

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    group('$name:', () => _rules(size));
  }
  group('hình vẽ:', _pictures);
}

/// Có bao nhiêu điểm mực trong [area].
int _inkIn(ByteData pixels, Size size, Rect area) {
  var count = 0;
  for (var y = area.top.ceil(); y < area.bottom.floor(); y++) {
    for (var x = area.left.ceil(); x < area.right.floor(); x++) {
      final i = (y * size.width.toInt() + x) * 4;
      if (pixels.getUint8(i + 3) > 128 && pixels.getUint8(i) < 120) count++;
    }
  }
  return count;
}

/// Các điểm ảnh của một hình vẽ quanh gốc tọa độ, rộng 240.
Future<ByteData> _picture(WidgetTester tester, void Function(Canvas) draw) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawColor(paper, BlendMode.src)
    ..translate(120, 160);
  draw(canvas);
  final picture = recorder.endRecording();
  return (await tester.runAsync(() async {
    final image = await picture.toImage(240, 240);
    return (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  }))!;
}

int _different(ByteData a, ByteData b) {
  var count = 0;
  for (var i = 0; i < a.lengthInBytes; i += 4) {
    if ((a.getUint8(i) - b.getUint8(i)).abs() > 60) count++;
  }
  return count;
}

void _pictures() {
  testWidgets('mèo màu hồng, có đốm sẫm', (tester) async {
    final cat = await _picture(tester, (canvas) => paintSphinx(canvas, Pose.sit, yaw: 1));
    var pink = 0, blotch = 0;
    for (var i = 0; i < cat.lengthInBytes; i += 4) {
      final red = cat.getUint8(i), warmth = red - cat.getUint8(i + 1);
      if (red > 230 && warmth > 30) pink++;
      if (red > 150 && red < 210 && warmth > 30) blotch++;
    }
    expect(pink, greaterThan(800));
    expect(blotch, greaterThan(150));
  });

  for (final (name, pose) in const [('ngồi', Pose.sit), ('đứng', Pose.stand), ('nằm', Pose.lie)]) {
    testWidgets('mèo $name xoay một vòng: không bộ phận nào nhảy hình đột ngột', (tester) async {
      Future<ByteData> at(double degrees) => _picture(
        tester,
        (canvas) => paintSphinx(canvas, pose, yaw: degrees * pi / 180, headPitch: 0.22),
      );
      const step = 2;
      final around = [for (var d = 0; d <= 360; d += step) await at(d.toDouble())];
      final changes = [
        for (var i = 0; i + 1 < around.length; i++) (_different(around[i], around[i + 1]), i),
      ]..sort((a, b) => b.$1.compareTo(a.$1));
      // Chỗ đổi nhiều nhất: chia đôi góc mãi. Chuyển động liền mạch thì phần đổi
      // co về 0, còn nhảy hình thì vẫn nguyên.
      for (final (_, i) in changes.take(25)) {
        var from = i * step.toDouble(), to = from + step;
        var a = around[i], b = around[i + 1];
        while (to - from > 0.01) {
          final half = (from + to) / 2, middle = await at(half);
          if (_different(a, middle) >= _different(middle, b)) {
            (to, b) = (half, middle);
          } else {
            (from, a) = (half, middle);
          }
        }
        expect(_different(a, b), lessThan(60), reason: 'ở góc ${from.toStringAsFixed(1)} độ');
      }
    });
  }

  testWidgets('nóng và choáng thì nhìn vào là thấy', (tester) async {
    Future<ByteData> cat({double heat = 0, double dizziness = 0}) => _picture(
      tester,
      (canvas) => paintSphinx(canvas, Pose.sit, yaw: 1, heat: heat, dizziness: dizziness),
    );
    final calm = await cat();
    expect(_different(calm, await cat(heat: 1)), greaterThan(60), reason: 'khói');
    expect(_different(calm, await cat(dizziness: 1)), greaterThan(150), reason: 'sao, mắt xoáy');
  });

  testWidgets('trứng trong chảo vơi dần theo từng miếng, hết thì chảo trống', (tester) async {
    Future<int> ink(double egg) async {
      final pan = await _picture(tester, (canvas) {
        final foot = View.project(Props.panFoot);
        canvas.translate(-foot.dx, -foot.dy);
        Props.paintPan(Pen(canvas, width: 1.9), egg: egg);
      });
      return _inkIn(pan, const Size(240, 240), const Rect.fromLTWH(107, 147, 26, 15));
    }

    final whole = await ink(1), half = await ink(0.5), none = await ink(0);
    expect(whole, greaterThan(half + 20));
    expect(half, greaterThan(none + 10));
    expect(none, 0);
  });
}

Noti _noti(int id) => Noti(
  id: id,
  sourceName: 'tán-gẫu',
  parentName: null,
  authorName: 'Hà',
  authorAvatar: '',
  content: 'Chào',
  url: '',
  mentioned: false,
  read: false,
  createdAt: DateTime(2026, 12, 30),
);

void _rules(Size size) {
  final layout = YardLayout(size, EdgeInsets.zero);
  final s = layout.scale;
  var settingsOpened = 0;
  final activities = <Activity>[];

  /// Đồng hồ trong phòng: bắt đầu lúc này rồi chạy theo thời gian của test.
  var start = DateTime(2026, 12, 30, 9);
  DateTime? zero;
  setUp(() {
    settingsOpened = 0;
    activities.clear();
    start = DateTime(2026, 12, 30, 9);
    zero = null;
  });

  Future<void> open(
    WidgetTester tester, {
    bool busy = false,
    bool batterySaver = false,
    int newest = 1,
    int unread = 1,
    bool played = true,
    Word? word,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    if (zero == null && played) {
      await const FlutterSecureStorage().write(key: 'played_with_cat', value: 'yes');
    }
    final from = zero ??= tester.binding.clock.now();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Roboto'),
        home: Scaffold(
          body: Yard(
            newest: _noti(newest),
            unread: unread,
            now: () => start.add(tester.binding.clock.now().difference(from)),
            notices: (close) => Align(
              alignment: Alignment.topRight,
              child: TextButton(onPressed: close, child: const Text('Đóng')),
            ),
            corner: const SizedBox.square(dimension: 40, key: ValueKey('cài đặt')),
            onCorner: () => settingsOpened++,
            onActivity: activities.add,
            busy: busy,
            word: word,
            batterySaver: batterySaver,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  CatLife lifeOf(WidgetTester tester) => tester.state<YardState>(find.byType(Yard)).life;
  Cat catOf(WidgetTester tester) => lifeOf(tester).cat;

  /// Để thời gian trôi từng khung hình.
  Future<void> run(WidgetTester tester, double seconds) async {
    for (var t = 0.0; t < seconds; t += 0.05) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Để yên một lúc lâu, không cần xem từng khung hình.
  Future<void> wait(WidgetTester tester, int seconds) async {
    for (var t = 0; t < seconds; t++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  /// Đợi mèo tới nơi, kể cả khi vướng nồi hay tạ giữa đường.
  Future<void> arrive(WidgetTester tester) async {
    final cat = catOf(tester);
    await run(tester, 0.5);
    for (var quiet = 0, i = 0; quiet < 10 && i < 300; i++) {
      await run(tester, 0.05);
      final busy =
          cat.isDazed || cat.isStuck || cat.isSnacking || cat.lift > 0 || cat.velocity.distance > 4;
      quiet = busy ? 0 : quiet + 1;
    }
  }

  Finder theCat() => find.bySemanticsLabel('Chơi với mèo');
  Finder theApple() => find.bySemanticsLabel(RegExp('Đọc thông báo|Xem lại thông báo'));
  final close = find.text('Đóng');
  Finder says(String words) => find.textContaining(words);
  final putOff = find.text('Để sau');

  void expectReading() => expect(close.hitTestable(), findsOneWidget, reason: 'phải đọc được tin');
  void expectWholeRoom() {
    expect(theApple(), findsOneWidget, reason: 'phải thấy cả phòng');
    expect(close, findsNothing);
  }

  Future<void> openNotices(WidgetTester tester) async {
    await tester.tapAt(tester.getCenter(theApple()));
    await run(tester, 3);
  }

  /// Kéo từ [from] tới [to] mà chưa thả tay.
  Future<TestGesture> drag(WidgetTester tester, Offset from, Offset to) async {
    final finger = await tester.startGesture(from);
    for (var i = 1; i <= 8; i++) {
      await finger.moveTo(Offset.lerp(from, to, i / 8)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    return finger;
  }

  Offset bowl(Dish which) =>
      layout.bowlArea(which == Dish.water ? layout.waterHome : layout.foodHome).center;

  Future<ByteData> pixelsOf(WidgetTester tester) async {
    final yard = tester.renderObject<RenderRepaintBoundary>(
      find
          .ancestor(
            of: find.byWidgetPredicate((w) => w is CustomPaint && w.painter is YardPainter),
            matching: find.byType(RepaintBoundary),
          )
          .first,
    );
    return (await tester.runAsync(() async {
      final image = await yard.toImage();
      return (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    }))!;
  }

  testWidgets('chạm vào quả táo: cửa sổ thông báo mở, mèo tới ngồi bên bàn', (tester) async {
    await open(tester);
    expectWholeRoom();
    await openNotices(tester);
    expectReading();
    expect(theApple(), findsNothing);
    expect((catOf(tester).position - layout.table).distance, lessThan(140 * s));
  });

  testWidgets('cửa sổ thông báo: màn hình hẹp thì rộng gần kín, màn hình rộng thì không che táo', (
    tester,
  ) async {
    await open(tester);
    await openNotices(tester);
    final window = tester.getRect(find.ancestor(of: close, matching: find.byType(ScaleTransition)));
    expect((Offset.zero & size).expandToInclude(window), Offset.zero & size);
    if (size.width < 760) {
      expect(window.width, greaterThan(size.width * 0.92));
    } else {
      expect(window.overlaps(layout.appleArea), isFalse);
    }
  });

  testWidgets('chạm ra ngoài cửa sổ thông báo thì đóng lại', (tester) async {
    await open(tester);
    await openNotices(tester);
    await tester.tapAt(Offset(3, size.height - 3));
    await run(tester, 6);
    expectWholeRoom();
    expect(catOf(tester).isHome, isTrue);
  });

  testWidgets('chạm vào mèo: chơi ngay', (tester) async {
    await open(tester);
    await tester.tapAt(tester.getCenter(theCat()));
    await tester.pump();
    expect(catOf(tester).mode, CatMode.playing);
    expectWholeRoom();
  });

  testWidgets('đang chơi mà quá 30 giây không ai chạm: mèo tự về nệm', (tester) async {
    await open(tester);
    await tester.tapAt(tester.getCenter(theCat()));
    await wait(tester, 29);
    expect(catOf(tester).mode, CatMode.playing);
    await run(tester, 7);
    expect(catOf(tester).isHome, isTrue);
    expectWholeRoom();
  });

  testWidgets('để yên thì mèo ngủ, không có gì tự mở ra, và không vẽ gì nữa', (tester) async {
    await open(tester);
    await wait(tester, 90);
    expect(catOf(tester).asleep, isTrue);
    expectWholeRoom();
    var frames = 0;
    catOf(tester).addListener(() => frames++);
    await wait(tester, 20);
    expect(frames, 0);
  });

  testWidgets('cầu theo chuột tới mọi mép màn hình, mèo đuổi theo mà không bị cắt đầu', (
    tester,
  ) async {
    await open(tester);
    final cat = catOf(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(theCat()));
    addTearDown(mouse.removePointer);
    await tester.tapAt(tester.getCenter(theCat()));
    for (final at in [
      const Offset(3, 3),
      Offset(size.width / 2, 3),
      Offset(3, size.height / 2),
      Offset(size.width / 2, size.height - 3),
      Offset(size.width - 3, size.height - 3),
    ]) {
      await mouse.moveTo(at);
      expect(cat.toy, at);
      await arrive(tester);
      expect(cat.toy, at);
      expect(cat.position.dy, greaterThan(95 * cat.scale), reason: 'cả tai phải trong màn hình');
      expect(cat.velocity.distance, lessThan(5), reason: 'mèo phải tới nơi rồi dừng');
    }
  });

  testWidgets('mèo chạy được tới mọi mép sàn', (tester) async {
    await open(tester);
    final cat = catOf(tester);
    await tester.tapAt(tester.getCenter(theCat()));
    // Nửa thân mèo, cộng tầm với của chân tới quả cầu.
    final near = 75 * cat.scale;
    for (final (at, gap) in [
      (Offset(size.width - 1, layout.plant.dy - 90 * s), () => size.width - cat.position.dx),
      (Offset(size.width * 0.72, size.height - 1), () => size.height - cat.position.dy),
      (Offset(size.width * 0.55, 1), () => cat.position.dy - layout.wall),
      (Offset(1, layout.perch.dy), () => cat.position.dx),
    ]) {
      cat.moveToy(at);
      await arrive(tester);
      expect(gap(), lessThan(near), reason: 'cầu ở $at');
    }
  });

  testWidgets('mèo chạy không để lại vệt phía sau', (tester) async {
    await open(tester);
    final cat = catOf(tester);
    await tester.tapAt(tester.getCenter(theCat()));
    cat.moveToy(Offset(size.width * 0.75, size.height * 0.78));
    await run(tester, 4);
    cat.moveToy(Offset(size.width * 0.35, size.height * 0.78));
    var seen = 0;
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (cat.velocity.distance < 170 * cat.scale) continue;
      seen++;
      final pixels = await pixelsOf(tester);
      final behind = Rect.fromCenter(
        center: cat.position + const Offset(80, -26) * cat.scale,
        width: 20 * cat.scale,
        height: 34 * cat.scale,
      ).intersect(Offset.zero & size);
      expect(_inkIn(pixels, size, behind), 0, reason: 'khung hình $i');
    }
    expect(seen, greaterThan(1), reason: 'phải thử lúc mèo chạy nhanh');
  });

  testWidgets('cầu thay cho con trỏ chuột nên không món đồ nào che mất cầu', (tester) async {
    await open(tester);
    final cat = catOf(tester);
    await tester.tapAt(tester.getCenter(theCat()));
    for (final toy in [
      layout.pot - const Offset(0, 14) * cat.scale,
      layout.table - const Offset(20, 8) * s,
      layout.sink - const Offset(30, 30) * s,
    ]) {
      cat.moveToy(toy);
      await tester.pump(const Duration(milliseconds: 50));
      final base = Rect.fromCenter(
        center: toy - Offset(0, cat.scale),
        width: 12 * cat.scale,
        height: 6 * cat.scale,
      );
      final ink = _inkIn(await pixelsOf(tester), size, base);
      expect(ink, greaterThan(base.width * base.height * 0.4), reason: '$toy');
    }
  });

  testWidgets('đụng nồi nước sôi: mèo bị nóng, nhảy lùi ra và choáng', (tester) async {
    await open(tester);
    final cat = catOf(tester);
    final pot = layout.pot;
    Future<int> burns(double seconds) async {
      var count = 0, before = cat.isDazed;
      for (var t = 0.0; t < seconds; t += 0.05) {
        await tester.pump(const Duration(milliseconds: 50));
        if (cat.isDazed && !before) count++;
        before = cat.isDazed;
        if (cat.isDazed) expect(cat.heat + cat.dizziness, greaterThan(0));
      }
      return count;
    }

    await tester.tapAt(tester.getCenter(theCat()));
    cat.moveToy(pot);
    expect(await burns(2.5), 1);
    expect(cat.isDazed, isTrue);
    expect((cat.position - pot).distance, greaterThan(60 * cat.scale), reason: 'phải lùi ra');
    expect(await burns(8), 0, reason: 'cầu còn ở đó thì mèo không dại lần nữa');
    expect(cat.isDazed, isFalse, reason: 'phải tỉnh lại');

    cat.moveToy(Offset(size.width * 0.5, size.height * 0.85));
    expect(await burns(4), 0);
    cat.moveToy(pot);
    expect(await burns(4), 1, reason: 'dẫn vào lần nữa thì lại nóng');
  });

  testWidgets('tạ và đồ nấu ăn luôn ở cạnh nhau, còn mèo thì không tự chạm tới nồi', (
    tester,
  ) async {
    final weights = layout.propsArea(Activity.training).getBounds();
    final cookware = layout.propsArea(Activity.cooking).getBounds();
    expect(weights.left - cookware.right, lessThan(30 * s));
    expect(weights.overlaps(cookware.inflate(30 * s)), isTrue);
    final cat = Cat();
    layout.arrange(cat);
    cat.play(layout.perch);
    // Chạy ngang chạy dọc quanh nồi, nhưng không dẫn vào chính cái nồi.
    for (final at in [
      layout.pot + const Offset(90, 40) * s,
      layout.pot + const Offset(20, 90) * s,
      layout.pot + const Offset(120, -10) * s,
      layout.pot + const Offset(-30, 80) * s,
      layout.pot + const Offset(60, 30) * s,
    ]) {
      cat.moveToy(at);
      for (var i = 0; i < 240; i++) {
        cat.step(1 / 60);
        expect(cat.isDazed, isFalse, reason: '$at');
      }
    }
  });

  testWidgets('đi qua thanh tạ: mèo bị mắc, phải nhảy mới qua được, và đáp cách xa nồi', (
    tester,
  ) async {
    final (a, b) = layout.bar;
    final middle = Offset.lerp(a, b, 0.5)!;
    final before = middle + const Offset(-30, 80) * s, behind = middle + const Offset(-40, -40) * s;
    final cat = Cat();
    layout.arrange(cat);
    cat.play(layout.perch);
    var crossed = 0, stuck = 0;
    void go(Offset at) {
      cat.moveToy(at);
      (crossed, stuck) = (0, 0);
      var inAir = false;
      for (var i = 0; i < 8 * 60; i++) {
        final last = cat.position;
        cat.step(1 / 60);
        if (cat.isStuck) stuck++;
        if (crosses(last, cat.position, a, b)) {
          crossed++;
          expect(cat.lift, greaterThan(20 * cat.scale), reason: 'phải nhảy qua');
          expect(stuck, greaterThan(20), reason: 'phải mắc trước đã');
        }
        if (inAir && cat.lift == 0) {
          final gap = View.onFloor(cat.position - layout.pot).distance;
          expect(gap, greaterThan(75 * s), reason: 'chỗ đáp');
        }
        inAir = cat.lift > 0;
        expect(cat.isDazed, isFalse);
      }
      expect(cat.isStuck, isFalse);
    }

    go(before);
    for (final to in [behind, before, behind, before]) {
      go(to);
      expect(crossed, 1, reason: 'tới $to');
    }
  });

  /// Dẫn mèo tới chảo và đợi nó ăn xong.
  Future<void> stealEgg(WidgetTester tester) async {
    final cat = catOf(tester);
    await tester.tapAt(tester.getCenter(theCat()));
    cat.moveToy(layout.pan);
    await arrive(tester);
  }

  testWidgets('dẫn mèo tới chảo: mèo ăn vụng, trứng mất dần rồi hết', (tester) async {
    await open(tester);
    final cat = catOf(tester);
    expect(cat.egg, 1);
    await tester.tapAt(tester.getCenter(theCat()));
    cat.moveToy(layout.pan);
    var before = 1.0, bites = 0;
    for (var t = 0.0; t < 8; t += 0.05) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(cat.egg, lessThanOrEqualTo(before), reason: 'trứng chỉ vơi đi');
      if (cat.egg < before) {
        bites++;
        expect(cat.isSnacking, isTrue);
        expect(cat.velocity.distance, lessThan(5), reason: 'phải đứng lại ăn');
      }
      before = cat.egg;
    }
    expect(bites, greaterThan(2), reason: 'ăn từng miếng');
    expect(cat.egg, 0);
    expect(cat.isSnacking, isFalse, reason: 'hết trứng thì chơi tiếp');
  });

  testWidgets('chảo hết trứng thì mèo không ăn nữa, về nệm thì trứng có lại', (tester) async {
    await open(tester);
    final cat = catOf(tester);
    await stealEgg(tester);
    cat.moveToy(Offset(size.width * 0.5, size.height * 0.8));
    await arrive(tester);
    cat.moveToy(layout.pan);
    for (var t = 0.0; t < 4; t += 0.05) {
      await tester.pump(const Duration(milliseconds: 50));
      expect((cat.isSnacking, cat.egg), (false, 0.0));
    }
    cat.goHome();
    await run(tester, 5);
    expect((cat.isHome, cat.egg), (true, 1.0));
    await stealEgg(tester);
    expect(cat.egg, 0);
  });

  testWidgets('mở thông báo lúc mèo đang ăn vụng: mèo đi ngay', (tester) async {
    await open(tester);
    final cat = catOf(tester);
    await tester.tapAt(tester.getCenter(theCat()));
    cat.moveToy(layout.pan);
    for (var i = 0; i < 200 && cat.egg == 1; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(cat.egg, inExclusiveRange(0, 1));
    await openNotices(tester);
    expect((cat.arrived, cat.isSnacking), (true, false));
  });

  testWidgets('tạ nhỏ không ảnh hưởng gì tới mèo', (tester) async {
    await open(tester);
    final cat = catOf(tester);
    final dumbbell = layout.dumbbell;
    await tester.tapAt(tester.getCenter(theCat()));
    // Từ phía dưới lên, để không gặp món nào khác.
    cat.moveToy(dumbbell + const Offset(70, 90) * cat.scale);
    await run(tester, 4);
    cat.moveToy(dumbbell);
    for (var t = 0.0; t < 4; t += 0.05) {
      await tester.pump(const Duration(milliseconds: 50));
      expect((cat.isDazed, cat.isStuck), (false, false));
    }
  });

  testWidgets('cầu để yên ở đâu thì mèo cũng tới nơi rồi dừng, không luẩn quẩn', (tester) async {
    for (var x = 0.02; x < 1; x += 0.08) {
      for (var y = 0.02; y < 1; y += 0.08) {
        final cat = Cat();
        layout.arrange(cat);
        cat.play(layout.perch);
        cat.moveToy(Offset(size.width * x, size.height * y));
        for (var i = 0; i < 12 * 30; i++) {
          cat.step(1 / 30);
        }
        for (var i = 0; i < 60; i++) {
          cat.step(1 / 30);
          expect(
            (cat.isDazed, cat.isStuck, cat.velocity.distance < 20, cat.lift),
            (false, false, true, 0.0),
            reason: 'cầu ở $x, $y',
          );
        }
        // Rồi về chỗ mà không bị bỏng.
        cat.goHome();
        for (var i = 0; i < 8 * 30; i++) {
          cat.step(1 / 30);
          expect(cat.isDazed, isFalse, reason: 'tự về từ $x, $y');
        }
        expect(cat.isHome, isTrue, reason: 'tự về từ $x, $y');
      }
    }
  });

  testWidgets('chạy, vồ hay nhảy lùi vì nóng, mèo không bao giờ xuyên qua bàn hay đồ đạc', (
    tester,
  ) async {
    for (var seed = 0; seed < 300; seed++) {
      final random = Random(seed);
      final cat = Cat();
      layout.arrange(cat);
      cat.play(layout.perch);
      for (var k = 0; k < 12; k++) {
        cat.moveToy(Offset(random.nextDouble() * size.width, random.nextDouble() * size.height));
        if (random.nextInt(3) == 0) cat.pounce();
        for (var i = 5 + random.nextInt(90); i > 0; i--) {
          final before = cat.position;
          cat.step(1 / 60);
          final (a, b) = layout.tableEdge;
          expect(crosses(before, cat.position, a, b), isFalse, reason: 'lượt $seed, $k');
          if (cat.lift > 0) continue;
          expect(
            layout.solids.any((solid) => solid.deflate(1).contains(cat.position)),
            isFalse,
            reason: 'lượt $seed, $k',
          );
        }
      }
    }
  });

  testWidgets('đổi cỡ cửa sổ lúc mèo đang ăn: mèo chạy lại chảo rồi mới ăn tiếp', (tester) async {
    final cat = Cat();
    final before = layout;
    before.arrange(cat);
    cat.play(before.perch);
    cat.moveToy(before.pan);
    for (var i = 0; i < 600 && cat.egg == 1; i++) {
      cat.step(1 / 60);
    }
    expect(cat.egg, inExclusiveRange(0, 1));
    final after = YardLayout(Size(size.width * 0.7, size.height * 0.9), EdgeInsets.zero);
    after.arrange(cat);
    var egg = cat.egg;
    for (var i = 0; i < 600 && cat.egg > 0; i++) {
      cat.step(1 / 60);
      if (cat.egg < egg) {
        expect((cat.position - after.pan).distance, lessThan(60 * cat.scale));
      }
      egg = cat.egg;
    }
    expect(cat.egg, 0);
  });

  testWidgets('đang chơi thì cầu thay con trỏ, cả khi ở trên tạ và đồ nấu', (tester) async {
    await open(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse, pointer: 1);
    await mouse.addPointer(location: Offset(size.width * 0.5, size.height * 0.9));
    addTearDown(mouse.removePointer);
    MouseCursor? cursor() => RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1);
    await tester.tapAt(tester.getCenter(theCat()));
    final cat = catOf(tester);
    for (final at in [
      Offset(size.width * 0.5, size.height * 0.85),
      layout.pot - Offset(0, 10 * layout.scale),
      layout.dumbbell,
    ]) {
      await mouse.moveTo(at);
      await run(tester, 0.2);
      expect(cat.toy, at);
      expect(cursor(), SystemMouseCursors.none, reason: 'cầu ở $at');
    }
    // Cầu ẩn đi lúc mèo ăn ngay dưới nó, và khi mèo về chỗ, nên phải thấy con trỏ.
    await mouse.moveTo(layout.pan);
    for (var i = 0; i < 300 && !cat.eatsUnderToy; i++) {
      await run(tester, 0.05);
    }
    await run(tester, 0.1);
    expect(cat.eatsUnderToy, isTrue);
    expect(cursor(), isNot(SystemMouseCursors.none));
    await arrive(tester);
    expect(cursor(), SystemMouseCursors.none);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await run(tester, 0.1);
    expect(cursor(), isNot(SystemMouseCursors.none));
  });

  testWidgets('dẫn cầu vào nút cài đặt: mèo chạy tới vồ nút, cài đặt mở', (tester) async {
    await open(tester);
    final cat = catOf(tester);
    final button = tester.getCenter(find.byKey(const ValueKey('cài đặt')));
    final (a, b) = layout.tableEdge;
    await tester.tapAt(tester.getCenter(theCat()));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset(size.width / 2, size.height * 0.8));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(button);

    var before = cat.position;
    var leapt = false;
    for (var i = 0; i < 160 && settingsOpened == 0; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      final now = cat.position;
      leapt |= cat.lift > 0;
      expect(crosses(before, now, a, b), isFalse, reason: 'mèo phải đi vòng qua bàn');
      before = now;
    }
    expect(leapt, isTrue, reason: 'mèo phải vồ');
    expect(settingsOpened, 1);
    await run(tester, 5);
    expect(settingsOpened, 1, reason: 'chỉ mở một lần');
  });

  testWidgets('kéo ngón tay vào nút cài đặt cũng gọi mèo tới vồ', (tester) async {
    await open(tester);
    final finger = await tester.startGesture(tester.getCenter(theCat()));
    await finger.moveTo(tester.getCenter(find.byKey(const ValueKey('cài đặt'))));
    await finger.up();
    await run(tester, 8);
    expect(settingsOpened, 1);
  });

  testWidgets('dẫn cầu ra khỏi nút trước khi mèo tới: cài đặt không mở', (tester) async {
    await open(tester);
    await tester.tapAt(tester.getCenter(theCat()));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.byKey(const ValueKey('cài đặt'))));
    addTearDown(mouse.removePointer);
    await run(tester, 0.3);
    await mouse.moveTo(Offset(size.width * 0.2, size.height * 0.9));
    await run(tester, 8);
    expect(settingsOpened, 0);
    expect(catOf(tester).mode, CatMode.playing);
  });

  testWidgets('mèo không chơi thì rê chuột qua nút cài đặt không có gì xảy ra', (tester) async {
    await open(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.byKey(const ValueKey('cài đặt'))));
    addTearDown(mouse.removePointer);
    await run(tester, 8);
    expect(settingsOpened, 0);
    expect(catOf(tester).isHome, isTrue);
  });

  testWidgets('có tin mới: mèo thảy táo vào đĩa, táo tới nơi thì số mới tăng', (tester) async {
    await open(tester);
    await wait(tester, 70);
    final life = lifeOf(tester);
    expect(life.cat.asleep, isTrue);
    await open(tester, newest: 2, unread: 2);
    expect(life.cat.asleep, isFalse, reason: 'có tin thì mèo dậy');
    expect((life.apples.length, life.unread), (1, 1));
    await run(tester, 1);
    expect((life.apples.length, life.unread), (0, 2));
    expect(says('Có tin mới từ Hà'), findsOneWidget);
    // Đọc ở máy khác thì táo đổi số ngay.
    await open(tester, newest: 2, unread: 0);
    expect(life.unread, 0);
  });

  testWidgets('đọc hết thông báo thì quả táo biến mất, có tin mới thì lại có táo', (tester) async {
    Future<int> red() async {
      final pixels = await pixelsOf(tester);
      var count = 0;
      for (var y = layout.appleArea.top.ceil(); y < layout.appleArea.bottom; y++) {
        for (var x = layout.appleArea.left.ceil(); x < layout.appleArea.right; x++) {
          final i = (y * size.width.toInt() + x) * 4;
          if (pixels.getUint8(i) > 170 && pixels.getUint8(i + 1) < 90) count++;
        }
      }
      return count;
    }

    await open(tester);
    await run(tester, 1);
    expect(await red(), greaterThan(200));
    await openNotices(tester);
    await open(tester, unread: 0);
    await run(tester, 1);
    await tester.tap(close);
    await run(tester, 1);
    expect(says('Đọc hết rồi'), findsOneWidget);
    await run(tester, 5);
    expect(await red(), 0);
    // Đĩa trống vẫn mở lại được thông báo cũ, nhưng không phải là vừa đọc xong tin mới.
    await openNotices(tester);
    expectReading();
    await tester.tap(close);
    await run(tester, 1);
    expect(says('Đọc hết rồi'), findsNothing);
    await run(tester, 5);
    await open(tester, newest: 2, unread: 1);
    await run(tester, 2);
    expect(await red(), greaterThan(200));
  });

  testWidgets('đang chơi mà có tin: táo vẫn tới đĩa, mèo vẫn chơi tiếp', (tester) async {
    await open(tester, unread: 0);
    await tester.tapAt(tester.getCenter(theCat()));
    await run(tester, 2);
    await open(tester, newest: 2, unread: 1);
    expect(lifeOf(tester).apples, hasLength(1));
    await run(tester, 2);
    expect((lifeOf(tester).unread, lifeOf(tester).fruit > 0.95), (1, true));
    expect(catOf(tester).mode, CatMode.playing);
  });

  testWidgets('đọc hết lúc quả táo còn đang bay: đĩa trống, mèo không báo tin mới', (tester) async {
    await open(tester, unread: 0);
    await open(tester, newest: 2, unread: 1);
    expect(lifeOf(tester).apples, hasLength(1));
    await open(tester, newest: 2, unread: 0);
    await run(tester, 2);
    final life = lifeOf(tester);
    expect((life.apples.length, life.unread, life.fruit < 0.02), (0, 0, true));
    expect(says('Có tin mới'), findsNothing);
  });

  testWidgets('nhiều tin tới cùng lúc: vài quả táo bay, số cuối vẫn đúng', (tester) async {
    await open(tester);
    for (var id = 2; id < 12; id++) {
      await open(tester, newest: id, unread: id);
    }
    expect(lifeOf(tester).apples.length, lessThan(5));
    await run(tester, 2);
    expect(lifeOf(tester).unread, 11);
  });

  // Đói

  /// Mở tủ, kéo bát hạt vào mà không thả tay.
  Future<TestGesture> feed(WidgetTester tester) async {
    await tester.tapAt(layout.doorArea(open: false).center);
    await run(tester, 0.6);
    expect(lifeOf(tester).cupboard, isTrue);
    return drag(tester, bowl(Dish.food), layout.cupboardArea.center);
  }

  testWidgets('8 giờ, 12 giờ, 18 giờ: mèo tới bát hạt xin ăn', (tester) async {
    for (final (hour, meal) in [(8, 'sáng'), (12, 'trưa'), (18, 'tối')]) {
      start = DateTime(2026, 12, 30, hour - 1, 59, 40);
      zero = null;
      await const FlutterSecureStorage().deleteAll();
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      await run(tester, 10);
      expect(says('Tôi đói'), findsNothing, reason: 'chưa tới $hour giờ');
      await run(tester, 18);
      expect(says('cho tôi ăn $meal'), findsOneWidget);
      expect(catOf(tester).arrived, isTrue);
      expect((catOf(tester).position - layout.foodHome).distance, lessThan(50 * s));
    }
  });

  testWidgets('chọn Để sau, hay mặc kệ: mèo về nệm, bữa đó không xin nữa', (tester) async {
    start = DateTime(2026, 12, 30, 7, 59, 58);
    for (final ignore in [false, true]) {
      zero = null;
      await const FlutterSecureStorage().deleteAll();
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      await run(tester, 8);
      expect(putOff.hitTestable(), findsOneWidget);
      if (!ignore) await tester.tap(putOff);
      await run(tester, ignore ? 18 : 6);
      expect(catOf(tester).isHome, isTrue);
      expect(lifeOf(tester).hungry, isTrue, reason: 'vẫn đói');
      expect(lifeOf(tester).longs, isTrue, reason: 'nghĩ tới đồ ăn');
      for (var i = 0; i < 100; i++) {
        await wait(tester, 5);
        expect(says('Tôi đói'), findsNothing);
      }
    }
  });

  testWidgets('vừa đói vừa khát: mèo xin một lần cho cả hai, chỉ gọi đúng món đang xin', (
    tester,
  ) async {
    for (final ignore in [false, true]) {
      // Mở app lúc 8 giờ 10: tới bữa sáng, mà bát nước cũng cạn rồi.
      start = DateTime(2026, 12, 30, 8, 10);
      zero = null;
      await tester.pumpWidget(const SizedBox());
      await const FlutterSecureStorage().write(
        key: 'cat_life',
        value: jsonEncode({
          'filled': DateTime(2026, 12, 30, 7).millisecondsSinceEpoch,
          'food': 0,
          'eaten': '2026-12-29 18',
        }),
      );
      await open(tester);
      await run(tester, 8);
      final life = lifeOf(tester);
      expect(says('Tôi vừa đói vừa khát'), findsOneWidget);
      expect(life.bagCall, greaterThan(0.9));
      expect(life.tapCall, lessThan(0.1), reason: 'đang xin ăn thì vòi nước không gọi');

      if (!ignore) await tester.tap(putOff);
      await run(tester, ignore ? 18 : 6);
      expect((life.cat.isHome, life.longs), (true, true));
      for (var i = 0; i < 140; i++) {
        await tester.pump(const Duration(seconds: 10));
        expect(putOff, findsNothing, reason: 'để yên cho người dùng một lúc');
      }
    }
  });

  testWidgets('vừa mở app, chưa chạm gì, nhấn Esc cũng là để sau', (tester) async {
    start = DateTime(2026, 12, 30, 7, 59, 58);
    await open(tester);
    await run(tester, 8);
    expect(putOff, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(says('tôi đợi được'), findsOneWidget);
  });

  testWidgets('xin nước thì chỉ vòi nước gọi, tủ hạt không gọi', (tester) async {
    await open(tester);
    final life = lifeOf(tester)
      ..hungry = true
      ..thirsty = true;
    life.water.full = 0;
    life.say('Hết nước mất rồi…', secs: 9, about: Dish.water);
    await run(tester, 2);
    expect(life.tapCall, greaterThan(0.9));
    expect(life.bagCall, lessThan(0.1));
  });

  // Lời nhắn của app

  testWidgets('lời nhắn của app: mèo giữ tới khi xong, chơi hay đọc tin xong lại nói', (
    tester,
  ) async {
    var yes = 0, later = 0;
    final word = Word(
      'Bạn chưa chọn kênh nào',
      yes: 'Chọn kênh',
      onYes: () => yes++,
      onLater: () => later++,
    );
    await open(tester, word: word);
    await wait(tester, 60);
    expect(says('chưa chọn kênh'), findsOneWidget);
    final words = tester.getRect(says('chưa chọn kênh')).expandToInclude(tester.getRect(putOff));
    expect((Offset.zero & size).expandToInclude(words), Offset.zero & size);
    for (final thing in [
      theApple(),
      for (final a in Activity.values) find.bySemanticsLabel('Gửi ảnh ${a.label.toLowerCase()}'),
    ]) {
      expect(words.contains(tester.getCenter(thing)), isFalse, reason: 'không che đồ trong phòng');
    }

    await tester.tapAt(tester.getCenter(theCat()));
    await run(tester, 3);
    expect(says('chưa chọn kênh'), findsNothing, reason: 'đang chơi thì thôi');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await run(tester, 6);
    expect(says('chưa chọn kênh'), findsOneWidget);

    await tester.tap(find.text('Chọn kênh'));
    await run(tester, 4);
    expect((yes, later), (1, 0));
    expect(says('chưa chọn kênh'), findsOneWidget, reason: 'chưa chọn thì vẫn nhắc');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect((yes, later), (1, 1), reason: 'Esc là để sau');

    await open(tester);
    await run(tester, 4);
    expect(says('chưa chọn kênh'), findsNothing);
    await wait(tester, 60);
    expect(lifeOf(tester).settled, isTrue);
  });

  testWidgets('có lời nhắn của app thì tới bữa mèo vẫn xin ăn, rồi nói lại', (tester) async {
    start = DateTime(2026, 12, 30, 7, 59, 40);
    await open(tester, word: const Word('Mất kết nối rồi'));
    await run(tester, 10);
    expect(says('Mất kết nối'), findsOneWidget);
    expect(putOff, findsNothing, reason: 'không có gì để trả lời');
    await run(tester, 18);
    expect(says('Tôi đói'), findsOneWidget);
    await tester.tap(putOff);
    await run(tester, 8);
    expect(says('Mất kết nối'), findsOneWidget);
  });

  testWidgets('chọn đồ trong phòng bằng phím Enter được như phím cách', (tester) async {
    await open(tester);
    for (final intent in const [ActivateIntent(), ButtonActivateIntent()]) {
      final spot = find.descendant(
        of: find.bySemanticsLabel('Gửi ảnh tập luyện'),
        matching: find.byType(DecoratedBox),
      );
      Actions.invoke(tester.element(spot.first), intent);
    }
    expect(activities, [Activity.training, Activity.training]);
  });

  testWidgets('tủ còn đóng thì kéo bát hạt vào không có hạt, mèo nhắc mở tủ', (tester) async {
    await open(tester);
    final finger = await drag(tester, bowl(Dish.food), layout.cupboardArea.center);
    await run(tester, 0.5);
    await finger.up();
    await run(tester, 0.6);
    expect(says('mở cửa tủ trước'), findsOneWidget);
    expect(lifeOf(tester).food.full, 0);
    expect(lifeOf(tester).food.at, layout.foodHome, reason: 'bát tự về chỗ');
  });

  testWidgets('mở tủ rồi kéo bát vào: chạm tới là có hạt, chưa cần thả tay; tủ tự đóng', (
    tester,
  ) async {
    await open(tester);
    final life = lifeOf(tester);
    final finger = await feed(tester);
    expect(life.food.isFilling, isTrue);
    await run(tester, 4.5);
    expect((life.food.full, life.food.at, life.cupboard), (1.0, layout.foodHome, false));
    await finger.up();
    await run(tester, 6);
    expect((life.food.full, life.cat.isHome), (1.0, true), reason: 'chưa tới bữa thì để dành');
  });

  testWidgets('đang đói mà có hạt: mèo ăn hết bát, cảm ơn rồi về nệm', (tester) async {
    start = DateTime(2026, 12, 30, 7, 59, 58);
    await open(tester);
    await run(tester, 8);
    final finger = await feed(tester);
    await finger.up();
    await run(tester, 9);
    expect(says('No căng bụng'), findsOneWidget);
    await run(tester, 7);
    final life = lifeOf(tester);
    expect((life.hungry, life.food.full, life.cat.isHome), (false, 0.0, true));
  });

  testWidgets('tới bữa mà trong bát còn hạt: mèo tự ăn, không xin', (tester) async {
    start = DateTime(2026, 12, 30, 7, 59, 20);
    await open(tester);
    await (await feed(tester)).up();
    for (var t = 0.0; t < 60; t += 0.5) {
      await run(tester, 0.5);
      expect(putOff, findsNothing);
    }
    final life = lifeOf(tester);
    expect((life.hungry, life.food.full), (false, 0.0));
  });

  // Khát

  testWidgets('mèo tự uống ở phút 10 và 20, không hỏi gì', (tester) async {
    await open(tester);
    final life = lifeOf(tester);
    for (final least in [0.5, 0.1]) {
      final before = life.water.full;
      for (var i = 0; i < 61; i++) {
        await tester.pump(const Duration(seconds: 10));
        expect(putOff, findsNothing);
      }
      await run(tester, 9);
      expect(life.water.full, inExclusiveRange(least, before));
      expect(life.cat.isHome, isTrue);
    }
  });

  testWidgets('sau 30 phút bát cạn: mèo ra mép dưới nhờ lấy nước và nhắc bạn uống', (tester) async {
    await open(tester);
    final life = lifeOf(tester);
    Future<void> untilAsked(int minutes) async {
      for (var i = 0; i < minutes * 6 && life.cat.act != Act.ask; i++) {
        await tester.pump(const Duration(seconds: 10));
      }
      // Tới nơi rồi mới nói.
      for (var i = 0; i < 100 && putOff.evaluate().isEmpty; i++) {
        await run(tester, 0.1);
      }
      await run(tester, 1);
    }

    await untilAsked(31);
    expect(life.water.full, 0);
    expect(says('bạn cũng uống một ly'), findsOneWidget);
    expect(size.height - life.cat.position.dy, lessThan(70 * s));
    // Mặc kệ thì nửa tiếng sau mới nhờ lại.
    await run(tester, 18);
    expect((life.cat.isHome, life.longs), (true, true));
    for (var i = 0; i < 140; i++) {
      await tester.pump(const Duration(seconds: 10));
      expect(putOff, findsNothing);
    }
    await untilAsked(8);
    expect(says('Hết nước'), findsOneWidget, reason: 'nhờ lại');
    // Kéo bát tới vòi: chạm tới là có nước.
    final finger = await drag(tester, bowl(Dish.water), layout.underTap);
    expect(life.water.isFilling, isTrue);
    await run(tester, 9);
    expect(says('Tới lượt bạn uống'), findsOneWidget);
    await finger.up();
    await run(tester, 6);
    expect((life.thirsty, life.cat.isHome), (false, true));
    expect(life.water.full, greaterThan(0.8));
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('chỉ chạm vào vòi, vào bát hay vào túi hạt thì không lấy được gì', (tester) async {
    await open(tester);
    final life = lifeOf(tester);
    await tester.tapAt(layout.doorArea(open: false).center);
    await run(tester, 0.6);
    for (final at in [
      layout.tapArea.center,
      bowl(Dish.water),
      bowl(Dish.food),
      layout.cupboardArea.center,
    ]) {
      await tester.tapAt(at);
      await run(tester, 0.3);
      expect(life.bubble, isNotNull, reason: 'phải có phản hồi ở $at');
      expect((life.isPouring, life.food.full), (false, 0.0));
    }
    expect(life.cat.isHome, isTrue);
  });

  testWidgets('kéo nhầm bát hoặc thả giữa phòng: mèo nói, bát về chỗ', (tester) async {
    await open(tester);
    final life = lifeOf(tester);
    for (final (which, to, words) in [
      (Dish.food, layout.underTap, 'Hạt ướt'),
      (Dish.water, layout.perch, 'Vòi nước ở'),
      (Dish.food, layout.perch, 'Túi hạt ở'),
    ]) {
      final finger = await drag(tester, bowl(which), to);
      expect(life.bowl(which).held, isTrue);
      await finger.up();
      await run(tester, 0.7);
      expect(says(words), findsOneWidget);
      expect(life.bowl(which).at, which == Dish.water ? layout.waterHome : layout.foodHome);
    }
  });

  testWidgets('đóng app một lúc rồi mở lại: nước cạn dần theo giờ, hạt vẫn còn', (tester) async {
    await open(tester);
    await (await feed(tester)).up();
    await run(tester, 6);
    for (final (minutes, water) in [(12, 0.55), (45, 0.0)]) {
      await tester.pumpWidget(const SizedBox());
      start = start.add(Duration(minutes: minutes));
      await open(tester);
      final life = lifeOf(tester);
      expect((life.food.full, life.water.full), (1.0, water));
    }
    await run(tester, 5);
    expect(says('Hết nước'), findsOneWidget);
  });

  testWidgets('lời của mèo luôn nằm trọn trong màn hình, cả khi chữ to', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester);
    final life = lifeOf(tester);
    for (final at in [
      Offset(3, layout.perch.dy),
      Offset(size.width - 3, layout.table.dy + 30 * s),
      Offset(size.width / 2, size.height - 3),
      Offset(size.width / 2, 3),
    ]) {
      life.cat.play(layout.perch);
      life.cat.moveToy(at);
      await arrive(tester);
      life.say(
        'Hết nước mất rồi… Kéo bát tới vòi giúp tôi, rồi bạn cũng uống một ly nhé!',
        about: Dish.water,
      );
      await run(tester, 0.3);
      final words = tester.getRect(says('Hết nước')).expandToInclude(tester.getRect(putOff));
      expect((Offset.zero & size).expandToInclude(words), Offset.zero & size, reason: '$at');
      expect(putOff.hitTestable(), findsOneWidget);
    }
  });

  testWidgets('còn rê chuột thì mèo còn chơi', (tester) async {
    await open(tester);
    await tester.tapAt(tester.getCenter(theCat()));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: layout.perch);
    addTearDown(mouse.removePointer);
    for (var i = 0; i < 5; i++) {
      await wait(tester, 12);
      await mouse.moveTo(layout.perch + Offset(i.isEven ? 3 : 0, 0));
    }
    expect(catOf(tester).mode, CatMode.playing);
  });

  testWidgets('đóng thông báo bằng chuột rồi rê tiếp, hay nhấn Esc rồi rê: mèo vẫn về chỗ', (
    tester,
  ) async {
    await open(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset(size.width * 0.5, size.height * 0.8));
    addTearDown(mouse.removePointer);
    Future<void> wander() async {
      for (var i = 0; i < 30; i++) {
        await mouse.moveTo(Offset(size.width * (0.3 + i / 100), size.height * 0.8));
        await run(tester, 0.05);
      }
      await run(tester, 5);
      expect(catOf(tester).isHome, isTrue);
      expectWholeRoom();
    }

    await openNotices(tester);
    await tester.tap(close);
    await wander();
    await tester.tapAt(tester.getCenter(theCat()));
    await mouse.moveTo(Offset(size.width * 0.7, size.height * 0.8));
    await run(tester, 2);
    expect(catOf(tester).mode, CatMode.playing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await wander();
  });

  Finder theProps(Activity activity) =>
      find.bySemanticsLabel('Gửi ảnh ${activity.label.toLowerCase()}');

  testWidgets('chạm vào tạ: gửi ảnh tập luyện; vào nồi, chảo: gửi ảnh nấu ăn', (tester) async {
    await open(tester);
    // Theo hình vẽ: đĩa tạ gần, đĩa tạ xa, tạ tay; nồi, chảo.
    for (final (activity, spots) in const [
      (Activity.training, [Offset(164, -45), Offset(70, -80), Offset(104, 15)]),
      (Activity.cooking, [Offset(2, -82), Offset(18, 15)]),
    ]) {
      for (final spot in spots) {
        activities.clear();
        await tester.tapAt(layout.propsSeen + spot * layout.scale);
        expect(activities, [activity], reason: '$spot');
      }
      expect(theProps(activity), findsOneWidget);
    }
    await run(tester, 2);
    expect(catOf(tester).isHome, isTrue, reason: 'không gọi mèo ra chơi');
    expectWholeRoom();
  });

  testWidgets('đang chơi mà chạm vào tạ: mèo về chỗ', (tester) async {
    await open(tester);
    await tester.tapAt(tester.getCenter(theCat()));
    await run(tester, 2);
    await tester.tapAt(layout.propsSeen + const Offset(164, -45) * layout.scale);
    await run(tester, 5);
    expect(activities, [Activity.training]);
    expect(catOf(tester).isHome, isTrue);
    expectWholeRoom();
  });

  testWidgets('đang gửi ảnh thì mèo không xin gì, gửi xong mới xin', (tester) async {
    start = DateTime(2026, 12, 30, 7, 59, 50);
    await open(tester, busy: true);
    await wait(tester, 60);
    expect(catOf(tester).isHome, isTrue);
    expect(putOff, findsNothing);
    await open(tester);
    await run(tester, 9);
    expect(says('Tôi đói'), findsOneWidget);
  });

  testWidgets('đang xem thông báo thì không chạm được vào tạ và đồ nấu', (tester) async {
    await open(tester);
    await openNotices(tester);
    for (final activity in Activity.values) {
      expect(theProps(activity), findsNothing);
    }
    await tester.tapAt(layout.propsSeen + const Offset(164, -45) * s);
    expect(activities, isEmpty);
  });

  testWidgets('đóng thông báo hoặc nhấn Esc: thấy lại cả phòng, mèo về chỗ', (tester) async {
    await open(tester);
    for (final leave in [
      () => tester.tap(close),
      () => tester.sendKeyEvent(LogicalKeyboardKey.escape),
    ]) {
      await openNotices(tester);
      await leave();
      await run(tester, 5);
      expect(catOf(tester).isHome, isTrue);
      expectWholeRoom();
    }
  });

  testWidgets('tắt hiệu ứng chuyển động: mèo và cửa sổ thông báo có mặt ngay', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(tester);
    await tester.tapAt(tester.getCenter(theApple()));
    await tester.pump();
    await tester.pump();
    expect(catOf(tester).arrived, isTrue);
    expectReading();

    await tester.tap(close);
    await run(tester, 0.3);
    expect(catOf(tester).isHome, isTrue);
    await tester.tapAt(tester.getCenter(theCat()));
    await run(tester, 2);
    expect(catOf(tester).mode, CatMode.playing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(catOf(tester).isHome, isTrue, reason: 'Esc lúc đang chơi cũng về ngay');
  });

  testWidgets('tiết kiệm pin: mèo chỉ còn 30 khung hình một giây, vẫn chạy nhanh như cũ', (
    tester,
  ) async {
    /// Mèo đuổi cầu trong một giây trên màn hình 120 Hz.
    Future<(int, Offset)> chase({required bool batterySaver}) async {
      await tester.pumpWidget(const SizedBox());
      await open(tester, batterySaver: batterySaver);
      final cat = catOf(tester);
      await tester.tapAt(Offset(size.width * 0.72, size.height * 0.8));
      var frames = 0;
      void count() => frames++;
      cat.addListener(count);
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(microseconds: 8333));
      }
      cat.removeListener(count);
      return (frames, cat.position);
    }

    final (smooth, there) = await chase(batterySaver: false);
    final (saving, here) = await chase(batterySaver: true);
    expect(smooth, greaterThan(110));
    expect(saving, inInclusiveRange(27, 31));
    expect((here - there).distance, lessThan(size.shortestSide * 0.05));
  });

  testWidgets('tiết kiệm pin: mèo vẫn chơi, về nệm và nghỉ hẳn như thường', (tester) async {
    await open(tester, batterySaver: true);
    await openNotices(tester);
    expectReading();
    await tester.tap(close);
    await run(tester, 5);
    await tester.tapAt(tester.getCenter(theCat()));
    await run(tester, 3);
    expect(catOf(tester).mode, CatMode.playing);
    // Đủ lâu để mèo tự về nệm rồi ngủ.
    await wait(tester, 150);
    expect(catOf(tester).asleep, isTrue);
    var frames = 0;
    catOf(tester).addListener(() => frames++);
    await wait(tester, 20);
    expect(frames, 0, reason: 'mèo ngủ thì không vẽ gì nữa');
  });

  testWidgets('bấm lung tung kiểu gì thì để yên một lúc mọi thứ cũng về chỗ', (tester) async {
    await open(tester);
    final life = lifeOf(tester);
    final random = Random(7);
    Offset anywhere() =>
        Offset(random.nextDouble() * size.width, random.nextDouble() * size.height);
    var filled = 0;
    for (var round = 0; round < 4; round++) {
      for (var i = 0; i < 25; i++) {
        switch (random.nextInt(6)) {
          case 0 when theApple().evaluate().isNotEmpty:
            await tester.tapAt(tester.getCenter(theApple()));
          case 1:
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          case 2:
            await tester.tapAt(layout.doorArea(open: life.cupboard).center);
          case 3:
            await (await drag(tester, bowl(Dish.food), layout.cupboardArea.center)).up();
          case 4:
            await (await drag(tester, bowl(Dish.water), anywhere())).up();
          default:
            await tester.tapAt(anywhere());
        }
        await run(tester, random.nextDouble() * 1.5);
        if (life.food.isFilling) filled++;
      }
      if (close.evaluate().isNotEmpty) await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await run(tester, 45);
      // Mèo còn thức thì thỉnh thoảng cựa mình.
      for (var i = 0; i < 30 && !life.settled; i++) {
        await run(tester, 0.1);
      }
      expectWholeRoom();
      expect((life.cat.isHome, life.settled), (true, true), reason: 'vòng $round');
      expect((life.water.at, life.food.at), (layout.waterHome, layout.foodHome));
    }
    expect(filled, greaterThan(0));
  });
}
