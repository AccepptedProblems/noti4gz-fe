import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'alerts.dart';

const loginClient = 'web';
final defaultApiUrl = web.window.location.origin;

/// Hidden once the app already is a small window of its own.
bool get canOpenMiniWindow =>
    web.window.name != _miniWindow &&
    web.window.innerWidth >= 600 &&
    !web.window.matchMedia('(display-mode: standalone)').matches;

const _miniWindow = 'w4gz-noti-mini';

Future<String?> readValue(String key) async => web.window.localStorage.getItem(key);

Future<void> writeValue(String key, String? value) async => value == null
    ? web.window.localStorage.removeItem(key)
    : web.window.localStorage.setItem(key, value);

/// Leaves the page. The result is picked up by [takeLoginCallback] on return.
Future<Uri?> openLogin(Uri url) async {
  web.window.location.assign('$url');
  return null;
}

/// The login result in the address bar, if any. Removes it so that a reload
/// or a bookmark does not try to use it again.
Uri? takeLoginCallback() {
  final uri = Uri.parse(web.window.location.href);
  final params = uri.queryParameters;
  if (!params.containsKey('login_code') && !params.containsKey('login_error')) return null;
  web.window.history.replaceState(null, '', uri.path);
  return uri;
}

void openMiniWindow() {
  web.window.open(web.window.location.pathname, _miniWindow, 'popup,width=380,height=640');
}

AlertSupport alertSupport() {
  if (!web.window.has('Notification')) return AlertSupport.unsupported;
  return switch (web.Notification.permission) {
    'granted' => AlertSupport.granted,
    'denied' => AlertSupport.denied,
    _ => AlertSupport.notAsked,
  };
}

Future<AlertSupport> requestAlerts() async {
  if (alertSupport() == AlertSupport.notAsked) {
    await web.Notification.requestPermission().toDart;
  }
  return alertSupport();
}

const _pushScope = '/push/';

/// Lets the backend reach this browser while the app is closed. Returns what the
/// backend needs for that, or null when the browser cannot do it.
Future<Map<String, Object?>?> subscribePush(String publicKey, String apiUrl) async {
  if (!web.window.has('PushManager') || !web.window.navigator.has('serviceWorker')) return null;
  final registration = await web.window.navigator.serviceWorker
      .register(
        '/push/sw.js?api=${Uri.encodeQueryComponent(apiUrl)}'.toJS,
        web.RegistrationOptions(scope: _pushScope),
      )
      .toDart;
  // `serviceWorker.ready` only covers the page's own scope, so wait for this one here.
  for (var i = 0; registration.active == null && i < 50; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  final options = web.PushSubscriptionOptionsInit(
    userVisibleOnly: true,
    applicationServerKey: publicKey.toJS,
  );
  final manager = registration.pushManager;
  web.PushSubscription subscription;
  try {
    subscription = await manager.subscribe(options).toDart;
  } catch (_) {
    // An older subscription made for another backend key stands in the way.
    final old = await manager.getSubscription().toDart;
    if (old == null) rethrow;
    await old.unsubscribe().toDart;
    subscription = await manager.subscribe(options).toDart;
  }
  final json = (subscription.toJSON().dartify()! as Map).cast<String, Object?>();
  return {'endpoint': json['endpoint'], 'keys': json['keys']};
}

/// Returns the endpoint that no longer works, if there was one.
Future<String?> unsubscribePush() async {
  if (!web.window.navigator.has('serviceWorker')) return null;
  final registration = await web.window.navigator.serviceWorker.getRegistration(_pushScope).toDart;
  if (registration == null || !(registration as JSObject).has('pushManager')) return null;
  final subscription = await registration.pushManager.getSubscription().toDart;
  if (subscription == null) return null;
  final endpoint = subscription.endpoint;
  await subscription.unsubscribe().toDart;
  return endpoint;
}

/// Whether alerts have room for a picture. macOS and Firefox only show the icon.
/// The service worker in web/push/sw.js decides the same way.
bool get _showsImages =>
    !web.window.navigator.userAgent.contains('Macintosh') &&
    web.window
        .getProperty<JSObject>('Notification'.toJS)
        .getProperty<JSObject>('prototype'.toJS)
        .has('image');

/// Does nothing while the user is already looking at the app.
void showAlert({
  required String tag,
  required String title,
  required String body,
  String? image,
  required void Function() onTap,
}) {
  if (web.document.hasFocus() || alertSupport() != AlertSupport.granted) return;
  try {
    // The tag keeps two open windows from alerting twice.
    final options = web.NotificationOptions(body: body, tag: tag);
    if (image != null) _showsImages ? options.image = image : options.icon = image;
    final alert = web.Notification(title, options);
    alert.onclick = (web.Event _) {
      web.window.focus();
      alert.close();
      onTap();
    }.toJS;
  } catch (_) {
    // Chrome on Android has the class but only allows it from a service worker.
  }
}
