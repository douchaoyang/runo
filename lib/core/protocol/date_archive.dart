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

/// 列表行副标题：完整录制时间
String formatRecordedAt(DateTime t) =>
    DateFormat('yyyy-MM-dd HH:mm:ss').format(t);

/// 同步设备时间成功提示用，如 `2026,09,10-15:38:11`
String formatSyncTime(DateTime t) =>
    DateFormat('yyyy,MM,dd-HH:mm:ss').format(t);

/// 平铺列表：录制时间从新到旧；同一时间按文件名降序兜底
List<VideoItem> sortNewestFirst(Iterable<VideoItem> items) {
  final list = items.toList();
  list.sort((a, b) {
    final byTime = b.recordedAt.compareTo(a.recordedAt);
    if (byTime != 0) return byTime;
    return b.name.compareTo(a.name);
  });
  return list;
}
