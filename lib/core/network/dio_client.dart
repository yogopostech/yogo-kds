import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:yogo_kds/core/constants/urls.dart';
import '../storage/preferences.dart';

class DioClient {
   static final Dio _dio = Dio(
    BaseOptions(
       baseUrl: Urls.baseUrl, 
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
      headers: {'Content-Type': 'application/json'},
    ),
  )
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = Preferences.token;
          if (token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          if (kDebugMode) {
            debugPrint('┌─────────────────── REQUEST ───────────────────');
            debugPrint('│ ${options.method}  ${options.baseUrl}${options.path}');
            debugPrint('│ Headers: ${options.headers}');
            debugPrint('│ Body: ${options.data}');
            debugPrint('└───────────────────────────────────────────────');
          }

          return handler.next(options);
        },
        onResponse: (response, handler) {
          if (kDebugMode) {
            debugPrint('┌─────────────────── RESPONSE ──────────────────');
            debugPrint('│ Status: ${response.statusCode}');
            debugPrint('│ URL: ${response.requestOptions.uri}');
            debugPrint('│ Data: ${response.data}');
            debugPrint('└───────────────────────────────────────────────');
          }

          return handler.next(response);
        },
        onError: (error, handler) {
          if (kDebugMode) {
            debugPrint('┌─────────────────── ERROR ─────────────────────');
            debugPrint('│ URL: ${error.requestOptions.uri}');
            debugPrint('│ Status: ${error.response?.statusCode}');
            debugPrint('│ Message: ${error.message}');
            debugPrint('│ Data: ${error.response?.data}');
            debugPrint('└───────────────────────────────────────────────');
          }

          _handleUnauthorized(error);

          return handler.next(error);
        },
      ),
    );

  static Dio get instance => _dio;

  /// Called when the backend rejects the current token with 401.
  /// Set by authProvider — it clears local auth and the router goes to /pairing.
  static Future<void> Function()? onUnauthorized;

  static bool _loggingOut = false;

  static void _handleUnauthorized(DioException error) {
    if (error.response?.statusCode != 401) return;

    // Only when the rejected request carried the token we still hold.
    // Skips unauthenticated calls (pairing with a wrong code) and late
    // responses from a previous session after a re-pair.
    final token = Preferences.token;
    final sent = error.requestOptions.headers['Authorization'];
    if (token.isEmpty || sent != 'Bearer $token') return;

    // Several requests can fail with 401 at once — log out only once.
    if (_loggingOut) return;
    _loggingOut = true;

    Future(() async {
      try {
        await onUnauthorized?.call();
      } finally {
        _loggingOut = false;
      }
    });
  }
}