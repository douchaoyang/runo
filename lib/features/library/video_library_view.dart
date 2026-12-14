import 'dart:io';

import 'package:flutter/material.dart';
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

  @override
  void initState() {
    super.initState();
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
        app.device.activeHost = app.deviceHost;
        items = await app.device.listAllVideos(
          onStatus: (s) {
            if (mounted) setState(() => _progress = s);
          },
        );
        app.markDeviceOnline(true);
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

  Future<void> _open(VideoItem item) async {
    final app = context.read<AppState>();
    // 本地副本每次按文件名在当前容器里解析，不沿用列表里可能过期的绝对路径
    final resolved = await app.localVideos.pathForRemoteName(item.name);
    final localExists = await File(resolved).exists();
    final playItem = localExists
        ? item.copyWith(localPath: resolved)
        : item.withoutLocal();
    final remote = playItem.remoteUrl;
    final videoUrl = localExists ? resolved : remote;
    if (!mounted) return;
    await context.read<FieldErrorLog>().report(
      title: '打开录像',
      error: 'videoUrl=${videoUrl ?? "(null)"}\n'
          'localExists=$localExists\n'
          'resolved=$resolved\n'
          'remoteUrl=${playItem.remoteUrl}',
      contextLabel: '录像库 · ${playItem.label}',
      showBanner: false,
    );
    if (!mounted) return;
    final changed = await showFullscreenPlayer(
      context,
      item: playItem,
      deviceClient: app.device,
      localStore: app.localVideos,
    );
    if (changed == true && mounted) {
      await _syncLocalMarks();
    }
  }

  /// 下载 / 删除后同步列表：本地页重新扫描；设备页只重算「已下载」标记，不重拉设备列表。
  Future<void> _syncLocalMarks() async {
    if (widget.kind == LibraryKind.local) {
      await refresh();
      return;
    }
    final store = context.read<AppState>().localVideos;
    final all = <VideoItem>[];
    for (final g in _groups) {
      for (final v in g.items) {
        if (await store.existsForName(v.name)) {
          all.add(v.copyWith(localPath: await store.pathForRemoteName(v.name)));
        } else {
          all.add(v.withoutLocal());
        }
      }
    }
    if (!mounted) return;
    setState(() => _groups = archiveByDateNewestFirst(all));
  }

  Future<void> _deleteLocal(VideoItem item) async {
    final path = item.localPath;
    if (path == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除视频'),
        content: Text('确定删除本地文件「${item.label}」？此操作不可恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<AppState>().localVideos.deleteFile(path);
      await _syncLocalMarks();
    } catch (e, st) {
      if (!mounted) return;
      await context.read<FieldErrorLog>().report(
        title: '删除失败',
        error: e,
        stackTrace: st,
        contextLabel: '删除 · ${item.name}',
      );
    }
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
        if (_progress != null || _loading)
          LinearProgressIndicator(
            minHeight: 2,
            backgroundColor: Colors.black12,
            color: Theme.of(context).colorScheme.primary,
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
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
      itemCount: _groups.length,
      itemBuilder: (context, index) {
        final group = _groups[index];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 4),
              child: Text(
                group.title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            ...group.items.map(
              (item) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: Icon(
                      item.isLocal ? Icons.videocam : Icons.videocam_outlined,
                    ),
                    title: Text(item.label),
                    trailing: widget.kind == LibraryKind.local
                        ? IconButton(
                            tooltip: '删除',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _deleteLocal(item),
                          )
                        : const Icon(Icons.chevron_right),
                    onTap: () => _open(item),
                  ),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
