/// 鲁诺行车记录仪 SK 协议地址（真机已确认，见 docs/apk_real_urls.md）
///
/// 网关固定 192.168.100.1；业务入口均为 `/cgi-bin/param.cgi?`，无认证。
class DeviceEndpoints {
  static const primaryHost = '192.168.100.1';
  static const rtspPort = 554;

  /// 首页提示用（用户自行到系统设置连接）
  static const tipSsid = 'Runo-HIXXXXXX';
  static const tipPassword = '88888888';

  static String httpBase(String host) => 'http://$host';

  static String root(String host) => '${httpBase(host)}/';

  static String getOnline(String host) =>
      '${httpBase(host)}/server.command?command=get_online';

  static String cgiBinParam(String host) =>
      '${httpBase(host)}/cgi-bin/param.cgi?';

  /// 连通旁证（真机响应以 true 开头，如 true=dvr-720P@30,V100）
  static String kindTest(String host) => '${cgiBinParam(host)}action=test';

  static String listVideoDirs(String host) =>
      '${cgiBinParam(host)}action=list&group=videodir&fmt=link&pipe=0&type=0';

  static String listFilesInFolder(String host, String folder) {
    // 与安卓一致：参数值不做 URL 编码
    return '${cgiBinParam(host)}action=list&group=file&fmt=link&pipe=0&type=0&folder=$folder';
  }

  /// 安卓原样拼接：`/link/` + folder + `/` + filename（folder 可带前导 /）
  static String fileUrl(String host, String folder, String filename) {
    return '${httpBase(host)}/link/$folder/$filename';
  }

  /// 真机 VLC 无账号可播
  static String rtspLive(String host, {bool secondary = false}) {
    return 'rtsp://$host:$rtspPort/cam1/h264${secondary ? '-1' : ''}';
  }

  static String formatSd(String host) => '${cgiBinParam(host)}action=format';

  static String writeDate(
    String host, {
    required String yyyyMMdd,
    required String hour,
    required String minute,
    required String second,
  }) {
    return '${cgiBinParam(host)}action=writeDate&Date=$yyyyMMdd'
        '&Hour=$hour&Minute=$minute&Second=$second'
        '&SetNow=0&TimeZone=GMT-0800';
  }
}
