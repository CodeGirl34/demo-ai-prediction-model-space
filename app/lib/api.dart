import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Base URL of the FastAPI backend.
///
/// * Web build served by the API itself: same origin (default).
/// * Mobile / desktop: pass `--dart-define=API_BASE=http://<host>:8000`
///   (iOS simulator and macOS: http://localhost:8000, Android emulator: http://10.0.2.2:8000).
String apiBase() {
  const fromEnv = String.fromEnvironment('API_BASE');
  if (fromEnv.isNotEmpty) return fromEnv;
  if (kIsWeb) return Uri.base.origin;
  return 'http://localhost:8000';
}

/// `--dart-define=STATIC_DATA=true`: read the API's answers as JSON files next to the web app
/// (`api/summary.json`, `api/telemetry/channels/P-1.json`, ...), so the build can be hosted with no
/// server. `scripts/export_static_api.py` writes those files.
const kStaticData = bool.fromEnvironment('STATIC_DATA');

class ApiException implements Exception {
  ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

class Api {
  Api({String? base, http.Client? client})
      : base = base ?? apiBase(),
        _client = client ?? http.Client();

  final String base;
  final http.Client _client;

  Future<dynamic> _get(String path) async {
    final uri = kStaticData ? Uri.base.resolve('${path.substring(1)}.json') : Uri.parse('$base$path');
    final r = await _client.get(uri);
    return _decode(r);
  }

  dynamic _decode(http.Response r) {
    if (r.statusCode != 200) {
      String detail = r.body;
      try {
        detail = jsonDecode(r.body)['detail'].toString();
      } catch (_) {}
      throw ApiException('API ${r.statusCode}: $detail');
    }
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  Future<Map<String, dynamic>> health() async => await _get('/api/health');

  /// The notebook's comparison table: every model's threshold, precision, recall, F1 and ranges found.
  Future<Map<String, dynamic>> summary() async => await _get('/api/summary');

  /// One entry per SMAP/MSL channel, test channels first.
  Future<List<dynamic>> telemetryChannels() async => await _get('/api/telemetry/channels');

  /// One channel: the telemetry, and each model's prediction, anomaly score and threshold.
  Future<Map<String, dynamic>> telemetryChannel(String id) async =>
      await _get('/api/telemetry/channels/${Uri.encodeComponent(id)}');
}
