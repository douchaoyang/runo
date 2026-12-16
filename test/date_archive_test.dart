import 'package:flutter_test/flutter_test.dart';
import 'package:runo_driving/core/protocol/date_archive.dart';
import 'package:runo_driving/features/library/video_item.dart';

void main() {
  test('parseVideoDate from compact and dashed names', () {
    expect(parseVideoDate('20260310_143000_F.mp4'), DateTime(2026, 3, 10));
    expect(parseVideoDate('clip-2026-03-09-rear.mp4'), DateTime(2026, 3, 9));
  });

  test('sortNewestFirst flattens items by recordedAt descending', () {
    final items = [
      VideoItem(
        id: '1',
        name: '20260309_100000.mp4',
        recordedAt: DateTime(2026, 3, 9, 10),
        source: VideoSource.local,
      ),
      VideoItem(
        id: '2',
        name: '20260310_090000.mp4',
        recordedAt: DateTime(2026, 3, 10, 9),
        source: VideoSource.local,
      ),
      VideoItem(
        id: '3',
        name: '20260310_150000.mp4',
        recordedAt: DateTime(2026, 3, 10, 15),
        source: VideoSource.local,
      ),
    ];
    final sorted = sortNewestFirst(items);
    expect(sorted.map((e) => e.id).toList(), ['3', '2', '1']);
  });

  test('sortNewestFirst breaks ties by name descending', () {
    final items = [
      VideoItem(
        id: 'a',
        name: 'RUNOREC_20260310_090000.mp4',
        recordedAt: DateTime(2026, 3, 10, 9),
        source: VideoSource.local,
      ),
      VideoItem(
        id: 'b',
        name: 'RUNOREC_20260310_090001.mp4',
        recordedAt: DateTime(2026, 3, 10, 9),
        source: VideoSource.local,
      ),
    ];
    final sorted = sortNewestFirst(items);
    expect(sorted.map((e) => e.id).toList(), ['b', 'a']);
  });

  test('formatRecordedAt shows full time', () {
    expect(
      formatRecordedAt(DateTime(2026, 3, 10, 9, 5, 7)),
      '2026-03-10 09:05:07',
    );
  });

  test('formatSyncTime uses yyyy,MM,dd-HH:mm:ss', () {
    expect(
      formatSyncTime(DateTime(2026, 9, 10, 15, 38, 11)),
      '2026,09,10-15:38:11',
    );
  });
}
