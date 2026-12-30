import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api.dart';
import 'models.dart';
import 'photo.dart' as photo;
import 'platform/platform.dart' as platform;
import 'realtime.dart';

enum Phase { loading, signedOut, unreachable, notMember, ready }

class AppState extends ChangeNotifier {
  AppState(
    this.api, {
    SocketConnector? connect,
    this.pickPhotos = photo.pickPhotos,
    this.alertSupport = platform.alertSupport,
  }) {
    _realtime = Realtime(
      url: api.socketUrl,
      onEvent: _onEvent,
      onConnected: _onConnected,
      onRefused: _onRefused,
      connect: connect ?? WebSocketChannel.connect,
    );
  }

  static const _tokenKey = 'session';
  static const _verifierKey = 'login_verifier';
  static const _alertsKey = 'alerts';
  static const _alertsOfferedKey = 'alerts_offered';
  static const _batterySaverKey = 'battery_saver';

  /// Most lost connections are back before anyone needs to know.
  static const _offlineAfter = Duration(seconds: 10);
  static const _pageSize = 50;

  final Api api;

  /// Lets the user choose photos; empty when they change their mind.
  final Future<List<Uint8List>> Function() pickPhotos;
  final platform.AlertSupport Function() alertSupport;
  late final Realtime _realtime;

  Phase phase = Phase.loading;
  Me? me;
  bool connected = false;

  /// Has not been connected for a while, so news may be missing.
  bool offline = false;
  Timer? _offlineSoon;
  bool signingIn = false;

  /// A problem to show on the login screen.
  String? loginError;

  /// Newest first; null until loaded.
  List<Noti>? notifications;

  /// Came in live while a refresh was under way, which may have just missed them.
  final _arrived = <Noti>[];

  /// Taken off the list, but still to be deleted: the user may want them back.
  final _removed = <int, Noti>{};
  int unread = 0;
  bool hasMore = false;
  bool _loadingMore = false;

  List<Source>? sources;
  bool sourcesFailed = false;

  /// Whether anything can bring news; null until known.
  bool? get follows => sources?.any((s) => s.effective != Mode.mute);

  bool alertsOn = false;
  bool _alertsOffered = true;

  /// The user follows something and has never been asked about alerts, without
  /// which nothing shows outside this window.
  bool get offersAlerts =>
      !_alertsOffered &&
      !alertsOn &&
      follows == true &&
      alertSupport() == platform.AlertSupport.notAsked;

  /// Alerts then come from the backend through the browser, even with the app closed.
  bool pushOn = false;

  /// Whether the cat moves less smoothly, for the sake of slow devices.
  bool batterySaver = false;

  // Startup and login

  Future<void> start() async {
    phase = Phase.loading;
    notifyListeners();
    alertsOn =
        await platform.readValue(_alertsKey) == 'on' &&
        platform.alertSupport() == platform.AlertSupport.granted;

    _alertsOffered = await platform.readValue(_alertsOfferedKey) != null;
    batterySaver = await platform.readValue(_batterySaverKey) == 'on';

    final callback = platform.takeLoginCallback();
    if (callback != null && await _finishLogin(callback)) return;
    api.token = await platform.readValue(_tokenKey);
    await _enter();
  }

