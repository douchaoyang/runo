import 'dart:convert';

/// 记录仪硬件分型（安卓 `LocalWIFI.isRK`，由 `cgi-bin/param.cgi?action=test` 判定）
///
/// - [sk]：响应以 `true` 开头 → `/cgi-bin/param.cgi?`，无认证
/// - [rk]：其它响应 → `/param.cgi?`，HTTP Basic `admin:admin`
///
/// 全部来源见 docs/apk_real_urls.md（jadx 源码核对）。
enum DeviceKind { sk, rk }

class DeviceEndpoints {
  static const primaryHost = '192.168.100.1';
  static const fallbackHost = '192.168.63.9';
  static const rtspPort = 554;
  static const authUser = 'admin';
  static const authPassword = 'admin';

  static const probeHosts = [primaryHost, fallbackHost];

  static String httpBase(String host) => 'http://$host';

  /// 固件调试页 the dvr www-server is ok（仅连通旁证）
  static String root(String host) => '${httpBase(host)}/';

  static String getOnline(String host) =>
      '${httpBase(host)}/server.command?command=get_online';

  /// `Constance.BASE_URL_SK`：判型用，也是 SK 机型的业务入口
  static String cgiBinParam(String host) =>
      '${httpBase(host)}/cgi-bin/param.cgi?';

  /// `Constance.BASE_URL_RK`：RK 机型业务入口（需 Basic 认证）
  static String rootParam(String host) => '${httpBase(host)}/param.cgi?';

  /// 判型请求：`LoggerMainActivity.checkDevice`
  static String kindTest(String host) => '${cgiBinParam(host)}action=test';

  static String paramBase(String host, DeviceKind kind) =>
      kind == DeviceKind.sk ? cgiBinParam(host) : rootParam(host);

  /// RK 机型 Basic 认证头；SK 不带
  static Map<String, String> authHeaders(DeviceKind kind) {
    if (kind == DeviceKind.sk) return const {};
    final token = base64Encode(utf8.encode('$authUser:$authPassword'));
    return {'Authorization': 'Basic $token'};
  }

  /// 列录像目录：`LoggerSDCardFoldersActivity`
  static String listVideoDirs(String host, DeviceKind kind) =>
      '${paramBase(host, kind)}action=list&group=videodir&fmt=link&pipe=0&type=0';

  /// 列某目录下文件：`LoggerSDCardFilesActivity`
  static String listFilesInFolder(String host, DeviceKind kind, String folder) {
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
    return '${paramBase(host, kind)}$q';
  }

  /// 单文件直链：`LoggerSDCarFileListAdapter`（下载/播放均不带认证）
  /// 裸 `/link/` 真机 404，属正常。
  static String fileUrl(String host, String folder, String filename) {
    final f = folder.replaceAll(RegExp(r'^/+|/+$'), '');
    final n = filename.replaceAll(RegExp(r'^/+'), '');
    return '${httpBase(host)}/link/$f/$n';
  }

  /// 实时流：`Player.play` → `rtsp://[user:pass@]host:554/cam1/...`
  static String rtspLive(
    String host, {
    bool secondary = false,
    bool withAuth = true,
  }) {
    final cred = withAuth ? '$authUser:$authPassword@' : '';
    return 'rtsp://$cred$host:$rtspPort/cam1/h264${secondary ? '-1' : ''}';
  }
}
