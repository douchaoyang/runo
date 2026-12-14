import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:provider/provider.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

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
  final _thumbs = <String, Uint8List?>{};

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
        _thumbs.clear();
      });
      _prefetchThumbs(items.take(24));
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

  Future<void> _prefetchThumbs(Iterable<VideoItem> items) async {
    for (final item in items) {
      if (!mounted) return;
      if (_thumbs.containsKey(item.id)) continue;
      final bytes = await _thumbFor(item);
      if (!mounted) return;
      setState(() => _thumbs[item.id] = bytes);
    }
  }

  Future<Uint8List?> _thumbFor(VideoItem item) async {
    try {
      final path = item.localPath;
      final url = item.remoteUrl;
      if (path != null && await File(path).exists()) {
        return VideoThumbnail.thumbnailData(
          video: path,
          imageFormat: ImageFormat.JPEG,
          maxWidth: 320,
          quality: 60,
        );
      }
      if (url != null && url.startsWith('http')) {
        return VideoThumbnail.thumbnailData(
          video: url,
          imageFormat: ImageFormat.JPEG,
          maxWidth: 320,
          quality: 60,
        );
      }
    } catch (_) {}
    return null;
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
          content: Text('已保存 ${item.label}'),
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
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
      itemCount: _groups.length,
      itemBuilder: (context, index) {
        final group = _groups[index];
        return _DayGridSection(
          group: group,
          thumbs: _thumbs,
          showDownload: widget.kind == LibraryKind.device,
          downloadingIds: _downloading,
          onOpen: _open,
          onDownload: _download,
          onNeedThumb: (item) async {
            if (_thumbs.containsKey(item.id)) return;
            final bytes = await _thumbFor(item);
            if (!mounted) return;
            setState(() => _thumbs[item.id] = bytes);
          },
        );
      },
    );
  }
}

class _DayGridSection extends StatelessWidget {
  const _DayGridSection({
    required this.group,
    required this.thumbs,
    required this.showDownload,
    required this.downloadingIds,
    required this.onOpen,
    required this.onDownload,
    required this.onNeedThumb,
  });

  final VideoDayGroup group;
  final Map<String, Uint8List?> thumbs;
  final bool showDownload;
  final Set<String> downloadingIds;
  final void Function(VideoItem) onOpen;
  final void Function(VideoItem) onDownload;
  final void Function(VideoItem) onNeedThumb;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
          child: Text(
            group.title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: group.items.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.92,
          ),
          itemBuilder: (context, i) {
            final item = group.items[i];
            final thumb = thumbs[item.id];
            final downloading = downloadingIds.contains(item.id);
            return _VideoThumbCard(
              item: item,
              thumb: thumb,
              showDownload: showDownload,
              downloading: downloading,
              onOpen: () => onOpen(item),
              onDownload: () => onDownload(item),
              onVisible: () => onNeedThumb(item),
            );
          },
        ),
      ],
    );
  }
}

class _VideoThumbCard extends StatefulWidget {
  const _VideoThumbCard({
    required this.item,
    required this.thumb,
    required this.showDownload,
    required this.downloading,
    required this.onOpen,
    required this.onDownload,
    required this.onVisible,
  });

  final VideoItem item;
  final Uint8List? thumb;
  final bool showDownload;
  final bool downloading;
  final VoidCallback onOpen;
  final VoidCallback onDownload;
  final VoidCallback onVisible;

  @override
  State<_VideoThumbCard> createState() => _VideoThumbCardState();
}

class _VideoThumbCardState extends State<_VideoThumbCard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onVisible());
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final thumb = widget.thumb;
    final showDownload = widget.showDownload;
    final downloading = widget.downloading;
    final onOpen = widget.onOpen;
    final onDownload = widget.onDownload;
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (thumb != null)
                    Image.memory(thumb, fit: BoxFit.cover)
                  else
                    ColoredBox(
                      color: Colors.black87,
                      child: Icon(
                        Icons.videocam_outlined,
                        color: Colors.white.withValues(alpha: 0.35),
                        size: 40,
                      ),
                    ),
                  const Center(
                    child: Icon(
                      Icons.play_circle_fill,
                      color: Colors.white70,
                      size: 48,
                    ),
                  ),
                  if (showDownload)
                    Positioned(
                      top: 4,
                      right: 4,
                      child: downloading
                          ? const Padding(
                              padding: EdgeInsets.all(8),
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                            )
                          : IconButton(
                              tooltip: item.isLocal ? '已下载' : '下载',
                              visualDensity: VisualDensity.compact,
                              onPressed: item.isLocal ? null : onDownload,
                              icon: Icon(
                                item.isLocal
                                    ? Icons.download_done
                                    : Icons.download,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
