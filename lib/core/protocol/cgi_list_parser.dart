import 'dart:convert';

import '../../features/library/video_item.dart';
import 'date_archive.dart';
import 'device_endpoints.dart';

final _videoExt = RegExp(r'\.(mp4|mov|avi|ts|mkv)$', caseSensitive: false);

/// 解析安卓 `param.cgi?action=list&group=videodir|file&fmt=link` 的 JSON 列表
class CgiListParser {
  const CgiListParser();

  List<String> parseFolders(String body) {
    final list = _asObjectList(body);
    final folders = <String>[];
    for (final m in list) {
      final folder = _str(m, 'folder') ?? _str(m, 'Folder');
      if (folder != null && folder.isNotEmpty) folders.add(folder);
    }
    return folders;
  }

  List<({String folder, String filename})> parseFiles(String body) {
    final list = _asObjectList(body);
    final files = <({String folder, String filename})>[];
    for (final m in list) {
      final folder = _str(m, 'folder') ?? _str(m, 'Folder') ?? '';
      final filename = _str(m, 'filename') ??
          _str(m, 'Filename') ??
          _str(m, 'fileName') ??
          _str(m, 'name');
      if (filename == null || filename.isEmpty) continue;
      files.add((folder: folder, filename: filename));
    }
    return files;
  }

  VideoItem toVideoItem({
    required String host,
    required String folder,
    required String filename,
  }) {
    final url = DeviceEndpoints.fileUrl(host, folder, filename);
    // 安卓 FileUtil.getRemoteFileTime：文件名含 YYYYMMDDHHMMSS
    final stamp = RegExp(r'(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})')
        .firstMatch(filename);
    final recordedAt = stamp != null
        ? DateTime(
            int.parse(stamp.group(1)!),
            int.parse(stamp.group(2)!),
            int.parse(stamp.group(3)!),
            int.parse(stamp.group(4)!),
            int.parse(stamp.group(5)!),
            int.parse(stamp.group(6)!),
          )
        : (parseVideoDate(filename, fallback: DateTime.now()) ?? DateTime.now());

    return VideoItem(
      id: url,
      name: filename,
      recordedAt: recordedAt,
      source: VideoSource.device,
      remoteUrl: url,
    );
  }

  bool isVideoName(String name) => _videoExt.hasMatch(name);

  List<Map<String, dynamic>> _asObjectList(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return const [];
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => e.map((k, v) => MapEntry(k.toString(), v)))
            .toList();
      }
      if (decoded is Map) {
        for (final key in ['data', 'list', 'files', 'folders', 'result']) {
          final inner = decoded[key];
          if (inner is List) {
            return inner
                .whereType<Map>()
                .map((e) => e.map((k, v) => MapEntry(k.toString(), v)))
                .toList();
          }
        }
      }
    } catch (_) {}
    return const [];
  }

  String? _str(Map<String, dynamic> m, String key) {
    final v = m[key];
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }
}
