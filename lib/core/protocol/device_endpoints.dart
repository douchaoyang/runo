/// 记录仪网关与路径常量（见 docs/protocol.md）
///
/// 文件列表来自安卓逆向：`LoggerSDCardFoldersActivity` / `LoggerSDCardFilesActivity`，
/// **不是** 裸访问 `/link/`（真机对该路径返回 404）。
class DeviceEndpoints {
  static const primaryHost = '192.168.100.1';
  static const fallbackHost = '192.168.63.9';

  static const probeHosts = [primaryHost, fallbackHost];

  static String httpBase(String host) => 'http://$host';

  /// Safari 已验证：调试页 the dvr www-server is ok
  static String root(String host) => '${httpBase(host)}/';

  static String getOnline(String host) =>
      '${httpBase(host)}/server.command?command=get_online';

  static String listLogin(String host) =>
      '${httpBase(host)}/param.cgi?action=list&group=login';

  /// 安卓主页探测：`LoggerMainActivity` action=test
  static String cgiTest(String host) =>
      '${httpBase(host)}/cgi-bin/param.cgi?action=test';

  /// 列录像目录（安卓原串；先 param.cgi，再 cgi-bin）
  /// 完整清单见 docs/apk_real_urls.md
  static List<String> listVideoDirs(String host) => [
        '${httpBase(host)}/param.cgi?action=list&group=videodir&fmt=link&pipe=0&type=0',
        '${httpBase(host)}/cgi-bin/param.cgi?action=list&group=videodir&fmt=link&pipe=0&type=0',
      ];

  /// 列某目录下文件
  static List<String> listFilesInFolder(String host, String folder) {
    final q = Uri(
      queryParameters: {
        'action': 'list',
        'group': 'file',
        'fmt': 'link',
        'pipe': '0',
        'type': '0',
        'folder': folder,
      },
    ).query;
    return [
      '${httpBase(host)}/param.cgi?$q',
      '${httpBase(host)}/cgi-bin/param.cgi?$q',
    ];
  }

  /// 单文件 HTTP 直链：`/link/{folder}/{filename}`（目录本身 404 属正常）
  static String fileUrl(String host, String folder, String filename) {
    final f = folder.replaceAll(RegExp(r'^/+|/+$'), '');
    final n = filename.replaceAll(RegExp(r'^/+'), '');
    return '${httpBase(host)}/link/$f/$n';
  }

  static String rtspLive(String host, {bool secondary = false}) =>
      'rtsp://$host/cam1/h264${secondary ? '-1' : ''}';

  static String httpLiveHint(String host) => '${httpBase(host)}/cam1/h264';

  static List<String> probeUrls(String host) => [
        root(host),
        getOnline(host),
        cgiTest(host),
        listLogin(host),
        ...listVideoDirs(host),
      ];
}
