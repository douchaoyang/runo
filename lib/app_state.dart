import 'package:flutter/foundation.dart';

import 'core/hotspot/hotspot_connector.dart';
import 'core/protocol/device_client.dart';
import 'core/protocol/device_endpoints.dart';
import 'core/storage/local_video_store.dart';
import 'core/storage/wifi_credentials_store.dart';

class AppState extends ChangeNotifier {
  AppState({
    WifiCredentialsStore? wifiStore,
    HotspotConnector? hotspot,
    DeviceClient? deviceClient,
    LocalVideoStore? localVideos,
  })  : wifiStore = wifiStore ?? WifiCredentialsStore(),
        hotspot = hotspot ?? HotspotConnector(),
        device = deviceClient ?? DeviceClient(),
        localVideos = localVideos ?? LocalVideoStore();

  final WifiCredentialsStore wifiStore;
  final HotspotConnector hotspot;
  final DeviceClient device;
  final LocalVideoStore localVideos;

  WifiCredentials? credentials;
  bool bootstrapped = false;
  bool deviceOnline = false;
  String? deviceHost;
  String? statusMessage;

  Future<void> bootstrap() async {
    credentials = await wifiStore.load();
    final savedHost = await wifiStore.loadGatewayHost();
    final host = (savedHost != null && savedHost.isNotEmpty)
        ? savedHost
        : DeviceEndpoints.primaryHost;
    // 真机已确认网关是 192.168.100.1：直接采用，不逼用户先扫成功
    useKnownHost(host, persist: false);
    bootstrapped = true;
    notifyListeners();
  }

  Future<void> saveWifi(WifiCredentials value) async {
    await wifiStore.save(value);
    credentials = value;
    notifyListeners();
  }

  /// 跳过扫描：直接使用已知网关（默认 192.168.100.1）
  Future<void> useKnownHost(String host, {bool persist = true}) async {
    final h = host.trim().isEmpty ? DeviceEndpoints.primaryHost : host.trim();
    device.activeHost = h;
    deviceHost = h;
    deviceOnline = true;
    statusMessage = '已使用网关 $h（跳过扫描）';
    if (persist) {
      await wifiStore.saveGatewayHost(h);
    }
    notifyListeners();
  }

  Future<HotspotConnectResult> connectHotspot() async {
    final creds = credentials;
    if (creds == null || !creds.isComplete) {
      return const HotspotConnectResult(ok: false, message: '请先在设置中填写 Wi‑Fi');
    }
    statusMessage = '正在打开系统设置…';
    notifyListeners();
    final result = await hotspot.connect(creds);
    statusMessage = result.message ??
        (result.ok ? '连上 Wi‑Fi 后返回即可用，无需再扫描' : '无法打开系统设置');
    notifyListeners();
    return result;
  }

  Future<bool> probeDevice() async {
    statusMessage = '正在探测记录仪网关…';
    notifyListeners();
    final probe = await device.probe();
    deviceOnline = probe.online;
    deviceHost = probe.online ? probe.host : deviceHost;
    if (probe.online) {
      statusMessage = '已连接设备 ${probe.host}';
      await wifiStore.saveGatewayHost(probe.host);
    } else {
      // 探测失败也不挡：仍可用已保存/默认网关继续试预览与列表
      final fallback = deviceHost ?? DeviceEndpoints.primaryHost;
      useKnownHost(fallback, persist: false);
      statusMessage =
          '自动扫描未成功，已改用网关 $fallback。\n'
          '连上记录仪 Wi‑Fi 后可直接去实时/录像库。\n'
          '${probe.detail ?? ''}';
    }
    notifyListeners();
    return deviceOnline;
  }

  void setStatus(String? message) {
    statusMessage = message;
    notifyListeners();
  }
}
