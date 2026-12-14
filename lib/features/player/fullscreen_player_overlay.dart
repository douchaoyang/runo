import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/error/field_error_log.dart';
import '../../core/protocol/device_client.dart';
import '../../core/storage/local_video_store.dart';
import '../library/video_item.dart';

/// 关闭时返回 `true` 表示本地文件有变化（下载 / 删除），列表应刷新标记。
Future<bool?> showFullscreenPlayer(
  BuildContext context, {
  required VideoItem item,
  DeviceClient? deviceClient,
  LocalVideoStore? localStore,
}) {
  return showGeneralDialog<bool>(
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

enum _TransferKind { download, share }

class _FullscreenPlayerOverlayState extends State<FullscreenPlayerOverlay> {
  static const _actionBarHeight = 44.0;

  Player? _player;
  VideoController? _video;
  final _subs = <StreamSubscription<dynamic>>[];
  String? _error;
  bool _sharing = false;
  bool _landscape = false;
  bool _controlsVisible = true;
  bool _hasFrame = false;

  /// 已保存在 App 目录的永久本地文件（下载后 / 本地库）
  String? _localPath;
  bool _localChanged = false;

  // 传输（下载 / 为分享而拉取）
  _TransferKind? _transferKind;
  int _recv = 0;
  int _total = -1;
  double _speedBps = 0;
  int _lastRecv = 0;
  DateTime _lastSpeedAt = DateTime.now();

  bool get _transferring => _transferKind != null;

  @override
  void initState() {
    super.initState();
    unawaited(_prepareAndPlay());
  }

  /// 只按文件名在当前 App 容器的 Documents/videos 下解析。
  /// 不信任列表里传来的绝对路径：iOS 容器 UUID 可能随安装变化。
  Future<String?> _resolveLocalPath() async {
    final store = widget.localStore;
    if (store == null) return null;
    final path = await store.pathForRemoteName(widget.item.name);
    return await File(path).exists() ? path : null;
  }

  Future<void> _prepareAndPlay() async {
    _localPath = await _resolveLocalPath();
    if (!mounted) return;
    await _initPlayer();
  }

  /// 本地用绝对路径；远程用 http(s) URL。
  String? _mediaSource() {
    final local = _localPath;
    if (local != null && File(local).existsSync()) {
      return local;
    }
    final remote = widget.item.remoteUrl;
    if (remote != null && remote.startsWith('http')) {
      return remote;
    }
    return null;
  }

  Future<void> _initPlayer() async {
    final source = _mediaSource();
    if (source == null) {
      setState(() => _error = '无法播放：缺少本地文件或 HTTP 地址');
      return;
    }
    try {
      final player = Player();
      final video = VideoController(player);
      _subs.add(
        player.stream.error.listen((e) async {
          if (!mounted) return;
          setState(() => _error = e);
          await context.read<FieldErrorLog>().report(
            title: '播放错误',
            error: 'source=$source\n$e',
            contextLabel: '全屏播放 · ${widget.item.label}',
            showBanner: false,
          );
        }),
      );
      _subs.add(
        player.stream.width.listen((w) {
          if (!mounted) return;
          if ((w ?? 0) > 0 && !_hasFrame) {
            setState(() => _hasFrame = true);
          }
        }),
      );
      _subs.add(
        player.stream.playing.listen((playing) {
          if (!mounted) return;
          if (playing && !_hasFrame) {
            setState(() => _hasFrame = true);
          } else {
            setState(() {});
          }
        }),
      );
      // 本地绝对路径；勿强行 file://，iOS 上对残缺/尾 moov 更稳
      await player.open(Media(source), play: true);
      if (!mounted) {
        await player.dispose();
        return;
      }
      setState(() {
        _player = player;
        _video = video;
      });
    } catch (e, st) {
      if (!mounted) return;
      setState(() => _error = '播放失败：$e');
      await context.read<FieldErrorLog>().report(
        title: '播放失败',
        error: 'source=$source\n$e',
        stackTrace: st,
        contextLabel: '全屏播放 · ${widget.item.label}',
        showBanner: false,
      );
    }
  }

  Future<void> _togglePlay() async {
    final p = _player;
    if (p == null) return;
    await p.playOrPause();
    setState(() {});
  }

  Future<void> _seekRelative(Duration delta) async {
    final p = _player;
    if (p == null) return;
    final next = p.state.position + delta;
    final clamped = next < Duration.zero
        ? Duration.zero
        : (p.state.duration > Duration.zero && next > p.state.duration
              ? p.state.duration
              : next);
    await p.seek(clamped);
  }

  // —— 传输进度 ——

  void _beginTransfer(_TransferKind kind) {
    _transferKind = kind;
    _recv = 0;
    _total = -1;
    _speedBps = 0;
    _lastRecv = 0;
    _lastSpeedAt = DateTime.now();
    _controlsVisible = true;
  }

  void _onProgress(int received, int total) {
    if (!mounted || !_transferring) return;
    final now = DateTime.now();
    final dt = now.difference(_lastSpeedAt).inMilliseconds;
    var speed = _speedBps;
    if (dt >= 500) {
      final inst = (received - _lastRecv) * 1000 / dt;
      speed = _speedBps <= 0 ? inst : _speedBps * 0.6 + inst * 0.4;
      _lastRecv = received;
      _lastSpeedAt = now;
    }
    setState(() {
      _recv = received;
      _total = total;
      _speedBps = speed;
    });
  }

  void _endTransfer() {
    if (!mounted) return;
    setState(() => _transferKind = null);
  }

  Future<void> _download() async {
    final remote = widget.item.remoteUrl;
    final store = widget.localStore;
    final client = widget.deviceClient;
    if (remote == null || store == null || client == null) {
      _snack('无法下载：缺少地址或本地存储');
      return;
    }
    if (_localPath != null && await File(_localPath!).exists()) {
      _snack('已在本地');
      return;
    }
    setState(() => _beginTransfer(_TransferKind.download));
    try {
      final savePath = await store.pathForRemoteName(widget.item.name);
      await client.downloadToFile(
        url: remote,
        savePath: savePath,
        onProgress: _onProgress,
      );
      _localPath = savePath;
      _localChanged = true;
      if (!mounted) return;
      _snack('已保存 ${widget.item.label}');
    } catch (e, st) {
      if (!mounted) return;
      await context.read<FieldErrorLog>().report(
        title: '下载失败',
        error: e,
        stackTrace: st,
        contextLabel: '下载 · ${widget.item.name}',
      );
    } finally {
      _endTransfer();
    }
  }

  Future<void> _share() async {
    if (_sharing) return;
    _sharing = true;
    try {
      var path = _localPath;
      if (path == null || !await File(path).exists()) {
        final remote = widget.item.remoteUrl;
        final store = widget.localStore;
        final client = widget.deviceClient;
        if (remote == null || store == null || client == null) {
          throw Exception('视频尚未下载到本地，无法分享');
        }
        final tmp = await store.tempDir();
        final savePath = '${tmp.path}/${widget.item.name}';
        if (!await File(savePath).exists()) {
          setState(() => _beginTransfer(_TransferKind.share));
          try {
            await client.downloadToFile(
              url: remote,
              savePath: savePath,
              onProgress: _onProgress,
            );
          } finally {
            _endTransfer();
          }
        }
        path = savePath;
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
      _sharing = false;
    }
  }

  Future<void> _confirmDelete() async {
    final path = _localPath;
    final store = widget.localStore;
    if (path == null || store == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除视频'),
        content: Text('确定删除本地文件「${widget.item.label}」？此操作不可恢复。'),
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
      await _player?.pause();
      await store.deleteFile(path);
      _localPath = null;
      _localChanged = true;
      if (!mounted) return;
      _restoreSystemUi();
      Navigator.of(context).pop(true);
    } catch (e, st) {
      if (!mounted) return;
      await context.read<FieldErrorLog>().report(
        title: '删除失败',
        error: e,
        stackTrace: st,
        contextLabel: '删除 · ${widget.item.name}',
      );
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
    );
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

  void _restoreSystemUi() {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  void _close() {
    _player?.pause();
    _restoreSystemUi();
    Navigator.of(context).pop(_localChanged);
  }

  @override
  void dispose() {
    _restoreSystemUi();
    for (final s in _subs) {
      s.cancel();
    }
    final p = _player;
    _player = null;
    _video = null;
    p?.dispose();
    super.dispose();
  }

  String _fmtTime(Duration d) {
    final total = d.inSeconds;
    final m = (total ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).toString().padLeft(2, '0');
    final h = d.inHours;
    if (h > 0) return '$h:$m:$s';
    return '$m:$s';
  }

  static String _fmtBytes(num bytes) {
    if (bytes < 1024) return '${bytes.toInt()} B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
    return '${(mb / 1024).toStringAsFixed(2)} GB';
  }

  Widget _buildFloatingActionBar() {
    final canDownload =
        widget.item.remoteUrl != null &&
        widget.deviceClient != null &&
        widget.localStore != null;
    final downloaded = _localPath != null;
    final canDelete = downloaded && widget.localStore != null;
    return Material(
      color: Colors.black54,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: _actionBarHeight,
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
                  _landscape ? Icons.fullscreen_exit : Icons.fullscreen,
                  color: Colors.white,
                ),
              ),
              IconButton(
                tooltip: '分享',
                onPressed: _share,
                icon: const Icon(Icons.ios_share, color: Colors.white),
              ),
              if (canDownload)
                IconButton(
                  tooltip: downloaded ? '已下载' : '下载',
                  onPressed: (downloaded || _transferring) ? null : _download,
                  icon: Icon(
                    downloaded ? Icons.download_done : Icons.download,
                    color: (downloaded || _transferring)
                        ? Colors.white38
                        : Colors.white,
                  ),
                ),
              if (canDelete)
                IconButton(
                  tooltip: '删除',
                  onPressed: _transferring ? null : _confirmDelete,
                  icon: const Icon(Icons.delete_outline, color: Colors.white),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 紧贴 ActionBar 下缘的传输进度（已下 / 总量 / 速度）
  Widget _buildTransferStrip() {
    final kind = _transferKind;
    if (kind == null) return const SizedBox.shrink();
    final known = _total > 0;
    final progress = known ? (_recv / _total).clamp(0.0, 1.0) : null;
    final label = kind == _TransferKind.download ? '下载' : '准备分享';
    final sizeText = known
        ? '${_fmtBytes(_recv)} / ${_fmtBytes(_total)}'
        : _fmtBytes(_recv);
    final speedText = _speedBps > 0 ? '${_fmtBytes(_speedBps)}/s' : '--';
    final pct = progress == null ? '' : ' ${(progress * 100).toStringAsFixed(0)}%';
    return Material(
      color: Colors.black54,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LinearProgressIndicator(
            value: progress,
            minHeight: 3,
            backgroundColor: Colors.white24,
            color: Colors.lightBlueAccent,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
            child: Row(
              children: [
                Text(
                  '$label$pct',
                  style: const TextStyle(color: Colors.white, fontSize: 11),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '$sizeText · $speedText',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControls(Player p) {
    final durationMs = p.state.duration.inMilliseconds;
    final positionMs = p.state.position.inMilliseconds.clamp(
      0,
      durationMs > 0 ? durationMs : 0,
    );
    return Material(
      color: Colors.black54,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (durationMs > 0)
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 2,
                    overlayShape: SliderComponentShape.noOverlay,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 5,
                    ),
                  ),
                  child: SizedBox(
                    height: 24,
                    child: Slider(
                      value: positionMs.toDouble(),
                      max: durationMs.toDouble(),
                      onChanged: (x) =>
                          p.seek(Duration(milliseconds: x.round())),
                    ),
                  ),
                ),
              Row(
                children: [
                  Text(
                    '${_fmtTime(p.state.position)} / ${_fmtTime(p.state.duration)}',
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                  const Spacer(),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                    onPressed: () =>
                        _seekRelative(const Duration(seconds: -10)),
                    icon: const Icon(Icons.replay_10, color: Colors.white),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
                    onPressed: _togglePlay,
                    icon: Icon(
                      p.state.playing ? Icons.pause : Icons.play_arrow,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                    onPressed: () =>
                        _seekRelative(const Duration(seconds: 10)),
                    icon: const Icon(Icons.forward_10, color: Colors.white),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _player;
    final v = _video;
    final showCenterLoading =
        _error == null && (!_hasFrame) && (v == null || p != null);
    final topInset = MediaQuery.paddingOf(context).top;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Material(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () =>
                  setState(() => _controlsVisible = !_controlsVisible),
              child: Center(
                child: AspectRatio(
                  aspectRatio: _landscape
                      ? MediaQuery.sizeOf(context).aspectRatio
                      : 16 / 9,
                  child: _error != null
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _error!,
                            style: const TextStyle(color: Colors.white70),
                            textAlign: TextAlign.center,
                          ),
                        )
                      : v == null
                      ? const SizedBox.shrink()
                      : Video(controller: v, controls: NoVideoControls),
                ),
              ),
            ),
            if (showCenterLoading)
              const Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
              ),
            // 顶栏 + 传输进度：进度条紧贴顶栏下缘；传输中顶栏保持可见
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_controlsVisible || _transferring)
                    _buildFloatingActionBar()
                  else
                    SizedBox(height: topInset),
                  _buildTransferStrip(),
                ],
              ),
            ),
            if (_controlsVisible && p != null && _error == null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: StreamBuilder(
                  stream: p.stream.position,
                  builder: (context, _) => _buildControls(p),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
