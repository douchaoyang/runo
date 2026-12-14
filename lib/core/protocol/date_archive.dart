import 'package:collection/collection.dart';
import 'package:intl/intl.dart';

import '../../features/library/video_item.dart';

final _ymdCompact = RegExp(r'(20\d{2})(\d{2})(\d{2})');
final _ymdDash = RegExp(r'(20\d{2})-(\d{2})-(\d{2})');

/// 从文件名或回退时间解析录像日期（本地日）
DateTime? parseVideoDate(String name, {DateTime? fallback}) {
  final dash = _ymdDash.firstMatch(name);
  if (dash != null) {
    return DateTime(
      int.parse(dash.group(1)!),
      int.parse(dash.group(2)!),
      int.parse(dash.group(3)!),
    );
  }
  final compact = _ymdCompact.firstMatch(name);
  if (compact != null) {
    return DateTime(
      int.parse(compact.group(1)!),
      int.parse(compact.group(2)!),
      int.parse(compact.group(3)!),
    );
  }
  if (fallback != null) {
    return DateTime(fallback.year, fallback.month, fallback.day);
  }
  return null;
}

String formatArchiveDay(DateTime day) => DateFormat('yyyy-MM-dd').format(day);

/// 按日期归档，组间与组内均为新 → 旧
List<VideoDayGroup> archiveByDateNewestFirst(Iterable<VideoItem> items) {
  final map = <DateTime, List<VideoItem>>{};
  for (final item in items) {
    final day = DateTime(
      item.recordedAt.year,
      item.recordedAt.month,
      item.recordedAt.day,
    );
    map.putIfAbsent(day, () => []).add(item);
  }
  final days = map.keys.toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final day in days)
      VideoDayGroup(
        day: day,
        items: map[day]!..sort((a, b) => b.recordedAt.compareTo(a.recordedAt)),
      ),
  ];
}

class VideoDayGroup {
  VideoDayGroup({required this.day, required this.items});

  final DateTime day;
  final List<VideoItem> items;

  String get title => formatArchiveDay(day);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VideoDayGroup &&
          day == other.day &&
          const ListEquality<VideoItem>().equals(items, other.items);

  @override
  int get hashCode =>
      Object.hash(day, const ListEquality<VideoItem>().hash(items));
}