  Future<void> signIn() async {
    final random = Random.secure();
    final verifier = base64Url
        .encode(List.generate(32, (_) => random.nextInt(256)))
        .replaceAll('=', '');
    final challenge = base64Url
        .encode(sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');

    signingIn = true;
    loginError = null;
    notifyListeners();
    try {
      await platform.writeValue(_verifierKey, verifier);
      final callback = await platform.openLogin(api.loginUrl(platform.loginClient, challenge));
      if (callback != null) await _finishLogin(callback);
    } catch (_) {
      loginError = 'Không mở được trang đăng nhập. Hãy thử lại.';
    }
    signingIn = false;
    notifyListeners();
  }

  /// Returns whether this led to a session.
  Future<bool> _finishLogin(Uri callback) async {
    final verifier = await platform.readValue(_verifierKey);
    await platform.writeValue(_verifierKey, null);
    final code = callback.queryParameters['login_code'];
    if (code == null) {
      loginError = 'Bạn chưa cho phép đăng nhập trên Discord.';
      return false;
    }
    try {
      if (verifier == null) throw const ApiException(400);
      api.token = await api.exchange(code, verifier);
    } catch (_) {
      loginError = 'Lượt đăng nhập đã hết hạn. Hãy thử lại.';
      return false;
    }
    await platform.writeValue(_tokenKey, api.token);
    await _enter();
    return true;
  }

  Future<void> _enter() async {
    final token = api.token;
    if (token == null) return _setPhase(Phase.signedOut);
    try {
      me = await api.me();
    } on ApiException catch (e) {
      if (e.status == 401) return _forgetSession();
      return _setPhase(Phase.unreachable);
    } catch (_) {
      return _setPhase(Phase.unreachable);
    }
    if (me!.member == null) return _setPhase(Phase.notMember);
    _setPhase(Phase.ready);
    // Notifications are loaded once this connects, so none slip in between.
    _realtime.start(token);
    _watchConnection(false);
    unawaited(loadSources());
    unawaited(_syncPush());
  }

  Future<void> signOut() async {
    // Even if the backend cannot be reached, forget the session here.
    await api.logout().catchError((_) {});
    await _forgetSession();
  }

  Future<void> _forgetSession() async {
    _realtime.stop();
    _watchConnection(true);
    _removed.clear();
    api.token = null;
    me = null;
    notifications = null;
    sources = null;
    unread = 0;
    connected = false;
    pushOn = false;
    unawaited(platform.unsubscribePush().catchError((_) => null));
    await platform.writeValue(_tokenKey, null);
    _setPhase(Phase.signedOut);
  }

  void _setPhase(Phase value) {
    phase = value;
    notifyListeners();
  }

  void resumed() => _realtime.retryNow();

  // Realtime

  void _watchConnection(bool connected) {
    if (connected) {
      _offlineSoon?.cancel();
      _offlineSoon = null;
      offline = false;
    } else {
      _offlineSoon ??= Timer(_offlineAfter, () {
        offline = true;
        notifyListeners();
      });
    }
  }

  void _onConnected(bool value) {
    connected = value;
    _watchConnection(value);
    notifyListeners();
    // Also catches up on whatever arrived while disconnected.
    if (value) unawaited(refresh());
  }

  void _onRefused(int code) {
    if (code == Realtime.notMember) {
      _watchConnection(true);
      _removed.clear();
      notifications = null;
      sources = null;
      _setPhase(Phase.notMember);
    } else {
      unawaited(_forgetSession());
    }
  }

  void _onEvent(Map<String, dynamic> event) {
    switch (event['type']) {
      case 'notification':
        final noti = Noti.fromJson(event['notification']);
        final current = notifications ?? const [];
        if (current.any((n) => n.id == noti.id)) return;
        notifications = [noti, ...current];
        _arrived.add(noti);
        if (alertsOn && !pushOn) {
          platform.showAlert(
            tag: '${noti.id}',
            title: '${noti.authorName} · ${noti.place}',
            body: noti.content,
            image: noti.images.firstOrNull,
            onTap: () => open(noti),
          );
        }
      case 'read':
        final id = event['id'] as int?;
        final upToId = event['upToId'] as int? ?? 0;
        _replace((n) => n.id == id || n.id <= upToId ? n.asRead() : n);
      case 'removed':
        final ids = Set<int>.from(event['ids']);
        _removed.removeWhere((id, _) => ids.contains(id));
        notifications = notifications?.where((n) => !ids.contains(n.id)).toList();
      default:
        return;
    }
    unread = _without(event['unread']);
    notifyListeners();
  }

  // Notifications

  /// How many are left of the [unread] that the backend counts, which does not
  /// know about those to be deleted.
  int _without(int unread) => max(0, unread - _removed.values.where((n) => !n.read).length);

  bool _stays(Noti noti) => !_removed.containsKey(noti.id);

  Future<void> refresh() async {
    _arrived.clear();
    try {
      final page = await api.notifications(limit: _pageSize);
      final known = {for (final n in page.items) n.id};
      final missed = _arrived.where((n) => !known.contains(n.id)).toList().reversed;
      notifications = [...missed, ...page.items].where(_stays).toList();
      unread = _without(page.unread + missed.length);
      hasMore = page.items.length == _pageSize;
      notifyListeners();
    } catch (e) {
      _checkAccess(e);
    }
  }

  Future<void> loadMore() async {
    final current = notifications;
    if (_loadingMore || !hasMore || current == null || current.isEmpty) return;
    _loadingMore = true;
    try {
      final page = await api.notifications(before: current.last.id, limit: _pageSize);
      final known = {for (final n in notifications ?? const <Noti>[]) n.id};
      notifications = [
        ...?notifications,
        ...page.items.where((n) => _stays(n) && !known.contains(n.id)),
      ];
      hasMore = page.items.length == _pageSize;
      notifyListeners();
    } catch (e) {
      _checkAccess(e);
    } finally {
      _loadingMore = false;
    }
  }

  Future<void> open(Noti noti) async {
    if (!noti.read) {
      _replace((n) => n.id == noti.id ? n.asRead() : n);
      unread = max(0, unread - 1);
      notifyListeners();
      unawaited(api.markRead(noti.id).catchError(_checkAccess));
    }
    await launchUrl(Uri.parse(noti.url), mode: LaunchMode.externalApplication);
  }

  /// All up to [newest]: what came after it has not been seen.
  Future<void> markReadUpTo(Noti newest) async {
    _replace((n) => n.id <= newest.id ? n.asRead() : n);
    unread = notifications?.where((n) => !n.read).length ?? 0;
    notifyListeners();
    await api.markReadUpTo(newest.id).catchError(_checkAccess);
  }

  /// Takes [noti] off the list, until [putBack] or [delete].
  void remove(Noti noti) {
    if (!(notifications?.any((n) => n.id == noti.id) ?? false)) return;
    notifications = notifications?.where((n) => n.id != noti.id).toList();
    _removed[noti.id] = noti;
    if (!noti.read) unread = max(0, unread - 1);
    notifyListeners();
  }

  void putBack(Noti removed) {
    final noti = _removed.remove(removed.id);
    if (noti == null) return;
    notifications = [...?notifications, noti]..sort((a, b) => b.id.compareTo(a.id));
    if (!noti.read) unread++;
    notifyListeners();
  }

  /// Deletes what was taken off the list, unless it has been put back.
  Future<void> delete(Noti removed) async {
    if (!_removed.containsKey(removed.id)) return;
    await api.deleteNotification(removed.id).catchError(_checkAccess);
    _removed.remove(removed.id);
  }

  void _replace(Noti Function(Noti) change) {
    notifications = notifications?.map(change).toList();
    _removed.updateAll((_, noti) => change(noti));
  }

  // Sources

  Future<void> loadSources() async {
    try {
      sources = await api.sources();
      sourcesFailed = false;
    } catch (e) {
      sourcesFailed = true;
      _checkAccess(e);
    }
    notifyListeners();
  }

  /// Returns whether the change was saved.
  Future<bool> setMode(Source source, Mode? mode) async {
    try {
      await api.setMode(source.id, mode);
    } catch (e) {
      _checkAccess(e);
      return false;
    }
    await loadSources();
    return true;
  }

  // Photos

  /// The photo in a form that can be shown and sent, or null if it cannot be read.
  Future<Uint8List?> readable(Uint8List picked) async {
    if (!photo.isHeic(picked)) return picked;
    try {
      return await api.convertHeic(picked);
    } catch (e) {
      debugPrint('Could not convert a photo: $e');
      _checkAccess(e);
      return null;
    }
  }

  /// Returns what went wrong, or null once it is sent.
  Future<String?> share(Activity activity, List<Uint8List> photos, String caption) async {
    try {
      await api.sharePhotos(activity, photos, caption);
      return null;
    } catch (e) {
      _checkAccess(e);
      return switch (e) {
        ApiException(status: 404) => 'Bạn không gửi ảnh vào kênh này được nữa.',
        ApiException(status: 413) => 'Ảnh nặng quá. Tối đa 10 MB mỗi ảnh, 25 MB mỗi lần gửi.',
        ApiException(status: 415) => 'Chỉ gửi được ảnh JPG, PNG, GIF, WebP hoặc HEIC.',
        ApiException(status: 429) => 'Bạn gửi hơi nhanh. Hãy đợi một phút rồi thử lại.',
        _ => 'Chưa gửi được. Hãy thử lại.',
      };
    }
  }

  // System alerts

  /// Asks only once, whatever the answer.
  Future<void> answerOffer({required bool yes}) async {
    _alertsOffered = true;
    notifyListeners();
    // First, as browsers only ask right after a touch.
    if (yes) await setAlerts(true);
    await platform.writeValue(_alertsOfferedKey, 'yes');
  }

  Future<void> setAlerts(bool on) async {
    alertsOn = on && await platform.requestAlerts() == platform.AlertSupport.granted;
    await platform.writeValue(_alertsKey, alertsOn ? 'on' : null);
    notifyListeners();
    await _syncPush();
  }

  Future<void> setBatterySaver(bool on) async {
    batterySaver = on;
    notifyListeners();
    await platform.writeValue(_batterySaverKey, on ? 'on' : null);
  }

  /// Also runs at startup, since the browser may have replaced its subscription.
  /// Without push, alerts still work for as long as the app is open.
  Future<void> _syncPush() async {
    try {
      if (alertsOn) {
        final subscription = await platform.subscribePush(await api.pushKey(), api.baseUrl);
        if (subscription != null) await api.savePush(subscription);
        pushOn = subscription != null;
      } else {
        pushOn = false;
        final endpoint = await platform.unsubscribePush();
        if (endpoint != null) await api.removePush(endpoint);
      }
    } catch (e) {
      pushOn = false;
      debugPrint('Push is not available: $e');
    }
    notifyListeners();
  }

  /// Other failures are temporary and fixed by the next refresh.
  void _checkAccess(Object error) {
    if (error is! ApiException || phase != Phase.ready) return;
    if (error.status == 401) unawaited(_forgetSession());
    if (error.status == 403) {
      _realtime.stop();
      _onRefused(Realtime.notMember);
    }
  }

  @override
  void dispose() {
    _realtime.stop();
    _offlineSoon?.cancel();
    super.dispose();
  }
}
