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
    this.kind,
    this.detail,
  });

  final String host;
  final bool online;
  final DeviceKind? kind;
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

  /// 硬件分型；未判型前默认按 SK（与安卓 `isRK` 默认 false 一致）
  DeviceKind kind = DeviceKind.sk;
  String? lastProbeDetail;

  /// 安卓 `checkDevice`：`GET /cgi-bin/param.cgi?action=test`，
  /// 响应以 `true` 开头 → SK；否则 → RK。
  /// 返回判型结果；设备完全不可达时返回 null（含超时，不抛异常）。
  Future<DeviceKind?> detectKind(String host) async {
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
            '判型失败：${res.error ?? 'HTTP ${res.statusCode}'}（code=${res.errorCode}）';
        return null;
      }
      final body = res.body.trim();
      final k = body.startsWith('true') ? DeviceKind.sk : DeviceKind.rk;
      kind = k;
      final preview = body.replaceAll('\n', ' ');
      lastProbeDetail =
          '判型 ${k.name.toUpperCase()}（action=test → HTTP ${res.statusCode}，'
          '响应前 20 字：${preview.substring(0, preview.length.clamp(0, 20))}）';
      return k;
    } catch (e) {
      lastProbeDetail = '判型异常：$e';
      return null;
    }
  }

  Future<DeviceProbeResult> probe() async {
    // 只探主网关，避免多 IP × 多 URL 串行超时把界面拖死
    final host = activeHost ?? DeviceEndpoints.primaryHost;
    final k = await detectKind(host);
    if (k != null) {
      activeHost = host;
      return DeviceProbeResult(
        host: host,
        online: true,
        kind: k,
        detail: lastProbeDetail,
      );
    }
    final root = await LocalHttp.get(
      DeviceEndpoints.root(host),
      timeoutMs: 2000,
    );
    if (root.httpOk) {
      activeHost = host;
      lastProbeDetail =
          '${DeviceEndpoints.root(host)} → HTTP ${root.statusCode}（未判型，按 SK）';
      return DeviceProbeResult(
        host: host,
        online: true,
        kind: kind,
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

  /// 安卓逻辑：videodir → 各 folder 下 file → URL `/link/{folder}/{filename}`
  /// 列表前先判型，RK 机型带 Basic 认证。
  Future<List<VideoItem>> listAllVideos({
    void Function(String status)? onStatus,
  }) async {
    final host = activeHost;
    if (host == null) {
      throw StateError('设备未连接，请先设置网关');
    }

    onStatus?.call('判型…');
    final k = await detectKind(host);
    if (k == null) {
      throw DeviceOfflineException(
        host: host,
        detail: lastProbeDetail ?? '无响应',
      );
    }
    onStatus?.call('机型 ${k.name.toUpperCase()}，拉取录像目录…');

    final headers = DeviceEndpoints.authHeaders(k);
    final folders = await _fetchFolders(host, k, headers, onStatus: onStatus);
    if (folders.isEmpty) {
      onStatus?.call('未拿到目录列表');
      return const [];
    }

    final videos = <VideoItem>[];
    for (final folder in folders) {
      onStatus?.call('读取目录 $folder …');
      final files = await _fetchFiles(
        host,
        k,
        headers,
        folder,
        onStatus: onStatus,
      );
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
    String host,
    DeviceKind k,
    Map<String, String> headers, {
    void Function(String status)? onStatus,
  }) async {
    final url = DeviceEndpoints.listVideoDirs(host, k);
    onStatus?.call('GET $url');
    final res = await LocalHttp.get(url, timeoutMs: 12000, headers: headers);
    if (!res.httpOk) {
      throw StateError('列目录失败：${res.error ?? 'HTTP ${res.statusCode}'}\n$url');
    }
    final folders = _parser.parseFolders(res.body);
    if (folders.isEmpty) {
      final head = res.body.trim();
      onStatus?.call(
        '目录响应无 folder 字段：${head.substring(0, head.length.clamp(0, 120))}',
      );
    }
    return folders;
  }

  Future<List<({String folder, String filename})>> _fetchFiles(
    String host,
    DeviceKind k,
    Map<String, String> headers,
    String folder, {
    void Function(String status)? onStatus,
  }) async {
    final url = DeviceEndpoints.listFilesInFolder(host, k, folder);
    final res = await LocalHttp.get(url, timeoutMs: 15000, headers: headers);
    if (!res.httpOk) {
      onStatus?.call('$folder 失败 ${res.error ?? 'HTTP ${res.statusCode}'}');
      return const [];
    }
    return _parser.parseFiles(res.body);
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
