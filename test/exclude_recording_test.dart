import 'package:flutter_test/flutter_test.dart';
import 'package:runo_driving/core/protocol/device_client.dart';
import 'package:runo_driving/features/library/video_item.dart';

void main() {
  VideoItem item(String id, DateTime at) => VideoItem(
        id: id,
        name: '$id.mp4',
        recordedAt: at,
        source: VideoSource.device,
      );

  test('excludeNewestRecording drops newest by recordedAt', () {
    final a = item('a', DateTime(2026, 12, 14, 13, 0));
    final b = item('b', DateTime(2026, 12, 14, 13, 30));
    final c = item('c', DateTime(2026, 12, 14, 12, 0));
    final out = DeviceClient.excludeNewestRecording([a, b, c]);
    expect(out.map((e) => e.id), ['a', 'c']);
  });

  test('excludeNewestRecording hides single item as recording', () {
    final only = item('only', DateTime(2026, 12, 14, 13, 0));
    expect(DeviceClient.excludeNewestRecording([only]), isEmpty);
    expect(DeviceClient.excludeNewestRecording(const []), isEmpty);
  });
}
