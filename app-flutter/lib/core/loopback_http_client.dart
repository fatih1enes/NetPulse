import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

/// Optional certificate pin validator hook (used in v1.1a for DER SHA-256 pinning).
typedef DerFingerprintVerifier = bool Function(
  X509Certificate cert,
  String host,
  int port,
);

/// Shared loopback HTTP client factory used by Dio REST calls, SSE requests,
/// and WebSocket connections. Always bypasses system HTTP/HTTPS proxies.
class LoopbackHttpClientFactory {
  LoopbackHttpClientFactory({
    this.derFingerprintVerifier,
    this.connectionTimeout = const Duration(seconds: 5),
  });

  final DerFingerprintVerifier? derFingerprintVerifier;
  final Duration connectionTimeout;

  /// Creates an [HttpClient] locked to DIRECT connections (no HTTP_PROXY/HTTPS_PROXY).
  HttpClient createHttpClient() {
    final client = HttpClient();
    client.connectionTimeout = connectionTimeout;
    client.findProxy = (_) => 'DIRECT';
    final verifier = derFingerprintVerifier;
    if (verifier != null) {
      client.badCertificateCallback = verifier;
    }
    return client;
  }

  /// Creates a standalone [Dio] instance targeting `http://127.0.0.1:<port>`
  /// (or `https://` when v1.1a TLS is enabled) with strict Bearer header auth.
  /// Defaults to rejecting non-2xx responses as [DioException]; tests checking raw
  /// 401/403 responses may pass an explicit [validateStatus] override.
  Dio createDio({
    required int port,
    required String bearerToken,
    String scheme = 'http',
    Duration receiveTimeout = const Duration(seconds: 15),
    ValidateStatus? validateStatus,
  }) {
    final dio = Dio(
      BaseOptions(
        baseUrl: '$scheme://127.0.0.1:$port',
        connectTimeout: connectionTimeout,
        receiveTimeout: receiveTimeout,
        headers: <String, Object>{
          'Authorization': 'Bearer $bearerToken',
          'Accept': 'application/json',
        },
        validateStatus: validateStatus ??
            (status) => status != null && status >= 200 && status < 300,
      ),
    );
    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: createHttpClient,
    );
    return dio;
  }

  /// Opens a WebSocket using the exact same proxy-bypassing [HttpClient] factory.
  Future<WebSocket> connectWebSocket({
    required int port,
    required String path,
    required String bearerToken,
    String scheme = 'ws',
  }) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return WebSocket.connect(
      '$scheme://127.0.0.1:$port$normalizedPath',
      headers: <String, Object>{
        'Authorization': 'Bearer $bearerToken',
      },
      customClient: createHttpClient(),
    );
  }
}
