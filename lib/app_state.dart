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
  }) : wifiStore = wifiStore ?? WifiCredentialsStore(),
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
    // 只记住网关，不在启动时探测；未连 Wi‑Fi 时探测会超时并卡住体验
    await useKnownHost(host, persist: false, probe: false);
    bootstrapped = true;
    notifyListeners();
  }

  Future<void> saveWifi(WifiCredentials value) async {
    await wifiStore.save(value);
    credentials = value;
    notifyListeners();
  }

  /// 跳过扫描：直接使用已知网关（默认 192.168.100.1）。
  /// [probe]=false 时只记网关、不发网络请求，避免超时卡死。
  Future<void> useKnownHost(
    String host, {
    bool persist = true,
    bool probe = false,
  }) async {
    final h = host.trim().isEmpty ? DeviceEndpoints.primaryHost : host.trim();
    device.activeHost = h;
    deviceHost = h;
    if (persist) {
      await wifiStore.saveGatewayHost(h);
    }
    if (!probe) {
      deviceOnline = false;
      statusMessage = '已记下网关 $h。连上记录仪 Wi‑Fi 后即可用实时/录像库。';
      notifyListeners();
      return;
    }
    statusMessage = '正在探测网关 $h…';
    notifyListeners();
    try {
      final kind = await device
          .detectKind(h)
          .timeout(const Duration(seconds: 3), onTimeout: () => null);
      if (kind != null) {
        deviceOnline = true;
        statusMessage = '已连接 $h（${kind.name.toUpperCase()}）';
      } else {
        deviceOnline = false;
        statusMessage =
            '网关 $h 暂无响应（可能未连记录仪 Wi‑Fi）。可继续在本页操作，连上后再试。\n'
            '${device.lastProbeDetail ?? ''}';
      }
    } catch (e) {
      deviceOnline = false;
      statusMessage = '网关 $h 探测失败：$e';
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
    statusMessage =
        result.message ?? (result.ok ? '连上 Wi‑Fi 后返回即可用，无需再扫描' : '无法打开系统设置');
    notifyListeners();
    return result;
  }

  Future<bool> probeDevice() async {
    final host = deviceHost ?? DeviceEndpoints.primaryHost;
    statusMessage = '正在探测记录仪网关…';
    notifyListeners();
    try {
      final probe = await device.probe().timeout(const Duration(seconds: 8));
      deviceOnline = probe.online;
      deviceHost = probe.online ? probe.host : host;
      if (probe.online) {
        device.activeHost = probe.host;
        statusMessage = '已连接设备 ${probe.host}';
        await wifiStore.saveGatewayHost(probe.host);
      } else {
        device.activeHost = host;
        statusMessage =
            '自动扫描未成功，仍使用网关 $host。\n'
            '连上记录仪 Wi‑Fi 后再试实时/录像库即可，不影响其它操作。\n'
            '${probe.detail ?? ''}';
      }
    } catch (e) {
      deviceOnline = false;
      device.activeHost = host;
      deviceHost = host;
      statusMessage = '探测超时或失败，已记下网关 $host，不阻塞使用。\n$e';
    }
    notifyListeners();
    return deviceOnline;
  }

  void markDeviceOnline(bool online) {
    if (deviceOnline == online) return;
    deviceOnline = online;
    notifyListeners();
  }

  void setStatus(String? message) {
    statusMessage = message;
    notifyListeners();
  }
}
