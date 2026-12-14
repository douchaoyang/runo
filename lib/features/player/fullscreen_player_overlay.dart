import 'dart:io';

import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../../core/error/field_error_log.dart';
import '../../core/protocol/device_client.dart';
import '../../core/storage/local_video_store.dart';
import '../library/video_item.dart';

Future<void> showFullscreenPlayer(
  BuildContext context, {
  required VideoItem item,
  DeviceClient? deviceClient,
  LocalVideoStore? localStore,
}) {
  return showGeneralDialog(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black,
    pageBuilder: (context, anim, secondary) {
      return FullscreenPlayerOverlay(
        item: item,
        deviceClient: deviceClient,
        localStore: localStore,
      );
    },
  );
}

class FullscreenPlayerOverlay extends StatefulWidget {
  const FullscreenPlayerOverlay({
    super.key,
    required this.item,
    this.deviceClient,
    this.localStore,
  });

  final VideoItem item;
  final DeviceClient? deviceClient;
  final LocalVideoStore? localStore;

  @override
  State<FullscreenPlayerOverlay> createState() =>
      _FullscreenPlayerOverlayState();
}

class _FullscreenPlayerOverlayState extends State<FullscreenPlayerOverlay> {
  VideoPlayerController? _video;
  ChewieController? _chewie;
  String? _error;
  bool _preparingShare = false;
  String? _localSharePath;
  bool _landscape = false;

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    try {
      final path = widget.item.localPath;
      final remote = widget.item.remoteUrl;
      late final VideoPlayerController controller;
      if (path != null && await File(path).exists()) {
        controller = VideoPlayerController.file(File(path));
        _localSharePath = path;
      } else if (remote != null && remote.startsWith('http')) {
        controller = VideoPlayerController.networkUrl(Uri.parse(remote));
      } else {
        setState(() => _error = '无法播放：缺少本地文件或 HTTP 地址');
        return;
      }
      await controller.initialize();
      final chewie = ChewieController(
        videoPlayerController: controller,
        autoPlay: true,
        allowFullScreen: false,
        allowMuting: false,
        showControls: true,
        materialProgressColors: ChewieProgressColors(
          playedColor: Colors.white,
          handleColor: Colors.white,
          backgroundColor: Colors.white24,
          bufferedColor: Colors.white38,
        ),
      );
      if (!mounted) {
        controller.dispose();
        chewie.dispose();
        return;
      }
      setState(() {
        _video = controller;
        _chewie = chewie;
      });
    } catch (e, st) {
      if (!mounted) return;
      setState(() => _error = '播放失败：$e');
      await context.read<FieldErrorLog>().report(
        title: '播放失败',
        error: e,
        stackTrace: st,
        contextLabel: '全屏播放 · ${widget.item.label}',
      );
    }
  }

  Future<void> _share() async {
    setState(() => _preparingShare = true);
    try {
      var path = _localSharePath ?? widget.item.localPath;
      if (path == null || !await File(path).exists()) {
        final remote = widget.item.remoteUrl;
        final store = widget.localStore;
        final client = widget.deviceClient;
        if (remote == null || store == null || client == null) {
          throw Exception('视频尚未下载到本地，无法分享');
        }
        final tmp = await store.tempDir();
        final savePath = '${tmp.path}/${widget.item.name}';
        await client.downloadToFile(url: remote, savePath: savePath);
        path = savePath;
        _localSharePath = path;
      }
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      await Share.shareXFiles(
        [XFile(path)],
        subject: widget.item.label,
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (e, st) {
      if (!mounted) return;
      await context.read<FieldErrorLog>().report(
        title: '分享失败',
        error: e,
        stackTrace: st,
        contextLabel: '全屏播放 · ${widget.item.label}',
      );
    } finally {
      if (mounted) setState(() => _preparingShare = false);
    }
  }

  Future<void> _toggleLandscape() async {
    if (_landscape) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      if (mounted) setState(() => _landscape = false);
    } else {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      if (mounted) setState(() => _landscape = true);
    }
  }

  void _close() {
    _chewie?.pause();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _chewie?.dispose();
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = _error != null
        ? Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              _error!,
              style: const TextStyle(color: Colors.white70),
              textAlign: TextAlign.center,
            ),
          )
        : _chewie == null
        ? const CircularProgressIndicator(color: Colors.white)
        : Chewie(controller: _chewie!);

    return Material(
      color: Colors.black,
      child: SafeArea(
        child: Center(
          child: AspectRatio(
            aspectRatio: _landscape
                ? MediaQuery.sizeOf(context).aspectRatio
                : 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(
                  color: Colors.black,
                  child: Center(child: player),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    color: Colors.black45,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: '关闭',
                          onPressed: _close,
                          icon: const Icon(Icons.close, color: Colors.white),
                        ),
                        Expanded(
                          child: Text(
                            widget.item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ),
                        IconButton(
                          tooltip: _landscape ? '退出全屏' : '全屏',
                          onPressed: _toggleLandscape,
                          icon: Icon(
                            _landscape
                                ? Icons.fullscreen_exit
                                : Icons.fullscreen,
                            color: Colors.white,
                          ),
                        ),
                        if (_preparingShare)
                          const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            ),
                          )
                        else
                          IconButton(
                            tooltip: '分享',
                            onPressed: _share,
                            icon: const Icon(
                              Icons.ios_share,
                              color: Colors.white,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
