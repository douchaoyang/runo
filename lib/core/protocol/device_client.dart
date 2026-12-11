import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

import '../../features/library/video_item.dart';
import 'cgi_list_parser.dart';
import 'device_endpoints.dart';
import 'local_http.dart';

class DeviceProbeResult {
  const DeviceProbeResult({
    required this.host,
    required this.online,
    this.detail,
  });

  final String host;
  final bool online;
  final String? detail;
}

class DeviceClient {
  DeviceClient({Dio? dio, CgiListParser? parser})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 4),
                receiveTimeout: const Duration(seconds: 15),
                responseType: ResponseType.plain,
                validateStatus: (s) => s != null && s < 500,
              ),
            ),
        _parser = parser ?? const CgiListParser();

  static const _localHttpChannel = MethodChannel('com.runo.driving/local_http');

  final Dio _dio;
  final CgiListParser _parser;

  String? activeHost;
  String? lastProbeDetail;

  Future<DeviceProbeResult> probe() async {
    await LocalHttp.prepareLocalNetworkPermission();
    await Future<void>.delayed(const Duration(milliseconds: 400));

    final logs = <String>[];
    for (final host in DeviceEndpoints.probeHosts) {
      for (final url in DeviceEndpoints.probeUrls(host)) {
        final res = await LocalHttp.get(url, timeoutMs: 4000);
        if (_looksLikeDevice(res)) {
          activeHost = host;
          lastProbeDetail = 'OK $url → HTTP ${res.statusCode}';
          return DeviceProbeResult(host: host, online: true, detail: lastProbeDetail);
        }
        logs.add('$url → ${res.error ?? 'HTTP ${res.statusCode}'}');
      }
    }
    activeHost = null;
    lastProbeDetail = logs.isEmpty ? '无探测结果' : logs.join('\n');
    return DeviceProbeResult(
      host: DeviceEndpoints.primaryHost,
      online: false,
      detail: lastProbeDetail,
    );
  }

  bool _looksLikeDevice(LocalHttpResponse res) {
    if (!res.httpOk) return false;
    final body = res.body.toLowerCase();
    if (body.contains('dvr') ||
        body.contains('www-server') ||
        body.contains('param.cgi') ||
        body.contains('server.command') ||
        body.contains('folder') ||
        body.contains('{"value"') ||
        body.contains('login')) {
      return true;
    }
    return res.statusCode == 200 && res.body.trim().isNotEmpty;
  }

  /// 安卓逻辑：videodir → 各 folder 下 file → URL `/link/{folder}/{filename}`
  Future<List<VideoItem>> listAllVideos({void Function(String status)? onStatus}) async {
    final host = activeHost;
    if (host == null) {
      throw StateError('设备未连接，请先设置网关');
    }

    onStatus?.call('正在拉取录像目录（param.cgi group=videodir）…');
    final folders = await _fetchFolders(host, onStatus: onStatus);
    if (folders.isEmpty) {
      onStatus?.call('未拿到目录列表');
      return const [];
    }

    final videos = <VideoItem>[];
    for (final folder in folders) {
      onStatus?.call('读取目录 $folder …');
      final files = await _fetchFiles(host, folder, onStatus: onStatus);
      for (final f in files) {
        final name = f.filename;
        if (!_parser.isVideoName(name)) continue;
        final dir = f.folder.isNotEmpty ? f.folder : folder;
        videos.add(_parser.toVideoItem(host: host, folder: dir, filename: name));
      }
    }
    onStatus?.call('共 ${videos.length} 个视频');
    return videos;
  }

  Future<List<String>> _fetchFolders(
    String host, {
    void Function(String status)? onStatus,
  }) async {
    for (final url in DeviceEndpoints.listVideoDirs(host)) {
      onStatus?.call('GET $url');
      final res = await LocalHttp.get(url, timeoutMs: 12000);
      if (!res.httpOk) {
        onStatus?.call('失败 ${res.error ?? res.statusCode}');
        continue;
      }
      final folders = _parser.parseFolders(res.body);
      if (folders.isNotEmpty) return folders;
      onStatus?.call('响应非预期目录 JSON（${res.body.length} 字节）');
    }
    return const [];
  }

  Future<List<({String folder, String filename})>> _fetchFiles(
    String host,
    String folder, {
    void Function(String status)? onStatus,
  }) async {
    for (final url in DeviceEndpoints.listFilesInFolder(host, folder)) {
      final res = await LocalHttp.get(url, timeoutMs: 15000);
      if (!res.httpOk) {
        onStatus?.call('$folder 失败 ${res.error ?? res.statusCode}');
        continue;
      }
      final files = _parser.parseFiles(res.body);
      if (files.isNotEmpty) return files;
    }
    return const [];
  }

  Future<void> downloadToFile({
    required String url,
    required String savePath,
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (Platform.isIOS) {
      try {
        await _localHttpChannel.invokeMethod<void>('download', {
          'url': url,
          'savePath': savePath,
        });
        final file = File(savePath);
        if (await file.exists() && await file.length() > 0) {
          onProgress?.call(await file.length(), await file.length());
          return;
        }
      } catch (_) {}
    }
    await _dio.download(
      url,
      savePath,
      cancelToken: cancelToken,
      onReceiveProgress: onProgress,
      options: Options(
        responseType: ResponseType.bytes,
        receiveTimeout: const Duration(minutes: 30),
      ),
    );
  }
}
