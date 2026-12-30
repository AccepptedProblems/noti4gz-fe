import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import 'alerts.dart';

const _storage = FlutterSecureStorage();

const loginClient = 'mobile';
const defaultApiUrl = 'http://localhost:5001';
const canOpenMiniWindow = false;

Future<String?> readValue(String key) => _storage.read(key: key);

Future<void> writeValue(String key, String? value) =>
    value == null ? _storage.delete(key: key) : _storage.write(key: key, value: value);

/// Shows the login page and returns the URL it redirects back to,
/// or null when the user closes it.
Future<Uri?> openLogin(Uri url) async {
  try {
    return Uri.parse(
      await FlutterWebAuth2.authenticate(url: '$url', callbackUrlScheme: 'w4gznoti'),
    );
  } on PlatformException catch (e) {
    if (e.code == 'CANCELED') return null;
    rethrow;
  }
}

Uri? takeLoginCallback() => null;

void openMiniWindow() {}

AlertSupport alertSupport() => AlertSupport.unsupported;
Future<AlertSupport> requestAlerts() async => AlertSupport.unsupported;
Future<Map<String, Object?>?> subscribePush(String publicKey, String apiUrl) async => null;
Future<String?> unsubscribePush() async => null;
void showAlert({
  required String tag,
  required String title,
  required String body,
  String? image,
  required void Function() onTap,
}) {}
