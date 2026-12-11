import 'dart:io';

import 'package:flutter/services.dart';

class LocalHttpResponse {
  const LocalHttpResponse({
    required this.ok,
    required this.statusCode,
    required this.body,
    this.error,
    this.errorCode,
  });

  final bool ok;
  final int statusCode;
  final String body;
  final String? error;
  final int? errorCode;

  bool get httpOk => ok && statusCode > 0 && statusCode < 500;
}

/// iOS：URLSession 且禁止蜂窝，避免无互联网 Wi‑Fi 时请求走蜂窝失败。
class LocalHttp {
  static const _channel = MethodChannel('com.runo.driving/local_http');

  static Future<void> prepareLocalNetworkPermission() async {
    if (!Platform.isIOS) return;
    try {
      await _channel.invokeMethod<void>('prepareLocalNetwork');
    } catch (_) {}
  }

  static Future<LocalHttpResponse> get(
    String url, {
    int timeoutMs = 5000,
    Map<String, String> headers = const {},
  }) async {
    if (!Platform.isIOS) {
      return const LocalHttpResponse(
        ok: false,
        statusCode: 0,
        body: '',
        error: 'native local http only on iOS',
      );
    }
    try {
      final raw = await _channel
          .invokeMethod<dynamic>('get', {
            'url': url,
            'timeoutMs': timeoutMs,
            'headers': headers,
          })
          .timeout(
            Duration(milliseconds: timeoutMs + 800),
            onTimeout: () => <String, dynamic>{
              'ok': false,
              'statusCode': 0,
              'error': '请求超时',
              'errorCode': -1001,
              'body': '',
            },
          );
      if (raw is Map) {
        return LocalHttpResponse(
          ok: raw['ok'] == true,
          statusCode: (raw['statusCode'] as num?)?.toInt() ?? 0,
          body: (raw['body'] as String?) ?? '',
          error: (raw['error'] as String?)?.isEmpty == true
              ? null
              : raw['error'] as String?,
          errorCode: (raw['errorCode'] as num?)?.toInt(),
        );
      }
      return const LocalHttpResponse(
        ok: false,
        statusCode: 0,
        body: '',
        error: 'invalid native response',
      );
    } on PlatformException catch (e) {
      return LocalHttpResponse(
        ok: false,
        statusCode: 0,
        body: '',
        error: e.message ?? e.code,
      );
    } catch (e) {
      return LocalHttpResponse(
        ok: false,
        statusCode: 0,
        body: '',
        error: e.toString(),
      );
    }
  }
}
