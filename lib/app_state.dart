import 'package:flutter/foundation.dart';

import 'core/hotspot/hotspot_connector.dart';
import 'core/protocol/device_client.dart';
import 'core/protocol/device_endpoints.dart';
import 'core/storage/local_video_store.dart';

class AppState extends ChangeNotifier {
  AppState({
    HotspotConnector? hotspot,
    DeviceClient? deviceClient,
    LocalVideoStore? localVideos,
  }) : hotspot = hotspot ?? HotspotConnector(),
       device = deviceClient ?? DeviceClient(),
       localVideos = localVideos ?? LocalVideoStore();

  final HotspotConnector hotspot;
  final DeviceClient device;
  final LocalVideoStore localVideos;

  bool bootstrapped = false;
  bool deviceOnline = false;
  bool connecting = false;
  String deviceHost = DeviceEndpoints.primaryHost;
  String? statusMessage;

  /// 实时预览本机画面是否翻转 180°（不发设备命令）
  bool liveFlip180 = false;

  Future<void> bootstrap() async {
    device.activeHost = deviceHost;
    deviceOnline = false;
    statusMessage = null;
    bootstrapped = true;
    notifyListeners();
  }

  Future<void> openWifiSettings() async {
    // 静默打开系统设置，不改状态文案、不弹提示
    await hotspot.openWifiSettings();
  }

  /// 探测固定网关；失败不卡死，只更新「已连接/未连接」。
  /// [connecting] 为 true 时全局可显示与按钮一致的 loading。
  Future<bool> connectDashcam() async {
    if (connecting) return deviceOnline;
    final host = DeviceEndpoints.primaryHost;
    device.activeHost = host;
    deviceHost = host;
    connecting = true;
    statusMessage = '正在连接行车记录仪…';
    notifyListeners();
    try {
      final probe = await device.probe().timeout(const Duration(seconds: 5));
      deviceOnline = probe.online;
      statusMessage = probe.online ? '已连接' : '未连接（请先连接行车记录仪 Wi-Fi）';
    } catch (e) {
      deviceOnline = false;
      statusMessage = '未连接（探测超时）';
    } finally {
      connecting = false;
      notifyListeners();
    }
    return deviceOnline;
  }

  /// 切 Tab / 设置动作前确认：已在线则直接 true；否则短探测一次。
  /// Debug 一律视为已连接，方便自测 RTSP / UI，不探测记录仪。
  Future<bool> ensureConnected() async {
    if (kDebugMode) return true;
    if (deviceOnline) return true;
    if (connecting) {
      // 已有一次连接在进行，等它结束
      while (connecting) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      return deviceOnline;
    }
    return connectDashcam();
  }

  void markDeviceOnline(bool online) {
    if (deviceOnline == online) return;
    deviceOnline = online;
    notifyListeners();
  }

  void setLiveFlip180(bool value) {
    if (liveFlip180 == value) return;
    liveFlip180 = value;
    notifyListeners();
  }

  void setStatus(String? message) {
    statusMessage = message;
    notifyListeners();
  }
}
