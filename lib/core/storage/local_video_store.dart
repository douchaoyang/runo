import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../features/library/video_item.dart';
import '../protocol/cgi_list_parser.dart';
import '../protocol/date_archive.dart';

class LocalVideoStore {
  Future<Directory> videosDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'videos'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> tempDir() async {
    final tmp = await getTemporaryDirectory();
    final dir = Directory(p.join(tmp.path, 'share_videos'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<String> pathForRemoteName(String fileName) async {
    final dir = await videosDir();
    final safe = fileName.replaceAll(RegExp(r'[\\/]+'), '_');
    return p.join(dir.path, safe);
  }

  Future<List<VideoItem>> listLocal() async {
    final dir = await videosDir();
    final files = await dir
        .list()
        .where((e) => e is File)
        .cast<File>()
        .toList();
    final items = <VideoItem>[];
    for (final file in files) {
      final name = p.basename(file.path);
      if (!RegExp(
        r'\.(mp4|mov|avi|ts|mkv)$',
        caseSensitive: false,
      ).hasMatch(name)) {
        continue;
      }
      final stat = await file.stat();
      final day =
          parseVideoDate(name, fallback: stat.modified) ?? stat.modified;
      final timeMatch = RegExp(r'_(\d{2})(\d{2})(\d{2})').firstMatch(name);
      final recordedAt = timeMatch != null
          ? DateTime(
              day.year,
              day.month,
              day.day,
              int.parse(timeMatch.group(1)!),
              int.parse(timeMatch.group(2)!),
              int.parse(timeMatch.group(3)!),
            )
          : day;
      items.add(
        VideoItem(
          id: file.path,
          name: name,
          displayName: const CgiListParser().displayName(name),
          recordedAt: recordedAt,
          source: VideoSource.local,
          localPath: file.path,
          sizeBytes: stat.size,
        ),
      );
    }
    return items;
  }

  Future<bool> existsForName(String fileName) async {
    final path = await pathForRemoteName(fileName);
    return File(path).exists();
  }

  /// 删除本地已下载文件；不存在视为成功。
  Future<void> deleteFile(String path) async {
    final f = File(path);
    if (await f.exists()) {
      await f.delete();
    }
  }
}
