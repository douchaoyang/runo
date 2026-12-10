import 'package:dio/dio.dart';

import '../../features/library/video_item.dart';
import 'device_endpoints.dart';
import 'link_parser.dart';

class DeviceProbeResult {
  const DeviceProbeResult({required this.host, required this.online});

  final String host;
  final bool online;
}

class DeviceClient {
  DeviceClient({Dio? dio, LinkParser? parser})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 4),
                receiveTimeout: const Duration(seconds: 15),
                responseType: ResponseType.plain,
                validateStatus: (s) => s != null && s < 500,
              ),
            ),
        _parser = parser ?? const LinkParser();

  final Dio _dio;
  final LinkParser _parser;

  String? activeHost;

  Future<DeviceProbeResult> probe() async {
    for (final host in DeviceEndpoints.probeHosts) {
      if (await _isReachable(host)) {
        activeHost = host;
        return DeviceProbeResult(host: host, online: true);
      }
    }
    activeHost = null;
    return const DeviceProbeResult(host: DeviceEndpoints.primaryHost, online: false);
  }

  Future<bool> _isReachable(String host) async {
    try {
      final online = await _dio.get(DeviceEndpoints.getOnline(host));
      if (online.statusCode == 200) return true;
    } catch (_) {}
    try {
      final login = await _dio.get(DeviceEndpoints.listLogin(host));
      if (login.statusCode == 200) return true;
    } catch (_) {}
    try {
      final link = await _dio.get(DeviceEndpoints.linkRoot(host));
      if (link.statusCode == 200) return true;
    } catch (_) {}
    return false;
  }

  Future<List<VideoItem>> listAllVideos({void Function(String status)? onStatus}) async {
    final host = activeHost;
    if (host == null) {
      throw StateError('设备未连接，请先探测网关');
    }
    final root = DeviceEndpoints.linkRoot(host);
    onStatus?.call('正在读取 $root');
    final videos = <VideoItem>[];
    final queue = <String>[root];
    final visited = <String>{};

    while (queue.isNotEmpty) {
      final url = queue.removeAt(0);
      if (!visited.add(url)) continue;
      onStatus?.call('读取 $url');
      late final Response<dynamic> res;
      try {
        res = await _dio.get(url);
      } catch (e) {
        onStatus?.call('跳过无法访问: $url');
        continue;
      }
      if (res.statusCode != 200 || res.data == null) continue;
      final body = res.data.toString();
      final entries = _parser.parseDirectory(body, baseUrl: url);
      for (final e in entries) {
        if (e.isVideo) {
          videos.add(_parser.toVideoItem(e));
        } else if (e.isDirectory) {
          final dirUrl = e.url.endsWith('/') ? e.url : '${e.url}/';
          if (!visited.contains(dirUrl)) queue.add(dirUrl);
        }
      }
    }

    return videos;
  }

  Future<void> downloadToFile({
    required String url,
    required String savePath,
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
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
