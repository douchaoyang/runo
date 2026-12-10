/// 记录仪网关与路径常量（见 docs/protocol.md）
class DeviceEndpoints {
  static const primaryHost = '192.168.100.1';
  static const fallbackHost = '192.168.63.9';

  static const probeHosts = [primaryHost, fallbackHost];

  static String httpBase(String host) => 'http://$host';

  static String getOnline(String host) =>
      '${httpBase(host)}/server.command?command=get_online';

  static String listLogin(String host) =>
      '${httpBase(host)}/param.cgi?action=list&group=login';

  static String linkRoot(String host) => '${httpBase(host)}/link/';

  static String rtspLive(String host, {bool secondary = false}) =>
      'rtsp://$host/cam1/h264${secondary ? '-1' : ''}';

  /// 列表回放/下载优先 HTTP；实时预览用 RTSP（系统播放器可能不支持，UI 会提示）
  static String httpLiveHint(String host) => '${httpBase(host)}/cam1/h264';
}
