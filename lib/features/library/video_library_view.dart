import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../core/protocol/date_archive.dart';
import '../../core/protocol/device_client.dart';
import '../../widgets/bar_color.dart';
import '../../widgets/toast.dart';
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
  /// 列表左右留白，刷新栏的右侧位置需据此对齐
  static const _listSidePadding = 8.0;

  List<VideoItem> _items = [];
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
        _items = sortNewestFirst(items);
        _loading = false;
        _progress = null;
      });
    } on DeviceOfflineException catch (e) {
      if (!mounted) return;
      context.read<AppState>().markDeviceOnline(false);
      setState(() {
        _loading = false;
        _error = e.toString();
        _progress = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
        _progress = null;
      });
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
    for (final v in _items) {
      if (await store.existsForName(v.name)) {
        all.add(v.copyWith(localPath: await store.pathForRemoteName(v.name)));
      } else {
        all.add(v.withoutLocal());
      }
    }
    if (!mounted) return;
    setState(() => _items = sortNewestFirst(all));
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
    } catch (e) {
      if (!mounted) return;
      showToast(context, '删除失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ColoredBox(
          color: barBackgroundColor(context),
          child: Align(
            alignment: Alignment.centerRight,
            child: Padding(
              // 与列表项右侧图标同一条垂直线：列表左右留白 + 图标按钮自身 4 的右内边距
              padding: const EdgeInsets.only(right: _listSidePadding + 4),
              child: IconButton(
                tooltip: '刷新列表',
                onPressed: _loading ? null : refresh,
                icon: const Icon(Icons.refresh),
              ),
            ),
          ),
        ),
        // 本地列表很快，不显示顶部加载条；设备页保留进度/加载指示
        if (widget.kind == LibraryKind.device &&
            (_progress != null || _loading))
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
    if (_loading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _items.isEmpty) {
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
    if (_items.isEmpty &&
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
    if (_items.isEmpty) {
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
      padding: const EdgeInsets.fromLTRB(
        _listSidePadding,
        8,
        _listSidePadding,
        24,
      ),
      itemCount: _items.length,
      itemBuilder: (context, index) {
        final item = _items[index];
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              // 删除按钮自带 12 的内边距，右侧内边距减到 4，
              // 使图标右缘与箭头一致，都贴齐下方分割线的右端（16）。
              contentPadding: EdgeInsets.only(
                left: 16,
                right: widget.kind == LibraryKind.local ? 4 : 16,
              ),
              leading: Icon(
                item.isLocal ? Icons.videocam : Icons.videocam_outlined,
                size: 34,
              ),
              title: Text(item.label),
              subtitle: Text(formatRecordedAt(item.recordedAt)),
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
        );
      },
    );
  }
}
