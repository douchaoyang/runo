import 'dart:convert';

import '../../features/library/video_item.dart';
import 'device_endpoints.dart';

final _videoExt = RegExp(r'\.(mp4|mov|avi|ts|mkv)$', caseSensitive: false);
final _folderStamp = RegExp(r'(\d{4})Y(\d{2})M(\d{2})D(\d{2})H');
final _displayNameRe = RegExp(r'(?:^|_)(\d{8}_\d{6})(?:\D|$)');

/// 解析安卓 `param.cgi?action=list&group=videodir|file&fmt=link` 的 JSON 列表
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

  /// `RUNOREC_20260320_110028.mp4` → `20260320_110028`
  String displayName(String filename) {
    final stem = _stem(filename);
    final parts = stem.split('_');
    if (parts.length >= 3) {
      final date = parts[parts.length - 2];
      final time = parts[parts.length - 1];
      if (date.length == 8 && time.length >= 6 && _isDigits(date)) {
        return '${date}_${time.substring(0, 6)}';
      }
    }
    final m = _displayNameRe.firstMatch(stem);
    if (m != null) return m.group(1)!;
    return stem;
  }

  /// 去扩展名后按 `_` 三段：前缀_YYYYMMDD_HHMMSS…
  DateTime? parseRecordedAt(String filename) {
    final stem = _stem(filename);
    final parts = stem.split('_');
    if (parts.length < 3) return null;
    final date = parts[parts.length - 2];
    final time = parts[parts.length - 1];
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
      displayName: displayName(filename),
      recordedAt:
          parseRecordedAt(filename) ?? _fromFolder(folder) ?? DateTime.now(),
      source: VideoSource.device,
      remoteUrl: url,
    );
  }

  bool isVideoName(String name) => _videoExt.hasMatch(name);

  DateTime? _fromFolder(String folder) {
    final stamp = _folderStamp.firstMatch(folder);
    if (stamp != null) {
      return DateTime(
        int.parse(stamp.group(1)!),
        int.parse(stamp.group(2)!),
        int.parse(stamp.group(3)!),
        int.parse(stamp.group(4)!),
      );
    }
    final m = RegExp(r'(\d{4})-?(\d{2})-?(\d{2})').firstMatch(folder);
    if (m == null) return null;
    return DateTime(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }

  String _stem(String filename) {
    final dot = filename.lastIndexOf('.');
    return dot > 0 ? filename.substring(0, dot) : filename;
  }

  bool _isDigits(String s) {
    for (var i = 0; i < s.length; i++) {
      final c = s.codeUnitAt(i);
      if (c < 0x30 || c > 0x39) return false;
    }
    return true;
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
