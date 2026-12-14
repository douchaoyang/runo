import 'package:flutter_test/flutter_test.dart';
import 'package:runo_driving/core/protocol/cgi_list_parser.dart';
import 'package:runo_driving/core/protocol/device_endpoints.dart';

void main() {
  const parser = CgiListParser();
  const host = '192.168.100.1';

  test('parseFolders / parseFiles（真机 JSON）', () {
    expect(
      parser.parseFolders(
        '[{"folder":"2026Y03M20D11H"},{"folder":"2026Y03M20D10H"}]',
      ),
      ['2026Y03M20D11H', '2026Y03M20D10H'],
    );
    final files = parser.parseFiles(
      '[{"folder":"/mnt/sd/video/pipe0/2026Y03M20D11H",'
      '"filename":"RUNOREC_20260320_114202.mp4"}]',
    );
    expect(files.single.folder, '/mnt/sd/video/pipe0/2026Y03M20D11H');
    expect(files.single.filename, 'RUNOREC_20260320_114202.mp4');
  });

  test('displayName：RUNOREC_YYYYMMDD_HHMMSS.mp4 → YYYYMMDD_HHMMSS', () {
    expect(
      parser.displayName('RUNOREC_20260320_110028.mp4'),
      '20260320_110028',
    );
  });

  test('文件名时间：RUNOREC_YYYYMMDD_HHMMSS', () {
    final t = parser.parseRecordedAt('RUNOREC_20260320_114202.mp4')!;
    expect(t, DateTime(2026, 3, 20, 11, 42, 2));
    expect(parser.parseRecordedAt('not-a-time.mp4'), isNull);
  });

  test('全路径目录名可解析小时戳', () {
    final item = parser.toVideoItem(
      host: host,
      folder: '/mnt/sd/video/pipe0/2026Y03M20D11H',
      filename: 'weird.mp4',
    );
    expect(item.recordedAt, DateTime(2026, 3, 20, 11));
  });

  test('SK 列表 URL 无认证', () {
    expect(
      DeviceEndpoints.listVideoDirs(host),
      'http://192.168.100.1/cgi-bin/param.cgi?action=list&group=videodir&fmt=link&pipe=0&type=0',
    );
    expect(
      DeviceEndpoints.kindTest(host),
      'http://192.168.100.1/cgi-bin/param.cgi?action=test',
    );
  });

  test('直链去掉 folder 前导斜杠，避免 link//；RTSP 无账号', () {
    expect(
      DeviceEndpoints.fileUrl(
        host,
        '/mnt/sd/video/pipe0/2026Y03M20D11H',
        'RUNOREC_20260320_114202.mp4',
      ),
      'http://192.168.100.1/link/mnt/sd/video/pipe0/2026Y03M20D11H/RUNOREC_20260320_114202.mp4',
    );
    expect(
      DeviceEndpoints.rtspLive(host),
      'rtsp://192.168.100.1:554/cam1/h264',
    );
    expect(
      DeviceEndpoints.rtspLive(host, secondary: true),
      'rtsp://192.168.100.1:554/cam1/h264-1',
    );
  });
}
