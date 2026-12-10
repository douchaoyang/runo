import 'package:flutter_test/flutter_test.dart';
import 'package:runo_driving/core/protocol/date_archive.dart';
import 'package:runo_driving/features/library/video_item.dart';

void main() {
  test('parseVideoDate from compact and dashed names', () {
    expect(parseVideoDate('20260310_143000_F.mp4'), DateTime(2026, 3, 10));
    expect(parseVideoDate('clip-2026-03-09-rear.mp4'), DateTime(2026, 3, 9));
  });

  test('archiveByDateNewestFirst sorts days and items descending', () {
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
    final groups = archiveByDateNewestFirst(items);
    expect(groups.length, 2);
    expect(groups.first.title, '2026-03-10');
    expect(groups.first.items.map((e) => e.id).toList(), ['3', '2']);
    expect(groups.last.title, '2026-03-09');
  });
}
