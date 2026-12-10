import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../storage/wifi_credentials_store.dart';

class HotspotConnectResult {
  const HotspotConnectResult({
    required this.ok,
    this.alreadyAssociated = false,
    this.message,
    this.openedSettings = false,
  });

  final bool ok;
  final bool alreadyAssociated;
  final String? message;
  final bool openedSettings;
}

class HotspotConnector {
  static const _channel = MethodChannel('com.runo.driving/hotspot');

  /// 个人 Apple 账号无法申请 Hotspot entitlement，因此不自动加网，
  /// 仅打开系统设置并提示用户用已保存的 SSID/密码手动连接。
  Future<HotspotConnectResult> connect(WifiCredentials credentials) async {
    await openWifiSettings();
    return HotspotConnectResult(
      ok: true,
      openedSettings: true,
      message:
          '请在系统设置中手动加入「${credentials.ssid}」，密码已保存在 App 内。连上后返回本 App 点「探测设备」。',
    );
  }

  Future<void> openWifiSettings() async {
    try {
      await _channel.invokeMethod<dynamic>('openWifiSettings');
    } catch (_) {
      final uri = Uri.parse('app-settings:');
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      }
    }
  }
}
