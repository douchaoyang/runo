import 'dart:async';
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
  DeviceClient({CgiListParser? parser})
    : _parser = parser ?? const CgiListParser();

  static const _localHttpChannel = MethodChannel('com.runo.driving/local_http');

  static final _progressCallbacks = <String, void Function(int, int)>{};
  static bool _progressHandlerInstalled = false;
  static int _downloadSeq = 0;

  /// 原生下载进度通过 channel 回调 Dart（id → callback）
  static void _ensureProgressHandler() {
    if (_progressHandlerInstalled) return;
    _progressHandlerInstalled = true;
    _localHttpChannel.setMethodCallHandler((call) async {
      if (call.method == 'downloadProgress') {
        final args = call.arguments as Map<Object?, Object?>;
        final id = args['id'] as String?;
        if (id == null) return null;
        final received = (args['received'] as num?)?.toInt() ?? 0;
        final total = (args['total'] as num?)?.toInt() ?? -1;
        _progressCallbacks[id]?.call(received, total);
      }
      return null;
    });
  }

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
    final visible = excludeNewestRecording(videos);
    onStatus?.call('共 ${visible.length} 个视频'
        '${visible.length < videos.length ? '（已隐藏正在录制）' : ''}');
    return visible;
  }

  /// 正在写入的最新一段通常无法完整播放；设备列表去掉 recordedAt 最新一条。
  /// 仅 1 条时也视为录制中，整表隐藏（避免点开播不了）。
  static List<VideoItem> excludeNewestRecording(List<VideoItem> videos) {
    if (videos.isEmpty) return const [];
    if (videos.length == 1) return const [];
    VideoItem newest = videos.first;
    for (final v in videos.skip(1)) {
      if (v.recordedAt.isAfter(newest.recordedAt)) newest = v;
    }
    return videos.where((v) => v.id != newest.id).toList(growable: false);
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
    final hosts = <String>{
      activeHost ?? DeviceEndpoints.primaryHost,
      DeviceEndpoints.primaryHost,
      DeviceEndpoints.settingsHost,
    }.toList();
    final errors = <String>[];
    for (final host in hosts) {
      final url = DeviceEndpoints.formatSd(host);
      final res = await LocalHttp.get(url, timeoutMs: 30000);
      try {
        return _requireCgiSuccess(res, action: 'format', url: url);
      } catch (e) {
        errors.add('$host → $e');
      }
    }
    throw StateError(errors.join('\n'));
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
    return _requireCgiSuccess(res, action: 'writeDate', url: url);
  }

  /// 设备常返回 HTTP 200 但正文是 `error: …`；不能只看状态码。
  String _requireCgiSuccess(
    LocalHttpResponse res, {
    required String action,
    required String url,
  }) {
    if (!res.httpOk) {
      throw StateError(res.error ?? 'HTTP ${res.statusCode}\n$url');
    }
    final body = res.body.trim();
    final lower = body.toLowerCase();
    if (lower.contains('error') ||
        lower.contains('fail') ||
        lower.contains('should is')) {
      throw StateError(body.isEmpty ? '设备返回失败（$action）\n$url' : body);
    }
    if (body.contains('"code"') && !RegExp(r'"code"\s*:\s*"?200"?').hasMatch(body)) {
      throw StateError(body);
    }
    return body.isEmpty ? 'ok' : body;
  }

  /// 下载到本地；卡死 / 失败后自动重试（默认 3 次）。
  /// [stallTimeout]：进度长时间无更新则中止本轮并重试。
  Future<void> downloadToFile({
    required String url,
    required String savePath,
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
    int maxAttempts = 3,
    Duration stallTimeout = const Duration(seconds: 45),
  }) async {
    Object? lastError;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      final partPath = '$savePath.part.$attempt';
      try {
        await _downloadOnce(
          url: url,
          savePath: partPath,
          onProgress: onProgress,
          cancelToken: cancelToken,
          stallTimeout: stallTimeout,
        );
        final part = File(partPath);
        if (!await part.exists() || await part.length() < 1024) {
          throw StateError('下载结果过小或缺失（可能未下完）');
        }
        final dest = File(savePath);
        if (await dest.exists()) {
          await dest.delete();
        }
        await part.rename(savePath);
        final len = await File(savePath).length();
        onProgress?.call(len, len);
        return;
      } catch (e) {
        lastError = e;
        try {
          final part = File(partPath);
          if (await part.exists()) await part.delete();
        } catch (_) {}
        try {
          final dest = File(savePath);
          if (await dest.exists() && await dest.length() < 1024) {
            await dest.delete();
          }
        } catch (_) {}
        if (attempt >= maxAttempts) break;
        onProgress?.call(0, -1);
        await Future<void>.delayed(Duration(seconds: 2 * attempt));
      }
    }
    throw StateError(
      '下载失败（已重试 $maxAttempts 次）url=$url\n$lastError',
    );
  }

  Future<void> _downloadOnce({
    required String url,
    required String savePath,
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
    required Duration stallTimeout,
  }) async {
    Object? nativeError;
    if (Platform.isIOS) {
      try {
        await _withStallWatch(
          stallTimeout: stallTimeout,
          onProgress: onProgress,
          run: (wrapped) async {
            _ensureProgressHandler();
            final id = 'dl_${++_downloadSeq}';
            _progressCallbacks[id] = wrapped;
            try {
              await _localHttpChannel.invokeMethod<void>('download', {
                'url': url,
                'savePath': savePath,
                'id': id,
              });
            } finally {
              _progressCallbacks.remove(id);
            }
          },
        );
        final file = File(savePath);
        if (await file.exists() && await file.length() > 0) {
          return;
        }
        nativeError = 'native download empty or missing file';
      } catch (e) {
        nativeError = e;
        // 原生卡死也走 Dio 再试一轮；真正 Timeout 同样交给 Dio
      }
    }

    final token = cancelToken ?? CancelToken();
    try {
      await _withStallWatch(
        stallTimeout: stallTimeout,
        onProgress: onProgress,
        onStall: () {
          if (!token.isCancelled) token.cancel('stall');
        },
        run: (wrapped) async {
          final downloader = Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 60),
              receiveTimeout: const Duration(minutes: 30),
              sendTimeout: const Duration(seconds: 60),
              responseType: ResponseType.bytes,
              validateStatus: (s) => s != null && s < 500,
            ),
          );
          await downloader.download(
            url,
            savePath,
            cancelToken: token,
            onReceiveProgress: wrapped,
          );
        },
      );
    } catch (e) {
      throw StateError(
        '下载失败 url=$url\nnative=${nativeError ?? "n/a"}\nhttp=$e',
      );
    }
    final file = File(savePath);
    if (!await file.exists() || await file.length() == 0) {
      throw StateError(
        '下载失败 url=$url\nnative=${nativeError ?? "n/a"}\nempty file',
      );
    }
  }

  /// 进度 [stallTimeout] 无更新则抛 [TimeoutException]。
  Future<void> _withStallWatch({
    required Duration stallTimeout,
    required Future<void> Function(void Function(int, int) onProgress) run,
    void Function(int received, int total)? onProgress,
    void Function()? onStall,
  }) async {
    Timer? stallTimer;
    final stall = Completer<Object?>();

    void arm() {
      stallTimer?.cancel();
      stallTimer = Timer(stallTimeout, () {
        onStall?.call();
        if (!stall.isCompleted) {
          stall.complete(
            TimeoutException('下载进度超时（${stallTimeout.inSeconds}s 无更新）'),
          );
        }
      });
    }

    void wrapped(int received, int total) {
      arm();
      onProgress?.call(received, total);
    }

    arm();
    try {
      final winner = await Future.any<Object?>([
        run(wrapped).then<Object?>((_) => null),
        stall.future,
      ]);
      if (winner != null) throw winner;
    } finally {
      stallTimer?.cancel();
      if (!stall.isCompleted) stall.complete(null);
    }
  }
}



