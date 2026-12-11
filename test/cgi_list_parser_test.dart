import 'package:flutter_test/flutter_test.dart';
import 'package:runo_driving/core/protocol/cgi_list_parser.dart';
import 'package:runo_driving/core/protocol/device_endpoints.dart';

void main() {
  const parser = CgiListParser();

  test('parseFolders from JSON array', () {
    const body = '[{"folder":"20241201"},{"folder":"20241202"}]';
    expect(parser.parseFolders(body), ['20241201', '20241202']);
  });

  test('parseFiles and fileUrl', () {
    const body =
        '[{"folder":"20241201","filename":"20241201123045_F.mp4"}]';
    final files = parser.parseFiles(body);
    expect(files.length, 1);
    expect(files.first.folder, '20241201');
    expect(files.first.filename, '20241201123045_F.mp4');

    final item = parser.toVideoItem(
      host: DeviceEndpoints.primaryHost,
      folder: files.first.folder,
      filename: files.first.filename,
    );
    expect(
      item.remoteUrl,
      'http://192.168.100.1/link/20241201/20241201123045_F.mp4',
    );
    expect(item.recordedAt.year, 2024);
    expect(item.recordedAt.month, 12);
    expect(item.recordedAt.day, 1);
    expect(item.recordedAt.hour, 12);
    expect(item.recordedAt.minute, 30);
    expect(item.recordedAt.second, 45);
  });

  test('list endpoints match Android APK', () {
    final dirs = DeviceEndpoints.listVideoDirs('192.168.100.1');
    expect(
      dirs.first,
      'http://192.168.100.1/param.cgi?action=list&group=videodir&fmt=link&pipe=0&type=0',
    );
    final files = DeviceEndpoints.listFilesInFolder('192.168.100.1', '20241201');
    expect(files.first.contains('group=file'), isTrue);
    expect(files.first.contains('folder=20241201'), isTrue);
  });
}
