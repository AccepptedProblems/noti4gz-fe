import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:w4gz_noti/api.dart';
import 'package:w4gz_noti/app_state.dart';
import 'package:w4gz_noti/main.dart';
import 'package:w4gz_noti/models.dart';
import 'package:w4gz_noti/platform/alerts.dart';
import 'package:w4gz_noti/screens/notices.dart';
import 'package:w4gz_noti/screens/photo_composer.dart';
import 'package:w4gz_noti/yard/cat.dart';
import 'package:w4gz_noti/yard/yard.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class FakeSocket extends StreamChannelMixin<dynamic> implements WebSocketChannel {
  final incoming = StreamController<dynamic>();
  final sent = <dynamic>[];

  @override
  int? closeCode;
  @override
  String? get closeReason => null;
  @override
  String? get protocol => null;
  @override
  Future<void> get ready async {}
  @override
  Stream<dynamic> get stream => incoming.stream;
  @override
  late final WebSocketSink sink = _FakeSink(this);

  void emit(Map<String, dynamic> event) => incoming.add(jsonEncode(event));
}

class _FakeSink implements WebSocketSink {
  _FakeSink(this.socket);

  final FakeSocket socket;

  @override
  void add(dynamic data) => socket.sent.add(data);
  @override
  Future<void> close([int? code, String? reason]) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A single transparent pixel.
final pixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

/// What a HEIC photo starts with.
final heic = Uint8List.fromList([0, 0, 0, 24, ...ascii.encode('ftypheic'), 0, 0, 0, 0]);

class FakeBackend {
  int convertStatus = 200;
  Map<String, String?> posts = {'training': 'tập-luyện', 'cooking': 'nấu-ăn'};
  int postStatus = 204;

  /// How many photos the last post had.
  int photosSent = 0;

  /// When set, holds back the answer to a sent photo until completed.
  Completer<void>? postGate;

  /// What the photo picker gives; empty as when the user closes it.
  List<Uint8List> picked = [pixel];
  bool isMember = true;
  int meStatus = 200;
  String? categoryMode = 'all';
  final notifications = <Map<String, dynamic>>[];
  final calls = <String>[];
  final sockets = <FakeSocket>[];

  /// When set, holds back the notification list until completed.
  Completer<void>? gate;

  late final state = AppState(
    Api('http://test', client: MockClient(_handle)),
    connect: (_) {
      sockets.add(FakeSocket());
      return sockets.last;
    },
    pickPhotos: () async => picked,
    alertSupport: () => alerts,
  );

  AlertSupport alerts = AlertSupport.unsupported;

  Map<String, dynamic> noti(int id, {String content = 'Xin chào', bool mentioned = false}) => {
    'id': id,
    'sourceName': 'Leo rank tối thứ 6 với tên rất dài để thử tràn dòng',
    'parentName': 'tìm-đội',
    'authorName': 'Một cái tên hiển thị thật là dài',
    'authorAvatar': '',
    'content': content,
    'url': 'https://discord.com/channels/1/2/$id',
    'mentioned': mentioned,
    'read': false,
    'createdAt': DateTime.now().millisecondsSinceEpoch,
  };

