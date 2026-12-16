import 'package:flutter_test/flutter_test.dart';
import 'package:runo_driving/core/protocol/device_client.dart';

void main() {
  test('dropFirstFileInNewestFolder only for folderIndex 0', () {
    final files = ['a.mp4', 'b.mp4', 'c.mp4'];
    expect(DeviceClient.dropFirstFileInNewestFolder(files, folderIndex: 0), [
      'b.mp4',
      'c.mp4',
    ]);
    expect(
      DeviceClient.dropFirstFileInNewestFolder(files, folderIndex: 1),
      files,
    );
  });

  test('dropFirstFileInNewestFolder empty stays empty', () {
    expect(
      DeviceClient.dropFirstFileInNewestFolder<String>(
        const [],
        folderIndex: 0,
      ),
      isEmpty,
    );
  });

  test('dropFirstFileInNewestFolder single file becomes empty', () {
    expect(
      DeviceClient.dropFirstFileInNewestFolder(['only.mp4'], folderIndex: 0),
      isEmpty,
    );
  });
}
