import 'dart:io';

import 'package:flutter/services.dart';

class HotspotConnectResult {
  const HotspotConnectResult({required this.ok, this.message});

  final bool ok;
  final String? message;
}

/// iOS 个人团队无法用 Hotspot Helper；仅打开系统设置让用户手动连 Wi‑Fi。
class HotspotConnector {
  static const _channel = MethodChannel('com.runo.driving/hotspot');

  Future<HotspotConnectResult> openWifiSettings() async {
    if (!Platform.isIOS) {
      return const HotspotConnectResult(ok: false, message: '仅支持 iOS');
    }
    try {
      final ok = await _channel.invokeMethod<bool>('openWifiSettings') ?? false;
      return HotspotConnectResult(ok: ok, message: ok ? null : '无法打开系统设置');
    } on PlatformException catch (e) {
      return HotspotConnectResult(ok: false, message: e.message ?? e.code);
    } catch (e) {
      return HotspotConnectResult(ok: false, message: e.toString());
    }
  }
}
