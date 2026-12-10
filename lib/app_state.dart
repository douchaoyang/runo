import 'package:flutter/foundation.dart';

import 'core/hotspot/hotspot_connector.dart';
import 'core/protocol/device_client.dart';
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
    bootstrapped = true;
    notifyListeners();
  }

  Future<void> saveWifi(WifiCredentials value) async {
    await wifiStore.save(value);
    credentials = value;
    notifyListeners();
  }

  Future<HotspotConnectResult> connectHotspot() async {
    final creds = credentials;
    if (creds == null || !creds.isComplete) {
      return const HotspotConnectResult(ok: false, message: '请先在设置中填写 Wi‑Fi');
    }
    statusMessage = '正在申请加入 ${creds.ssid}…';
    notifyListeners();
    final result = await hotspot.connect(creds);
    statusMessage = result.message ??
        (result.ok ? '请手动加入热点后返回探测' : '无法打开系统设置');
    notifyListeners();
    return result;
  }

  Future<bool> probeDevice() async {
    statusMessage = '正在探测记录仪网关…';
    notifyListeners();
    final probe = await device.probe();
    deviceOnline = probe.online;
    deviceHost = probe.online ? probe.host : null;
    statusMessage = probe.online ? '已连接设备 ${probe.host}' : '未发现记录仪，请确认已加入设备 Wi‑Fi';
    notifyListeners();
    return probe.online;
  }

  void setStatus(String? message) {
    statusMessage = message;
    notifyListeners();
  }
}
