import 'dart:convert';

import '../../features/library/video_item.dart';
import 'device_endpoints.dart';

final _videoExt = RegExp(r'\.(mp4|mov|avi|ts|mkv)$', caseSensitive: false);

/// 解析安卓 `param.cgi?action=list&group=videodir|file&fmt=link` 的 JSON 列表
/// （Gson `List<LoggerRemoteFolderResult>` / `List<LoggerRemoteFileResult>`）
class CgiListParser {
  const CgiListParser();

  List<String> parseFolders(String body) {
    final folders = <String>[];
    for (final m in _asObjectList(body)) {
      final folder = _str(m, 'folder');
      if (folder != null) folders.add(folder);
    }
    return folders;
  }

  List<({String folder, String filename})> parseFiles(String body) {
    final files = <({String folder, String filename})>[];
    for (final m in _asObjectList(body)) {
      final filename = _str(m, 'filename');
      if (filename == null) continue;
      files.add((folder: _str(m, 'folder') ?? '', filename: filename));
    }
    return files;
  }

  /// 安卓 `LoggerSDCarFileListAdapter.formatTime`：
  /// 文件名按 `_` 切 3 段，第 2 段为 8 位日期 `YYYYMMDD`，
  /// 第 3 段为 10 位，前 6 位为 `HHMMSS`（去扩展名前的末 4 位忽略）。
  /// 解析失败返回 null。
  DateTime? parseRecordedAt(String filename) {
    final dot = filename.lastIndexOf('.');
    final stem = dot > 0 ? filename.substring(0, dot) : filename;
    final parts = stem.split('_');
    if (parts.length != 3) return null;
    final date = parts[1];
    final time = parts[2];
    if (date.length != 8 || time.length < 6) return null;
    try {
      return DateTime(
        int.parse(date.substring(0, 4)),
        int.parse(date.substring(4, 6)),
        int.parse(date.substring(6, 8)),
        int.parse(time.substring(0, 2)),
        int.parse(time.substring(2, 4)),
        int.parse(time.substring(4, 6)),
      );
    } catch (_) {
      return null;
    }
  }

  VideoItem toVideoItem({
    required String host,
    required String folder,
    required String filename,
  }) {
    final url = DeviceEndpoints.fileUrl(host, folder, filename);
    return VideoItem(
      id: url,
      name: filename,
      // 解析不出时回退到目录名（多为 YYYYMMDD），再回退到当前时间
      recordedAt: parseRecordedAt(filename) ??
          _fromFolder(folder) ??
          DateTime.now(),
      source: VideoSource.device,
      remoteUrl: url,
    );
  }

  bool isVideoName(String name) => _videoExt.hasMatch(name);

  DateTime? _fromFolder(String folder) {
    final m = RegExp(r'(\d{4})-?(\d{2})-?(\d{2})').firstMatch(folder);
    if (m == null) return null;
    return DateTime(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }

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
