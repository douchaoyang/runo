/// 鲁诺行车记录仪协议地址（见 docs/apk_real_urls.md）
///
/// SK 列表/校时：`192.168.100.1` 的 cgi-bin。
class DeviceEndpoints {
  static const primaryHost = '192.168.100.1';
  static const rtspPort = 554;

  /// 首页提示用（用户自行到系统设置连接）
  static const tipSsid = 'Runo-HIXXXXXX';
  static const tipPassword = '88888888';

  static String httpBase(String host) => 'http://$host';

  static String root(String host) => '${httpBase(host)}/';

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

  /// `/link/` + folder + `/` + filename。
  /// folder 常带前导 `/`（如 `/mnt/sd/...`）；去掉后再拼，避免 `link//mnt`。
  static String fileUrl(String host, String folder, String filename) {
    final f = folder.startsWith('/') ? folder.substring(1) : folder;
    return '${httpBase(host)}/link/$f/$filename';
  }

  /// 主码流 RTSP 地址（仅供复制到 VLC 等外部播放器，App 内不做实时预览）
  static const rtspUrl = 'rtsp://$primaryHost:$rtspPort/cam1/h264';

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
