import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'models.dart';

class ApiException implements Exception {
  const ApiException(this.status);

  final int status;

  @override
  String toString() => 'ApiException($status)';
}

class Api {
  Api(this.baseUrl, {http.Client? client}) : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;
  String? token;

  Uri loginUrl(String client, String challenge) =>
      Uri.parse('$baseUrl/auth/login')
          .replace(queryParameters: {'client': client, 'challenge': challenge});

  Uri get socketUrl => Uri.parse('${baseUrl.replaceFirst('http', 'ws')}/ws');

  Future<String> exchange(String code, String verifier) async {
    final json = await _send('POST', '/auth/exchange', {'code': code, 'verifier': verifier});
    return json['token'];
  }

  Future<void> logout() => _send('POST', '/auth/logout');

  Future<Me> me() async => Me.fromJson(await _send('GET', '/api/me'));

  Future<List<Source>> sources() async {
    final json = await _send('GET', '/api/sources');
    return [for (final s in json['sources']) Source.fromJson(s)];
  }

  /// A null [mode] goes back to following the parent.
  Future<void> setMode(String sourceId, Mode? mode) => mode == null
      ? _send('DELETE', '/api/subscriptions/$sourceId')
      : _send('PUT', '/api/subscriptions/$sourceId', {'mode': mode.name});

  Future<({List<Noti> items, int unread})> notifications({int? before, int limit = 50}) async {
    final json = await _send(
      'GET',
      '/api/notifications?limit=$limit${before == null ? '' : '&before=$before'}',
    );
    return (
      items: [for (final n in json['notifications']) Noti.fromJson(n)],
      unread: json['unread'] as int,
    );
  }

  Future<void> markRead(int id) => _send('POST', '/api/notifications/read', {'id': id});

  Future<void> markReadUpTo(int id) => _send('POST', '/api/notifications/read', {'upToId': id});

  Future<void> deleteNotification(int id) => _send('DELETE', '/api/notifications/$id');

  Future<String> pushKey() async => (await _send('GET', '/api/push'))['publicKey'];

  Future<void> savePush(Map<String, Object?> subscription) =>
      _send('PUT', '/api/push', subscription);

  Future<void> removePush(String endpoint) =>
      _send('POST', '/api/push/remove', {'endpoint': endpoint});

  /// A JPEG of a HEIC photo, which not every device can show.
  Future<Uint8List> convertHeic(Uint8List photo) async {
    final request = http.Request('POST', Uri.parse('$baseUrl/api/photos/jpeg'))
      ..headers['authorization'] = 'Bearer $token'
      ..headers['content-type'] = 'image/heic'
      ..bodyBytes = photo;
    final response = await http.Response.fromStream(await _client.send(request))
        .timeout(const Duration(minutes: 1));
    if (response.statusCode >= 300) throw ApiException(response.statusCode);
    return response.bodyBytes;
  }

  Future<void> sharePhotos(Activity activity, List<Uint8List> photos, String caption) async {
    final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/posts/${activity.name}'))
      ..headers['authorization'] = 'Bearer $token'
      ..fields['caption'] = caption
      ..files.addAll([
        // The backend looks at the content and picks the names itself.
        for (final photo in photos) http.MultipartFile.fromBytes('photo', photo, filename: 'photo'),
      ]);
    // Photos take a while on a slow connection.
    final response = await _client.send(request).timeout(const Duration(minutes: 2));
    await response.stream.drain<void>();
    if (response.statusCode >= 300) throw ApiException(response.statusCode);
  }

  Future<Map<String, dynamic>> _send(String method, String path, [Object? body]) async {
    final request = http.Request(method, Uri.parse('$baseUrl$path'));
    if (token != null) request.headers['authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final response = await http.Response.fromStream(await _client.send(request))
        .timeout(const Duration(seconds: 15));
    if (response.statusCode >= 300) throw ApiException(response.statusCode);
    return response.bodyBytes.isEmpty ? const {} : jsonDecode(utf8.decode(response.bodyBytes));
  }
}
