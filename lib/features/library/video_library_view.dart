import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../core/error/field_error_log.dart';
import '../../core/protocol/date_archive.dart';
import '../../core/protocol/device_client.dart';
import '../player/fullscreen_player_overlay.dart';
import 'video_item.dart';

enum LibraryKind { device, local }

class VideoLibraryView extends StatefulWidget {
  const VideoLibraryView({super.key, required this.kind});

  final LibraryKind kind;

  @override
  VideoLibraryViewState createState() => VideoLibraryViewState();
}

class VideoLibraryViewState extends State<VideoLibraryView> {
  List<VideoDayGroup> _groups = [];
  bool _loading = false;
  String? _error;
  String? _progress;
  final _downloading = <String>{};

  @override
  void initState() {
    super.initState();
    // 本地列表可立即加载；设备列表等用户进入该页或下拉时再请求，
    // 避免启动时后台打网关超时把整个 App 卡住。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.kind == LibraryKind.local) {
        refresh();
      }
    });
  }

  Future<void> refresh() async {
    final app = context.read<AppState>();
    setState(() {
      _loading = true;
      _error = null;
      _progress = null;
    });
    try {
      List<VideoItem> items;
      if (widget.kind == LibraryKind.local) {
        items = await app.localVideos.listLocal();
      } else {
        final host = app.deviceHost ?? '192.168.100.1';
        if (app.deviceHost == null) {
          await app.useKnownHost(host, probe: false);
        }
        items = await app.device.listAllVideos(
          onStatus: (s) {
            if (mounted) setState(() => _progress = s);
          },
        );
        app.markDeviceOnline(true);
        // 标记已下载
        final marked = <VideoItem>[];
        for (final v in items) {
          final path = await app.localVideos.pathForRemoteName(v.name);
          final exists = await app.localVideos.existsForName(v.name);
          marked.add(exists ? v.copyWith(localPath: path) : v);
        }
        items = marked;
      }
      if (!mounted) return;
      setState(() {
        _groups = archiveByDateNewestFirst(items);
        _loading = false;
        _progress = null;
      });
    } on DeviceOfflineException catch (e, st) {
      if (!mounted) return;
      context.read<AppState>().markDeviceOnline(false);
      setState(() {
        _loading = false;
        _error = e.toString();
        _progress = null;
      });
      // 超时/离线属预期：只记日志，不弹置顶条挡界面
      await context.read<FieldErrorLog>().report(
        title: '设备暂不可达',
        error: e,
        stackTrace: st,
        contextLabel: '录像库 · device',
        showBanner: false,
      );
    } catch (e, st) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
        _progress = null;
      });
      final offlineLike =
          e.toString().contains('超时') ||
          e.toString().contains('-1001') ||
          e.toString().contains('timed out');
      await context.read<FieldErrorLog>().report(
        title: widget.kind == LibraryKind.device ? '刷新设备列表失败' : '刷新本地列表失败',
        error: e,
        stackTrace: st,
        contextLabel: '录像库 · ${widget.kind.name}',
        showBanner: !offlineLike,
      );
    }
  }

  Future<void> _download(VideoItem item) async {
    final app = context.read<AppState>();
    final url = item.remoteUrl;
    if (url == null) return;
    final savePath = await app.localVideos.pathForRemoteName(item.name);
    setState(() => _downloading.add(item.id));
    try {
      await app.device.downloadToFile(url: url, savePath: savePath);
      try {
        await Gal.putVideo(savePath);
      } catch (e) {
        if (mounted) {
          await context.read<FieldErrorLog>().report(
            title: '写入相册失败（本地文件已保存）',
            error: e,
            contextLabel: '下载 · ${item.name}',
          );
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已保存 ${item.name}'),
          duration: const Duration(seconds: 2),
        ),
      );
      await refresh();
    } on DioException catch (e, st) {
      if (!mounted) return;
      await context.read<FieldErrorLog>().report(
        title: '下载失败',
        error: 'url=$url\n${e.message}\n$e',
        stackTrace: st,
        contextLabel: '下载 · ${item.name}',
      );
    } catch (e, st) {
      if (!mounted) return;
      await context.read<FieldErrorLog>().report(
        title: '下载失败',
        error: e,
        stackTrace: st,
        contextLabel: '下载 · ${item.name}',
      );
    } finally {
      if (mounted) setState(() => _downloading.remove(item.id));
    }
  }

  void _open(VideoItem item) {
    final app = context.read<AppState>();
    showFullscreenPlayer(
      context,
      item: item,
      deviceClient: app.device,
      localStore: app.localVideos,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: 4),
            child: IconButton(
              tooltip: '刷新列表',
              onPressed: _loading ? null : refresh,
              icon: const Icon(Icons.refresh),
            ),
          ),
        ),
        if (_progress != null)
          LinearProgressIndicator(
            minHeight: 2,
            backgroundColor: Colors.black12,
            color: Theme.of(context).colorScheme.primary,
          ),
        if (_progress != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Text(
              _progress!,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        Expanded(
          child: RefreshIndicator(onRefresh: refresh, child: _buildBody()),
        ),
      ],
    );
  }

  Widget _buildBody() {
    if (_loading && _groups.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _groups.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 80),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: refresh,
                  icon: const Icon(Icons.refresh),
                  label: const Text('重试'),
                ),
              ],
            ),
          ),
        ],
      );
    }
    if (_groups.isEmpty &&
        !_loading &&
        _error == null &&
        widget.kind == LibraryKind.device) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 80),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Text(
                  '连上记录仪 Wi‑Fi 后点刷新拉取录像。',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: refresh,
                  icon: const Icon(Icons.refresh),
                  label: const Text('刷新设备列表'),
                ),
              ],
            ),
          ),
        ],
      );
    }
    if (_groups.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 80),
          Center(child: Text('暂无视频')),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: _groups.length,
      itemBuilder: (context, index) {
        final group = _groups[index];
        return _DaySection(
          group: group,
          showDownload: widget.kind == LibraryKind.device,
          downloadingIds: _downloading,
          onOpen: _open,
          onDownload: _download,
        );
      },
    );
  }
}

class _DaySection extends StatelessWidget {
  const _DaySection({
    required this.group,
    required this.showDownload,
    required this.downloadingIds,
    required this.onOpen,
    required this.onDownload,
  });

  final VideoDayGroup group;
  final bool showDownload;
  final Set<String> downloadingIds;
  final void Function(VideoItem) onOpen;
  final void Function(VideoItem) onDownload;

  @override
  Widget build(BuildContext context) {
    final timeFmt = DateFormat('HH:mm:ss');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            group.title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        ...group.items.map((item) {
          final downloading = downloadingIds.contains(item.id);
          return ListTile(
            leading: Icon(
              item.isLocal ? Icons.video_file : Icons.videocam_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
            title: Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              [
                timeFmt.format(item.recordedAt),
                if (item.isLocal) '已下载',
              ].join(' · '),
            ),
            onTap: () => onOpen(item),
            trailing: showDownload
                ? (downloading
                      ? const SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : IconButton(
                          tooltip: item.isLocal ? '已下载' : '下载',
                          onPressed: item.isLocal
                              ? null
                              : () => onDownload(item),
                          icon: Icon(
                            item.isLocal ? Icons.download_done : Icons.download,
                          ),
                        ))
                : null,
          );
        }),
      ],
    );
  }
}
