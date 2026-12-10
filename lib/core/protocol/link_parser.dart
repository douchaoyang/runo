import 'date_archive.dart';
import '../../features/library/video_item.dart';

final _hrefRe = RegExp(
  r'''href\s*=\s*["']([^"']+)["']''',
  caseSensitive: false,
);
final _videoExt = RegExp(r'\.(mp4|mov|avi|ts|mkv)$', caseSensitive: false);

/// 解析记录仪 `/link/` 目录页（HTML 或纯文本链接列表）
class LinkParser {
  const LinkParser();

  List<LinkEntry> parseDirectory(String body, {required String baseUrl}) {
    final base = Uri.parse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/');
    final seen = <String>{};
    final entries = <LinkEntry>[];

    void add(String raw) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty || trimmed == '/' || trimmed.startsWith('?')) return;
      if (trimmed.startsWith('javascript:') || trimmed.startsWith('#')) return;
      final uri = base.resolve(trimmed);
      final key = uri.toString();
      if (!seen.add(key)) return;
      final name = uri.pathSegments.isEmpty
          ? trimmed
          : uri.pathSegments.lastWhere((s) => s.isNotEmpty, orElse: () => trimmed);
      if (name == '..' || name == '.') return;
      final isDir = trimmed.endsWith('/') || (!_videoExt.hasMatch(name) && !uri.path.contains('.'));
      final isVideo = _videoExt.hasMatch(name);
      if (!isDir && !isVideo) {
        // 仍保留其它文件，下载时可过滤
      }
      entries.add(LinkEntry(
        name: Uri.decodeComponent(name),
        url: uri.toString(),
        isDirectory: isDir && !isVideo,
        isVideo: isVideo,
      ));
    }

    for (final m in _hrefRe.allMatches(body)) {
      add(m.group(1)!);
    }

    // 纯文本：每行一个路径
    if (entries.isEmpty) {
      for (final line in body.split(RegExp(r'[\r\n]+'))) {
        final t = line.trim();
        if (t.startsWith('http') || t.contains('/') || _videoExt.hasMatch(t)) {
          add(t);
        }
      }
    }

    return entries;
  }

  VideoItem toVideoItem(LinkEntry entry, {DateTime? fallbackTime}) {
    final parsed = parseVideoDate(entry.name, fallback: fallbackTime ?? DateTime.now());
    final at = parsed ?? DateTime.now();
    // 若文件名含时分秒，尽量拼进 recordedAt
    final timeMatch = RegExp(r'_(\d{2})(\d{2})(\d{2})').firstMatch(entry.name);
    final recordedAt = timeMatch != null
        ? DateTime(
            at.year,
            at.month,
            at.day,
            int.parse(timeMatch.group(1)!),
            int.parse(timeMatch.group(2)!),
            int.parse(timeMatch.group(3)!),
          )
        : at;

    return VideoItem(
      id: entry.url,
      name: entry.name,
      recordedAt: recordedAt,
      source: VideoSource.device,
      remoteUrl: entry.url,
    );
  }
}

class LinkEntry {
  const LinkEntry({
    required this.name,
    required this.url,
    required this.isDirectory,
    required this.isVideo,
  });

  final String name;
  final String url;
  final bool isDirectory;
  final bool isVideo;
}
