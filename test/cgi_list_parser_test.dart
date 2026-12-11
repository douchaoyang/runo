import 'package:flutter_test/flutter_test.dart';
import 'package:runo_driving/core/protocol/cgi_list_parser.dart';
import 'package:runo_driving/core/protocol/device_endpoints.dart';

void main() {
  const parser = CgiListParser();
  const host = '192.168.100.1';

  test('parseFolders / parseFiles（Gson bean 字段 folder / filename）', () {
    expect(
      parser.parseFolders('[{"folder":"20241201"},{"folder":"20241202"}]'),
      ['20241201', '20241202'],
    );
    final files = parser.parseFiles(
      '[{"folder":"20241201","filename":"F_20241201_1230451234.mp4"}]',
    );
    expect(files.single.folder, '20241201');
    expect(files.single.filename, 'F_20241201_1230451234.mp4');
  });

  test('文件名时间：前缀_YYYYMMDD_HHMMSSxxxx（安卓 formatTime 3 段规则）', () {
    final t = parser.parseRecordedAt('F_20241201_1230451234.mp4')!;
    expect(t, DateTime(2024, 12, 1, 12, 30, 45));
    expect(parser.parseRecordedAt('not-a-time.mp4'), isNull);
    expect(parser.parseRecordedAt('A_B_C_D.mp4'), isNull);
  });

  test('解析不出文件名时间时回退到目录名日期', () {
    final item = parser.toVideoItem(
      host: host,
      folder: '20240305',
      filename: 'weird.mp4',
    );
    expect(item.recordedAt, DateTime(2024, 3, 5));
  });

  test('SK：cgi-bin、无认证；RK：根 param.cgi、Basic admin:admin', () {
    expect(
      DeviceEndpoints.listVideoDirs(host, DeviceKind.sk),
      'http://192.168.100.1/cgi-bin/param.cgi?action=list&group=videodir&fmt=link&pipe=0&type=0',
    );
    expect(
      DeviceEndpoints.listVideoDirs(host, DeviceKind.rk),
      'http://192.168.100.1/param.cgi?action=list&group=videodir&fmt=link&pipe=0&type=0',
    );
    expect(DeviceEndpoints.authHeaders(DeviceKind.sk), isEmpty);
    expect(
      DeviceEndpoints.authHeaders(DeviceKind.rk)['Authorization'],
      'Basic YWRtaW46YWRtaW4=',
    );
    expect(DeviceEndpoints.kindTest(host),
        'http://192.168.100.1/cgi-bin/param.cgi?action=test');
  });

  test('列文件 URL 含 folder；直链 /link/{folder}/{file}；RTSP 554 + 账号', () {
    final u = DeviceEndpoints.listFilesInFolder(host, DeviceKind.sk, '20241201');
    expect(u, contains('group=file'));
    expect(u, contains('folder=20241201'));
    expect(
      DeviceEndpoints.fileUrl(host, '20241201', 'F_20241201_1230451234.mp4'),
      'http://192.168.100.1/link/20241201/F_20241201_1230451234.mp4',
    );
    expect(DeviceEndpoints.rtspLive(host),
        'rtsp://admin:admin@192.168.100.1:554/cam1/h264');
    expect(DeviceEndpoints.rtspLive(host, secondary: true, withAuth: false),
        'rtsp://192.168.100.1:554/cam1/h264-1');
  });
}