  Future<http.Response> _handle(http.Request request) async {
    if (request.url.path == '/api/photos/jpeg') {
      calls.add('POST ${request.url.path} ${request.headers['content-type']}');
      return http.Response.bytes(pixel, convertStatus);
    }
    if (request.url.path.startsWith('/api/posts/')) {
      final body = utf8.decode(request.bodyBytes, allowMalformed: true);
      final caption = RegExp(r'name="caption"\r\n(?:.+\r\n)*\r\n(.*)\r\n').firstMatch(body)?[1];
      calls.add('POST ${request.url.path} $caption');
      photosSent = 'filename="photo"'.allMatches(body).length;
      await postGate?.future;
      return http.Response('', postStatus);
    }
    calls.add('${request.method} ${request.url.path} ${request.body}'.trim());
    http.Response json(Object body) => http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
    switch ((request.method, request.url.path)) {
      case ('GET', '/api/me'):
        if (meStatus != 200) return http.Response('{}', meStatus);
        return json({
          'guild': {'name': 'W4GZ', 'iconUrl': null},
          'member': isMember ? {'id': '1', 'name': 'Nam', 'avatarUrl': ''} : null,
          'posts': posts,
        });
      case ('GET', '/api/sources'):
        final effective = categoryMode ?? 'mute';
        return json({
          'sources': [
            {
              'id': '20',
              'type': 'category',
              'name': 'Cộng đồng',
              'parentId': null,
              'mode': categoryMode,
              'effective': effective,
            },
            {
              'id': '21',
              'type': 'channel',
              'name': 'tán-gẫu',
              'parentId': '20',
              'mode': null,
              'effective': effective,
            },
          ],
        });
      case ('GET', '/api/notifications'):
        final page = [...notifications];
        await gate?.future;
        return json({'notifications': page, 'unread': page.length});
      case ('PUT', '/api/subscriptions/20'):
        categoryMode = jsonDecode(request.body)['mode'];
        return http.Response('', 204);
      default:
        return http.Response('', 204);
    }
  }
}

void main() {
  late FakeBackend backend;

  setUp(() {
    backend = FakeBackend();
    FlutterSecureStorage.setMockInitialValues({'session': 'token'});
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 480);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(NotiApp(backend.state));
    await backend.state.start();
    await tester.pump();
    if (backend.sockets.isNotEmpty) backend.sockets.last.emit({'type': 'ready'});
    await tester.pumpAndSettle();
  }

  Cat catOf(WidgetTester tester) => tester.state<YardState>(find.byType(Yard)).cat;

  Finder apple() => find.bySemanticsLabel(RegExp('Đọc thông báo|Xem lại thông báo'));

  Future<void> openNotices(WidgetTester tester) async {
    await tester.tapAt(tester.getCenter(apple()));
    await tester.pumpAndSettle();
  }

  Iterable<String> deleted() => backend.calls.where((c) => c.startsWith('DELETE'));

  /// Lets time pass frame by frame.
  Future<void> play(WidgetTester tester, int milliseconds) async {
    for (var t = 0; t < milliseconds; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('without a session, asks to sign in', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    await open(tester);
    expect(find.text('Đăng nhập bằng Discord'), findsOneWidget);
    expect(backend.calls, isEmpty);
  });

  testWidgets('someone outside the server gets no feed and no connection', (tester) async {
    backend.isMember = false;
    await open(tester);
    expect(find.text('Bạn chưa ở trong server'), findsOneWidget);
    expect(backend.sockets, isEmpty);
  });

  testWidgets('an expired session goes back to sign-in, an outage does not', (tester) async {
    backend.meStatus = 500;
    await open(tester);
    expect(find.text('Không kết nối được'), findsOneWidget);
    backend.meStatus = 401;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Đăng nhập bằng Discord'), findsOneWidget);
  });

  testWidgets('shows live notifications in a small window with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    backend.notifications.add(backend.noti(1));
    await open(tester);
    await openNotices(tester);
    final socket = backend.sockets.single;
    expect(jsonDecode(socket.sent.single), {'type': 'auth', 'token': 'token'});

    socket.emit({
      'type': 'notification',
      'notification': backend.noti(2, content: 'Tin mới ' * 60, mentioned: true),
      'unread': 2,
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('Tin mới'), findsNothing);
    await tester.tap(find.text('1 tin mới'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tin mới'), findsOneWidget);
    expect(find.textContaining('Nhắc bạn', findRichText: true), findsOneWidget);
    expect(find.text('2'), findsOneWidget);

    socket.emit({'type': 'read', 'upToId': 2, 'unread': 0});
    socket.emit({
      'type': 'removed',
      'ids': [2],
      'unread': 0,
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('Tin mới'), findsNothing);
    expect(backend.state.notifications!.single.read, isTrue);
  });

  testWidgets('keeps a message that arrives during a refresh', (tester) async {
    await open(tester);
    backend.gate = Completer();
    final refresh = backend.state.refresh();
    backend.sockets.single.emit({
      'type': 'notification',
      'notification': backend.noti(5),
      'unread': 1,
    });
    await tester.pump();
    backend.gate!.complete();
    await refresh;
    expect(backend.state.notifications!.map((n) => n.id), [5]);
    expect(backend.state.unread, 1);
  });

  testWidgets('choosing a mode saves it; choosing it again changes nothing', (tester) async {
    backend.categoryMode = null;
    await open(tester);
    await openNotices(tester);
    await tester.ensureVisible(find.text('Chọn kênh'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chọn kênh'));
    await tester.pumpAndSettle();
    expect(find.text('Tắt'), findsNWidgets(2));

    await tester.tap(find.text('Cộng đồng'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tất cả tin nhắn'));
    await tester.pumpAndSettle();
    expect(find.text('Tất cả'), findsNWidgets(2));

    await tester.tap(find.text('Cộng đồng'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tất cả tin nhắn'));
    await tester.pumpAndSettle();
    expect(backend.calls.where((c) => c.contains('/subscriptions/')), [
      'PUT /api/subscriptions/20 {"mode":"all"}',
    ]);
  });

  testWidgets('being removed from the server clears the feed', (tester) async {
    backend.notifications.add(backend.noti(1));
    await open(tester);
    final socket = backend.sockets.single..closeCode = 4003;
    await socket.incoming.close();
    await tester.pumpAndSettle();
    expect(find.text('Bạn chưa ở trong server'), findsOneWidget);
    expect(backend.state.notifications, isNull);
  });

  testWidgets('reconnects after a dropped connection', (tester) async {
    await open(tester);
    await openNotices(tester);
    await backend.sockets.single.incoming.close();
    await tester.pump();
    expect(find.text('Đang kết nối lại…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(backend.sockets, hasLength(2));
    backend.sockets.last.emit({'type': 'ready'});
    await tester.pumpAndSettle();
    expect(find.text('Đang kết nối lại…'), findsNothing);
  });

  testWidgets('touching the apple opens the notices, and the cat comes along', (tester) async {
    await open(tester);
    expect(find.text('Chạm vào tôi để chơi cùng nhé!'), findsOneWidget);
    final cat = catOf(tester);
    await tester.tapAt(cat.position - const Offset(0, 20));
    await play(tester, 2500);
    expect(cat.mode, CatMode.playing);
    expect(find.text('Chạm vào tôi để chơi cùng nhé!'), findsNothing);
    await openNotices(tester);
    expect(find.text('W4GZ'), findsOneWidget);
    expect(cat.arrived, isTrue);
    await tester.tap(find.byTooltip('Đóng thông báo'));
    await tester.pumpAndSettle();
    expect(cat.isHome, isTrue);
    expect(find.byType(Notices), findsNothing);
  });

  testWidgets('a new message flies to the plate as an apple', (tester) async {
    backend.notifications.add(backend.noti(1));
    await open(tester);
    final life = tester.state<YardState>(find.byType(Yard)).life;
    expect((life.unread, life.apples.length), (1, 0));
    backend.sockets.single.emit({
      'type': 'notification',
      'notification': backend.noti(2),
      'unread': 2,
    });
    await play(tester, 200);
    expect((life.unread, life.apples.length), (1, 1));
    await play(tester, 1500);
    expect((life.unread, life.apples.length), (2, 0));
    expect(find.textContaining('Có tin mới từ'), findsOneWidget);

    // Read somewhere else.
    backend.sockets.single.emit({'type': 'read', 'upToId': 2, 'unread': 0});
    await tester.pumpAndSettle();
    expect(life.unread, 0);
  });

  testWidgets('a notice can be removed', (tester) async {
    backend.notifications.add(backend.noti(1));
    await open(tester);
    await openNotices(tester);
    await tester.tap(find.byTooltip('Xóa thông báo'));
    await tester.pumpAndSettle();
    expect(backend.state.notifications, isEmpty);
    expect(deleted(), isEmpty, reason: 'may still be put back');
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(deleted(), ['DELETE /api/notifications/1']);
  });

  testWidgets('a removed notice can be put back where it was', (tester) async {
    backend.notifications.addAll([backend.noti(3), backend.noti(2), backend.noti(1)]);
    await open(tester);
    await openNotices(tester);
    for (final first in [true, false]) {
      final remove = find.byTooltip('Xóa thông báo');
      await tester.tap(first ? remove.first : remove.at(1));
      await tester.pumpAndSettle();
      // The backend still has it and counts it.
      await backend.state.refresh();
      await tester.pumpAndSettle();
      expect((backend.state.notifications!.length, backend.state.unread), (2, 2));
      await tester.tap(find.text('Hoàn tác'));
      await tester.pumpAndSettle();
      expect(backend.state.notifications!.map((n) => n.id), [3, 2, 1]);
      expect(backend.state.unread, 3);
      expect(find.textContaining('tin mới'), findsNothing, reason: 'it is not news');
    }
    await tester.pump(const Duration(seconds: 6));
    expect(deleted(), isEmpty);

    // The next one takes the place of the offer to undo, not of the deletion.
    await tester.tap(find.byTooltip('Xóa thông báo').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Xóa thông báo').first);
    await tester.pumpAndSettle();
    expect(deleted(), ['DELETE /api/notifications/3']);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(deleted(), hasLength(2));
    expect(backend.state.notifications!.single.id, 1);
  });

  testWidgets('news waits while the notices are read, so nothing moves', (tester) async {
    backend.notifications.addAll([for (var i = 20; i > 0; i--) backend.noti(i)]);
    await open(tester);
    await openNotices(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    final row = find.byKey(const ValueKey(16)).first;
    final before = tester.getTopLeft(row);
    for (final (id, unread) in [(21, 21), (22, 22)]) {
      backend.sockets.single.emit({
        'type': 'notification',
        'notification': backend.noti(id),
        'unread': unread,
      });
    }
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(row), before);

    await tester.tap(find.text('Đọc hết'));
    await tester.pumpAndSettle();
    expect(backend.calls.last, 'POST /api/notifications/read {"upToId":20}');
    expect(backend.state.unread, 2, reason: 'these have not been seen');
    expect(find.text('Đọc hết'), findsNothing);

    await tester.tap(find.text('2 tin mới'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(22)), findsWidgets);
    expect(find.textContaining('tin mới'), findsNothing);
    expect(find.text('Đọc hết'), findsOneWidget);
  });

  testWidgets('the cat tells whoever follows nothing to choose channels', (tester) async {
    backend.categoryMode = null;
    await open(tester);
    final words = find.textContaining('chưa chọn kênh');
    expect(words, findsOneWidget);
    await tester.tap(find.text('Chọn kênh'));
    await tester.pumpAndSettle();
    expect(find.text('tán-gẫu'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await play(tester, 3000);
    expect(words, findsOneWidget, reason: 'nothing chosen yet');

    await tester.tap(find.text('Để sau'));
    await play(tester, 4000);
    expect(words, findsNothing);

    backend.categoryMode = 'all';
    await backend.state.loadSources();
    await play(tester, 1000);
    expect(find.text('Chạm vào tôi để chơi cùng nhé!'), findsOneWidget);
  });

  testWidgets('the cat offers alerts once something is followed, and only once', (tester) async {
    final words = find.textContaining('tôi gọi bạn nhé');
    for (final answer in ['Để sau', 'Gọi tôi nhé']) {
      FlutterSecureStorage.setMockInitialValues({'session': 'token'});
      backend = FakeBackend()..alerts = AlertSupport.notAsked;
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      expect(words, findsOneWidget);
      await tester.tap(find.text(answer));
      await play(tester, 4000);
      expect(words, findsNothing, reason: answer);

      backend = FakeBackend()..alerts = AlertSupport.notAsked;
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      expect(words, findsNothing, reason: 'after a restart');
    }
  });

  testWidgets('the cat tells when the connection has been lost for a while', (tester) async {
    await open(tester);
    final words = find.textContaining('Mất kết nối');
    await backend.sockets.last.incoming.close();
    await play(tester, 3000);
    expect(words, findsNothing, reason: 'it may be back at once');
    await tester.pump(const Duration(seconds: 8));
    await play(tester, 500);
    expect(words, findsOneWidget);
    backend.sockets.last.emit({'type': 'ready'});
    await play(tester, 500);
    expect(words, findsNothing);
  });

  testWidgets('the title of the window counts what is unread', (tester) async {
    String title() => tester.widgetList<Title>(find.byType(Title)).last.title;
    await open(tester);
    expect(title(), 'w4gz-noti');
    for (final (unread, words) in [(3, '(3) w4gz-noti'), (120, '(99+) w4gz-noti')]) {
      backend.sockets.single.emit({
        'type': 'notification',
        'notification': backend.noti(unread),
        'unread': unread,
      });
      await tester.pumpAndSettle();
      expect(title(), words);
    }
  });

  testWidgets('how to unblock alerts can be read', (tester) async {
    backend.alerts = AlertSupport.denied;
    await open(tester);
    await tester.tap(find.byTooltip('Cài đặt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tài khoản'));
    await tester.pumpAndSettle();
    final words = tester.renderObject<RenderParagraph>(find.textContaining('đang chặn'));
    expect(words.text.style!.color!.a, 1);
  });

  testWidgets('Esc leaves the settings after a touch beside the search field', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Cài đặt'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(200, 26), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Tài khoản'), findsNothing);
  });

  testWidgets('touching beside the notices closes them', (tester) async {
    await open(tester);
    await openNotices(tester);
    await tester.tapAt(const Offset(4, 476));
    await tester.pumpAndSettle();
    expect(find.byType(Notices), findsNothing);
    expect(catOf(tester).isHome, isTrue);
  });

  testWidgets('Esc closes the notices and calls the cat back', (tester) async {
    await open(tester);
    await openNotices(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(Notices), findsNothing);

    final cat = catOf(tester);
    await tester.tapAt(cat.position - const Offset(0, 20));
    await play(tester, 2000);
    expect(cat.mode, CatMode.playing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(cat.isHome, isTrue);
  });

  testWidgets('the cat catching the settings button opens the settings', (tester) async {
    await open(tester);
    final finger = await tester.startGesture(catOf(tester).position - const Offset(0, 20));
    await finger.moveTo(tester.getCenter(find.byTooltip('Cài đặt')));
    await finger.up();
    await play(tester, 6000);
    expect(find.text('Tài khoản'), findsOneWidget);
  });

  testWidgets('settings left with the mouse still on the button stay closed', (tester) async {
    await open(tester);
    final cat = catOf(tester);
    final button = tester.getCenter(find.byTooltip('Cài đặt'));
    final settings = find.text('Tài khoản');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(160, 440));
    addTearDown(mouse.removePointer);
    for (final caught in [true, false]) {
      await mouse.moveTo(const Offset(160, 440));
      await tester.tapAt(cat.position - const Offset(0, 20));
      await play(tester, 500);
      await mouse.moveTo(button);
      if (caught) {
        await play(tester, 6000);
      } else {
        await tester.tapAt(button);
        await tester.pumpAndSettle();
      }
      expect(settings, findsOneWidget, reason: 'caught: $caught');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await play(tester, 5000);
      expect(settings, findsNothing, reason: 'caught: $caught');
      expect(cat.isHome, isTrue);
    }
  });

  testWidgets('time spent in the settings does not leave the cat out', (tester) async {
    await open(tester);
    final cat = catOf(tester);
    await tester.tapAt(cat.position - const Offset(0, 20));
    await play(tester, 1000);
    expect(cat.mode, CatMode.playing);
    await tester.tap(find.byTooltip('Cài đặt'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 50));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await play(tester, 5000);
    expect(cat.isHome, isTrue);
    expect(find.byType(Notices), findsNothing);
  });

  testWidgets('Esc still closes the notices after the settings or a photo', (tester) async {
    await open(tester);
    await openNotices(tester);
    tester.widget<Yard>(find.byType(Yard)).onCorner();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(Notices), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(Notices), findsNothing);

    tester.widget<Yard>(find.byType(Yard)).onActivity(Activity.training);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await openNotices(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(Notices), findsNothing);
  });

  testWidgets('the tooltip of the settings button does not stay over the settings', (tester) async {
    await open(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.byTooltip('Cài đặt')));
    addTearDown(mouse.removePointer);
    await play(tester, 1000);
    expect(find.text('Cài đặt'), findsOneWidget, reason: 'the tooltip');
    tester.widget<Yard>(find.byType(Yard)).onCorner();
    await tester.pumpAndSettle();
    // It is drawn above everything, though its button is hidden.
    final all = find.text('Cài đặt', skipOffstage: false);
    expect(all, findsOneWidget, reason: 'only the title of the settings');
  });

  testWidgets('the settings button does not call the cat to play', (tester) async {
    await open(tester);
    final cat = catOf(tester);
    await tester.tap(find.byTooltip('Cài đặt'), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.text('Tài khoản'), findsOneWidget);
    expect(cat.isHome, isTrue);
  });

  testWidgets('without animations, the notices and the cat are there at once', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(tester);
    await tester.tapAt(tester.getCenter(apple()));
    await tester.pump();
    expect(find.byTooltip('Đóng thông báo').hitTestable(), findsOneWidget);
    expect(catOf(tester).mode, CatMode.errand);
    await tester.tap(find.byTooltip('Đóng thông báo'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(catOf(tester).position - const Offset(0, 20));
    expect(catOf(tester).mode, CatMode.playing);
    await tester.pumpAndSettle(const Duration(seconds: 1));
  });

  testWidgets('settings hold the channels and the account', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Cài đặt'));
    await tester.pumpAndSettle();
    expect(find.text('tán-gẫu'), findsOneWidget);
    await tester.tap(find.text('Tài khoản'));
    await tester.pumpAndSettle();
    expect(find.text('Đăng xuất'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Đăng xuất'), findsNothing);
    expect(find.byType(Yard), findsOneWidget);
  });

  testWidgets('saving battery slows the cat down, and is remembered', (tester) async {
    bool saving() => tester.widget<Yard>(find.byType(Yard, skipOffstage: false)).batterySaver;
    await open(tester);
    expect(saving(), isFalse);
    await tester.tap(find.byTooltip('Cài đặt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tài khoản'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiết kiệm pin'));
    await tester.pumpAndSettle();
    expect(saving(), isTrue);

    // The next time the app starts.
    backend = FakeBackend();
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    expect(saving(), isTrue);
  });

  testWidgets('signing out leaves the settings', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Cài đặt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tài khoản'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đăng xuất'));
    await tester.pumpAndSettle();
    expect(find.text('Đăng nhập bằng Discord'), findsOneWidget);
  });

  Finder props(Activity activity) =>
      find.bySemanticsLabel('Gửi ảnh ${activity.label.toLowerCase()}');
  Iterable<String> shared() => backend.calls.where((c) => c.contains('/posts/'));

  testWidgets('touching the weights sends a photo and a caption', (tester) async {
    await open(tester);
    await tester.tapAt(tester.getCenter(props(Activity.training)));
    await tester.pumpAndSettle();
    expect(find.text('Gửi vào #tập-luyện'), findsOneWidget);
    final send = find.widgetWithText(FilledButton, 'Gửi');
    expect(tester.widget<FilledButton>(send).onPressed, isNull, reason: 'no photo yet');

    await tester.tap(find.text('Chọn ảnh'));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' Chân hôm nay ');
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(shared(), ['POST /api/posts/training Chân hôm nay']);
    expect(find.byType(PhotoComposer), findsNothing);
    expect(find.text('Đã gửi vào #tập-luyện'), findsOneWidget);
  });

  testWidgets('a photo that did not go out stays to be sent again', (tester) async {
    backend.postStatus = 413;
    await open(tester);
    await tester.tapAt(tester.getCenter(props(Activity.cooking)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chọn ảnh'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Phở');
    final send = find.widgetWithText(FilledButton, 'Gửi');
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(find.textContaining('10 MB'), findsOneWidget);
    expect(find.text('Phở'), findsOneWidget);

    // Changing one's mind about more photos keeps this one.
    backend.picked = [];
    final more = find.bySemanticsLabel('Thêm ảnh');
    await tester.ensureVisible(more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    backend.postStatus = 204;
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(shared(), hasLength(2));
    expect(find.byType(PhotoComposer), findsNothing);
  });

  testWidgets('several photos are sent together, without those taken out', (tester) async {
    backend.picked = [pixel, pixel, pixel];
    await open(tester);
    await tester.tapAt(tester.getCenter(props(Activity.training)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chọn ảnh'));
    await tester.pumpAndSettle();
    final more = find.bySemanticsLabel('Thêm ảnh');
    await tester.ensureVisible(more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNWidgets(6));
    await tester.ensureVisible(find.byTooltip('Bỏ ảnh 2'));
    await tester.tap(find.byTooltip('Bỏ ảnh 2'));
    await tester.pumpAndSettle();
    final send = find.text('Gửi 5 ảnh');
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(shared(), hasLength(1));
    expect(backend.photosSent, 5);
  });

  testWidgets('a HEIC photo is converted, so that it can be seen and sent', (tester) async {
    backend.picked = [pixel, heic];
    await open(tester);
    await tester.tapAt(tester.getCenter(props(Activity.cooking)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chọn ảnh'));
    await tester.pumpAndSettle();
    expect(backend.calls.where((c) => c.contains('/photos/')), [
      'POST /api/photos/jpeg image/heic',
    ]);
    expect(find.byType(Image), findsNWidgets(2));

    // One that cannot be read leaves the others alone.
    backend.convertStatus = 415;
    final more = find.bySemanticsLabel('Thêm ảnh');
    await tester.ensureVisible(more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNWidgets(3));
    expect(find.textContaining('1 ảnh không mở được'), findsOneWidget);
    final send = find.text('Gửi 3 ảnh');
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(backend.photosSent, 3);
  });

  testWidgets('photos past the tenth are left out, and it says so', (tester) async {
    backend.picked = List.filled(11, pixel);
    await open(tester);
    await tester.tapAt(tester.getCenter(props(Activity.training)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chọn ảnh'));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNWidgets(10));
    expect(find.textContaining('tối đa 10 ảnh'), findsOneWidget);
    expect(find.bySemanticsLabel('Thêm ảnh'), findsNothing);
  });

  testWidgets('closing the window while sending still tells how it went', (tester) async {
    backend
      ..postStatus = 500
      ..postGate = Completer();
    await open(tester);
    await tester.tapAt(tester.getCenter(props(Activity.cooking)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chọn ảnh'));
    await tester.pumpAndSettle();
    final send = find.widgetWithText(FilledButton, 'Gửi');
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pump();
    expect(find.text('Đang gửi…'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(PhotoComposer), findsNothing);
    backend.postGate!.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('Chưa gửi được'), findsOneWidget);
  });

  testWidgets('however the photo window is closed, what was entered is kept', (tester) async {
    await open(tester);
    final window = find.byType(PhotoComposer);
    Future<void> show(Activity activity) async {
      await tester.tapAt(tester.getCenter(props(activity)));
      await tester.pumpAndSettle();
    }

    await show(Activity.cooking);
    await tester.tap(find.text('Chọn ảnh'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Bún');
    for (final close in [
      () => tester.tapAt(const Offset(4, 4)),
      () => tester.tap(find.byTooltip('Đóng')),
      () async {
        // A touch on the window itself takes the focus from the caption.
        await tester.tap(find.text('Nấu ăn'), kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      },
    ]) {
      await close();
      await tester.pumpAndSettle();
      expect(window, findsNothing);
      expect(catOf(tester).isHome, isTrue);
      await show(Activity.cooking);
      expect(find.text('Bún'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
    }

    final send = find.widgetWithText(FilledButton, 'Gửi');
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(window, findsNothing);
    await show(Activity.cooking);
    expect(find.text('Bún'), findsNothing);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('Esc and back close the photo window, even after playing', (tester) async {
    await open(tester);
    final window = find.byType(PhotoComposer);
    for (final leave in [
      () => tester.sendKeyEvent(LogicalKeyboardKey.escape),
      () => tester.binding.handlePopRoute(),
    ]) {
      await tester.tapAt(catOf(tester).position - const Offset(0, 20));
      await play(tester, 1000);
      await tester.tapAt(tester.getCenter(props(Activity.training)));
      await tester.pumpAndSettle();
      expect(window, findsOneWidget);
      await leave();
      await tester.pumpAndSettle();
      expect(window, findsNothing);
      expect(catOf(tester).isHome, isTrue);
    }
  });

  testWidgets('without a channel, says so', (tester) async {
    backend.posts = {'training': null, 'cooking': null};
    await open(tester);
    await tester.tapAt(tester.getCenter(props(Activity.training)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Chưa có kênh'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('the photo window fits above a keyboard with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester);
    await tester.tapAt(tester.getCenter(props(Activity.training)));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    final send = find.widgetWithText(FilledButton, 'Gửi');
    await tester.ensureVisible(send);
    expect(tester.getBottomLeft(send).dy, lessThan(480 - 260));
  });

  test('day labels', () {
    final now = DateTime(2027, 1, 1, 0, 5);
    expect(dayLabel(DateTime(2027, 1, 1), now), 'Hôm nay');
    expect(dayLabel(DateTime(2026, 12, 31, 23), now), 'Hôm qua');
    expect(dayLabel(DateTime(2026, 12, 30), now), '30 tháng 12, 2026');
  });
}
