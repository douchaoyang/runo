import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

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

/// 网关不可达（未连 Wi‑Fi / 超时等），属预期内失败，不应卡死 App。
class DeviceOfflineException implements Exception {
  DeviceOfflineException({required this.host, required this.detail});

  final String host;
  final String detail;

  @override
  String toString() => '无法访问记录仪 $host。请确认已连上记录仪 Wi‑Fi 后再试。\n$detail';
}

class DeviceClient {
  DeviceClient({Dio? dio, CgiListParser? parser})
    : _dio =
          dio ??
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

  /// 轻量连通：`GET action=test`，响应以 true 开头即在线（SK）。
  Future<bool> ping(String host) async {
    try {
      final res =
          await LocalHttp.get(
            DeviceEndpoints.kindTest(host),
            timeoutMs: 2500,
          ).timeout(
            const Duration(milliseconds: 3000),
            onTimeout: () => const LocalHttpResponse(
              ok: false,
              statusCode: 0,
              body: '',
              error: '请求超时',
              errorCode: -1001,
            ),
          );
      if (!res.ok) {
        lastProbeDetail =
            '连通失败：${res.error ?? 'HTTP ${res.statusCode}'}（code=${res.errorCode}）';
        return false;
      }
      final body = res.body.trim();
      final ok = body.startsWith('true');
      lastProbeDetail = ok ? '已连通（$body）' : 'action=test 响应非 true：$body';
      // SK 真机为 true=…；即使异常响应，有 HTTP 体也视为可达
      return res.httpOk;
    } catch (e) {
      lastProbeDetail = '连通异常：$e';
      return false;
    }
  }

  Future<DeviceProbeResult> probe() async {
    final host = activeHost ?? DeviceEndpoints.primaryHost;
    final online = await ping(host);
    if (online) {
      activeHost = host;
      return DeviceProbeResult(
        host: host,
        online: true,
        detail: lastProbeDetail,
      );
    }
    final root = await LocalHttp.get(
      DeviceEndpoints.root(host),
      timeoutMs: 2000,
    );
    if (root.httpOk) {
      activeHost = host;
      lastProbeDetail = '/ → HTTP ${root.statusCode}';
      return DeviceProbeResult(
        host: host,
        online: true,
        detail: lastProbeDetail,
      );
    }
    lastProbeDetail =
        'action=test → $lastProbeDetail\n/ → ${root.error ?? 'HTTP ${root.statusCode}'}';
    return DeviceProbeResult(
      host: host,
      online: false,
      detail: lastProbeDetail,
    );
  }

  Future<List<VideoItem>> listAllVideos({
    void Function(String status)? onStatus,
  }) async {
    final host = activeHost ?? DeviceEndpoints.primaryHost;
    activeHost = host;

    onStatus?.call('检查连通…');
    final online = await ping(host);
    if (!online) {
      throw DeviceOfflineException(
        host: host,
        detail: lastProbeDetail ?? '无响应',
      );
    }
    onStatus?.call('拉取录像目录…');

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
        videos.add(
          _parser.toVideoItem(host: host, folder: dir, filename: name),
        );
      }
    }
    onStatus?.call('共 ${videos.length} 个视频');
    return videos;
  }

  Future<List<String>> _fetchFolders(
    String host, {
    void Function(String status)? onStatus,
  }) async {
    final url = DeviceEndpoints.listVideoDirs(host);
    onStatus?.call('GET $url');
    final res = await LocalHttp.get(url, timeoutMs: 12000);
    if (!res.httpOk) {
      throw StateError('列目录失败：${res.error ?? 'HTTP ${res.statusCode}'}\n$url');
    }
    return _parser.parseFolders(res.body);
  }

  Future<List<({String folder, String filename})>> _fetchFiles(
    String host,
    String folder, {
    void Function(String status)? onStatus,
  }) async {
    final url = DeviceEndpoints.listFilesInFolder(host, folder);
    final res = await LocalHttp.get(url, timeoutMs: 15000);
    if (!res.httpOk) {
      onStatus?.call('$folder 失败 ${res.error ?? 'HTTP ${res.statusCode}'}');
      return const [];
    }
    return _parser.parseFiles(res.body);
  }

  Future<String> formatSd() async {
    final host = activeHost ?? DeviceEndpoints.primaryHost;
    final res = await LocalHttp.get(
      DeviceEndpoints.formatSd(host),
      timeoutMs: 30000,
    );
    if (!res.httpOk) {
      throw StateError(res.error ?? 'HTTP ${res.statusCode}');
    }
    return res.body;
  }

  Future<String> syncDeviceTime([DateTime? now]) async {
    final host = activeHost ?? DeviceEndpoints.primaryHost;
    final t = now ?? DateTime.now();
    final date = DateFormat('yyyyMMdd').format(t);
    final hour = DateFormat('HH').format(t);
    final minute = DateFormat('mm').format(t);
    final second = DateFormat('ss').format(t);
    final url = DeviceEndpoints.writeDate(
      host,
      yyyyMMdd: date,
      hour: hour,
      minute: minute,
      second: second,
    );
    final res = await LocalHttp.get(url, timeoutMs: 5000);
    if (!res.httpOk) {
      throw StateError(res.error ?? 'HTTP ${res.statusCode}');
    }
    return res.body;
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
