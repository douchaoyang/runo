import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:vlc_player/vlc_player.dart';

import '../../core/protocol/device_client.dart';
import '../../core/storage/local_video_store.dart';
import '../../widgets/toast.dart';
import '../library/video_item.dart';

/// 关闭时返回 `true` 表示本地文件有变化（下载 / 删除），列表应刷新标记。
Future<bool?> showFullscreenPlayer(
  BuildContext context, {
  required VideoItem item,
  DeviceClient? deviceClient,
  LocalVideoStore? localStore,
}) {
  return Navigator.of(context, rootNavigator: true).push<bool>(
    PageRouteBuilder<bool>(
      opaque: true,
      fullscreenDialog: true,
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (context, animation, secondaryAnimation) {
        return FullscreenPlayerOverlay(
          key: ValueKey(
            'player-${item.name}-${identityHashCode(item)}-'
            '${DateTime.now().microsecondsSinceEpoch}',
          ),
          item: item,
          deviceClient: deviceClient,
          localStore: localStore,
        );
      },
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(opacity: animation, child: child);
      },
    ),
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

class _FullscreenPlayerOverlayState extends State<FullscreenPlayerOverlay>
    with WidgetsBindingObserver {
  static const _actionBarHeight = 48.0;
  static const _seekEndMarginMs = 500;
  static const _chromeHideDelay = Duration(seconds: 5);
  static const _playIconHideDelay = Duration(seconds: 1);
  static const _chromeBg = Color(0x80152238);
  static const _barButtonBg = Color(0x66808080);
  static const _closeWaitLimit = Duration(seconds: 2);

  VlcPlayerController? _controller;
  Timer? _chromeTicker;
  DateTime? _chromeHideAt;
  DateTime? _playIconHideAt;
  bool _closing = false;
  bool _seeking = false;
  int? _pendingSeekMs;
  String? _error;
  bool _sharing = false;
  bool _landscape = false;
  bool _controlsVisible = true;
  bool _playIconVisible = false;
  bool _hasFrame = false;
  bool _reportedValueError = false;
  bool _wantsPlaying = true;
  double? _scrubPreviewSeconds;
  double _scrubOriginSeconds = 0;
  double _scrubStartDx = 0;

  String? _localPath;
  bool _localChanged = false;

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
    WidgetsBinding.instance.addObserver(this);
    _armChromeHide();
    _chromeTicker = Timer.periodic(
      const Duration(milliseconds: 200),
      _onChromeTick,
    );
    unawaited(_prepareAndPlay());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_closing) return;
    final c = _controller;
    if (c == null || !c.isAttached) return;
    if (state == AppLifecycleState.resumed &&
        _wantsPlaying &&
        !c.value.isPlaying) {
      unawaited(_playQuietly(c));
    }
  }

  Future<void> _playQuietly(VlcPlayerController controller) async {
    if (!mounted || _closing || _controller != controller) return;
    if (!_wantsPlaying) return;
    try {
      await controller.play();
    } catch (_) {}
  }

  Future<String?> _resolveLocalPath() async {
    final store = widget.localStore;
    if (store == null) return null;
    final path = await store.pathForRemoteName(widget.item.name);
    return await File(path).exists() ? path : null;
  }

  Future<void> _prepareAndPlay() async {
    _localPath = await _resolveLocalPath();
    if (!mounted) return;
    _initPlayer();
  }

  Uri? _mediaUri() {
    final local = _localPath;
    if (local != null && File(local).existsSync()) {
      return Uri.file(local);
    }
    final remote = widget.item.remoteUrl;
    if (remote != null && remote.startsWith('http')) {
      return Uri.tryParse(remote);
    }
    return null;
  }

  void _onControllerChanged() {
    final c = _controller;
    if (c == null || !mounted) return;
    final v = c.value;
    if (v.state == VlcPlaybackState.ended) {
      // 循环播放：播完回到开头继续
      if (_wantsPlaying) {
        unawaited(_replay(c));
      }
    }
    if (!_hasFrame && (v.isPlaying || v.videoSize != null)) {
      setState(() => _hasFrame = true);
    } else {
      setState(() {});
    }
    if (v.hasError && !_reportedValueError) {
      _reportedValueError = true;
      final msg = v.errorDescription ?? 'unknown';
      setState(() => _error = msg);
    }
  }

  Future<void> _replay(VlcPlayerController c) async {
    try {
      await c.seekTo(Duration.zero);
      await c.play();
    } catch (_) {}
  }

  void _initPlayer() {
    final uri = _mediaUri();
    if (uri == null) {
      setState(() => _error = '无法播放：缺少本地文件或 HTTP 地址');
      return;
    }
    // 控制器在 VlcPlayer 挂载后才附着原生播放器，autoPlay 会在附着后自动开始。
    final controller = VlcPlayerController(
      mediaSource: VlcMediaSource(uri: uri),
      autoPlay: true,
    )..addListener(_onControllerChanged);
    setState(() {
      _controller = controller;
      _reportedValueError = false;
      _wantsPlaying = true;
    });
  }

  bool _isShowingPlaying(VlcPlayerValue value) {
    if (value.isPlaying) return true;
    if (value.isBuffering) return _wantsPlaying;
    return false;
  }

  void _onChromeTick(Timer timer) {
    if (!mounted || _closing) return;
    var changed = false;
    final hideAt = _chromeHideAt;
    if (_controlsVisible &&
        hideAt != null &&
        _scrubPreviewSeconds == null &&
        !_transferring &&
        !DateTime.now().isBefore(hideAt)) {
      _controlsVisible = false;
      _chromeHideAt = null;
      changed = true;
    }
    final playHideAt = _playIconHideAt;
    if (_playIconVisible &&
        playHideAt != null &&
        !DateTime.now().isBefore(playHideAt)) {
      _playIconVisible = false;
      _playIconHideAt = null;
      changed = true;
    }
    if (changed) setState(() {});
  }

  void _armChromeHide() {
    _chromeHideAt = DateTime.now().add(_chromeHideDelay);
  }

  void _holdChrome() {
    _chromeHideAt = null;
  }

  void _showChrome({bool refreshOnly = false}) {
    setState(() {
      if (!refreshOnly) _controlsVisible = true;
      _armChromeHide();
    });
  }

  void _showPlayIconBriefly() {
    _playIconVisible = true;
    _playIconHideAt = DateTime.now().add(_playIconHideDelay);
  }

  void _hidePlayIcon() {
    _playIconVisible = false;
    _playIconHideAt = null;
  }

  Future<void> _onVideoTap(VlcPlayerValue value) async {
    if (_closing || _scrubPreviewSeconds != null) return;
    if (!_controlsVisible) {
      _showChrome();
      return;
    }
    _showChrome(refreshOnly: true);
    await _togglePlayPause(value);
  }

  Future<void> _togglePlayPause(VlcPlayerValue value) async {
    final c = _controller;
    if (_closing || c == null || !c.isAttached) return;
    if (_scrubPreviewSeconds != null) return;
    final wasPlaying = _isShowingPlaying(value);
    setState(() {
      _wantsPlaying = !wasPlaying;
      _controlsVisible = true;
      _showPlayIconBriefly();
    });
    _armChromeHide();
    final succeeded = await _runPlayerCommand(wasPlaying ? c.pause : c.play);
    if (!succeeded && mounted) {
      setState(() {
        _wantsPlaying = wasPlaying;
        _controlsVisible = true;
        _showPlayIconBriefly();
      });
      _armChromeHide();
    }
  }

  bool _canSeek(VlcPlayerValue value) {
    final c = _controller;
    return !_closing &&
        c != null &&
        c.isAttached &&
        !value.hasError &&
        value.duration > Duration.zero;
  }

  Future<void> _seekToSeconds(double seconds, VlcPlayerValue value) async {
    final c = _controller;
    if (c == null || !c.isAttached) return;
    if (!_canSeek(value)) return;
    final maxMs = value.duration.inMilliseconds;
    final safeMax = math.max(0, maxMs - _seekEndMarginMs);
    _pendingSeekMs = (seconds * 1000).round().clamp(0, safeMax).toInt();
    if (_seeking) return;
    _seeking = true;
    try {
      while (_pendingSeekMs != null && !_closing && mounted) {
        final ms = _pendingSeekMs!;
        _pendingSeekMs = null;
        final ok = await _runPlayerCommand(
          () => c.seekTo(Duration(milliseconds: ms)),
        );
        if (!ok) break;
      }
    } finally {
      _seeking = false;
    }
  }

  void _onScrubStart(DragStartDetails details, VlcPlayerValue value) {
    if (!_canSeek(value)) return;
    _holdChrome();
    setState(() {
      _controlsVisible = true;
      _hidePlayIcon();
      _scrubStartDx = details.localPosition.dx;
      _scrubOriginSeconds = value.position.inMilliseconds / 1000;
      _scrubPreviewSeconds = _scrubOriginSeconds;
    });
  }

  void _onScrubUpdate(
    DragUpdateDetails details,
    VlcPlayerValue value,
    double width,
  ) {
    if (_scrubPreviewSeconds == null || width <= 0) return;
    if (!_canSeek(value)) return;
    final durationSeconds = value.duration.inMilliseconds / 1000;
    final dx = details.localPosition.dx - _scrubStartDx;
    final next = (_scrubOriginSeconds + (dx / width) * durationSeconds).clamp(
      0.0,
      durationSeconds,
    );
    setState(() => _scrubPreviewSeconds = next);
  }

  Future<void> _onScrubEnd(VlcPlayerValue value) async {
    final preview = _scrubPreviewSeconds;
    if (preview == null) return;
    setState(() => _scrubPreviewSeconds = null);
    final latest = _controller?.value ?? value;
    try {
      await _seekToSeconds(preview, latest);
    } finally {
      if (mounted && !_closing) {
        setState(() => _controlsVisible = true);
        _armChromeHide();
      }
    }
  }

  void _cancelScrub() {
    if (_scrubPreviewSeconds == null || !mounted) return;
    setState(() {
      _scrubPreviewSeconds = null;
      _controlsVisible = true;
    });
    _armChromeHide();
  }

  Future<bool> _runPlayerCommand(Future<void> Function() command) async {
    try {
      await command();
      return true;
    } catch (_) {
      if (!mounted) return false;
      _snack('播放控制失败');
      return false;
    }
  }

  void _beginTransfer(_TransferKind kind) {
    _transferKind = kind;
    _recv = 0;
    _total = -1;
    _speedBps = 0;
    _lastRecv = 0;
    _lastSpeedAt = DateTime.now();
    _holdChrome();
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
    setState(() {
      _transferKind = null;
      _controlsVisible = true;
    });
    _armChromeHide();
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
    } catch (e) {
      if (!mounted) return;
      _snack('下载失败：$e');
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
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(path)],
          subject: widget.item.label,
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      _snack('分享失败：$e');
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
      final c = _controller;
      if (c != null && c.isAttached) {
        try {
          await c.pause();
        } catch (_) {}
      }
      await store.deleteFile(path);
      _localPath = null;
      _localChanged = true;
      if (!mounted) return;
      _restoreSystemUi();
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      _snack('删除失败：$e');
    }
  }

  void _snack(String text) {
    if (mounted) showToast(context, text);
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

  Future<void> _close() async {
    if (_closing) return;
    final sw = Stopwatch()..start();
    _holdChrome();
    setState(() {
      _closing = true;
      _scrubPreviewSeconds = null;
    });
    _pendingSeekMs = null;
    final navigator = Navigator.of(context, rootNavigator: true);

    while (_seeking && sw.elapsed < _closeWaitLimit) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    final c = _controller;
    if (c != null && c.isAttached) {
      try {
        await c.pause().timeout(_closeWaitLimit);
      } catch (_) {}
    }

    _restoreSystemUi();
    if (navigator.canPop()) {
      navigator.pop(_localChanged);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _closing = true;
    _pendingSeekMs = null;
    _chromeTicker?.cancel();
    _chromeTicker = null;
    _restoreSystemUi();
    final c = _controller;
    _controller = null;
    if (c != null) {
      c.removeListener(_onControllerChanged);
      c.dispose();
    }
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

  Widget _barButton({
    required String tooltip,
    required VoidCallback? onPressed,
    required IconData icon,
    Color color = Colors.white,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      // 点击区域 44，视觉上是 34 的灰色半透明圆底，相邻按钮之间留出间距
      icon: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: _barButtonBg,
        ),
        child: Icon(icon, color: color, size: 20),
      ),
      alignment: Alignment.center,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 44, height: 44),
      style: IconButton.styleFrom(
        alignment: Alignment.center,
        padding: EdgeInsets.zero,
        minimumSize: const Size(44, 44),
        fixedSize: const Size(44, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }

  Widget _buildFloatingActionBar() {
    final canDownload =
        widget.item.remoteUrl != null &&
        widget.deviceClient != null &&
        widget.localStore != null;
    final downloaded = _localPath != null;
    final canDelete = downloaded && widget.localStore != null;
    final busyColor = (downloaded || _transferring)
        ? Colors.white38
        : Colors.white;
    return Material(
      color: _chromeBg,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: _actionBarHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _barButton(
                tooltip: '关闭',
                onPressed: () => unawaited(_close()),
                icon: Icons.close,
              ),
              Expanded(
                child: Text(
                  widget.item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, height: 1),
                ),
              ),
              _barButton(
                tooltip: _landscape ? '退出全屏' : '全屏',
                onPressed: _toggleLandscape,
                icon: _landscape ? Icons.fullscreen_exit : Icons.fullscreen,
              ),
              _barButton(tooltip: '分享', onPressed: _share, icon: Icons.share),
              if (canDownload)
                _barButton(
                  tooltip: downloaded ? '已下载' : '下载',
                  onPressed: (downloaded || _transferring) ? null : _download,
                  icon: downloaded ? Icons.download_done : Icons.download,
                  color: busyColor,
                ),
              if (canDelete)
                _barButton(
                  tooltip: '删除',
                  onPressed: _transferring ? null : _confirmDelete,
                  icon: Icons.delete_outline,
                ),
            ],
          ),
        ),
      ),
    );
  }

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
    final pct = progress == null
        ? ''
        : ' ${(progress * 100).toStringAsFixed(0)}%';
    return Material(
      color: _chromeBg,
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              '$label$pct  $sizeText · $speedText',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                height: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar(VlcPlayerValue v) {
    final durationSeconds = v.duration.inMilliseconds / 1000;
    final positionSeconds = v.position.inMilliseconds / 1000;
    final hasTimeline = durationSeconds > 0;
    final preview = _scrubPreviewSeconds;
    final shownSeconds = hasTimeline
        ? (preview ?? positionSeconds).clamp(0.0, durationSeconds)
        : 0.0;
    final progress = hasTimeline
        ? (shownSeconds / durationSeconds).clamp(0.0, 1.0)
        : 0.0;
    final played = Duration(milliseconds: (shownSeconds * 1000).round());
    return Material(
      color: _chromeBg,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Row(
            children: [
              SizedBox(
                width: 48,
                child: Text(
                  _fmtTime(played),
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
              Expanded(
                child: hasTimeline
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 3,
                          backgroundColor: Colors.white24,
                          color: Colors.white,
                        ),
                      )
                    : const SizedBox(height: 3),
              ),
              SizedBox(
                width: 48,
                child: Text(
                  hasTimeline ? _fmtTime(v.duration) : '--:--',
                  textAlign: TextAlign.right,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCenterPlayButton(VlcPlayerValue v) {
    final playing = _isShowingPlaying(v);
    final canControl = _controller?.isAttached == true && !v.hasError;
    return Material(
      color: Colors.black45,
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: playing ? '暂停' : '播放',
        onPressed: canControl ? () => unawaited(_togglePlayPause(v)) : null,
        iconSize: 48,
        color: Colors.white,
        disabledColor: Colors.white38,
        icon: Icon(playing ? Icons.pause : Icons.play_arrow),
      ),
    );
  }

  Widget _buildScrubOverlay(VlcPlayerValue v) {
    final preview = _scrubPreviewSeconds;
    if (preview == null || v.duration <= Duration.zero) {
      return const SizedBox.shrink();
    }
    final played = Duration(milliseconds: (preview * 1000).round());
    return IgnorePointer(
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _chromeBg,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text(
              '${_fmtTime(played)} / ${_fmtTime(v.duration)}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    final showCenterLoading = _error == null && !_hasFrame && c != null;
    final showChrome = _controlsVisible || _transferring;
    final width = MediaQuery.sizeOf(context).width;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_close());
      },
      child: Material(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_error != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Colors.white70),
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else if (c != null) ...[
              Positioned.fill(
                child: IgnorePointer(child: VlcPlayer(controller: c)),
              ),
              Positioned.fill(
                child: ValueListenableBuilder<VlcPlayerValue>(
                  valueListenable: c,
                  builder: (context, value, _) {
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => unawaited(_onVideoTap(value)),
                          onHorizontalDragStart: (d) => _onScrubStart(d, value),
                          onHorizontalDragUpdate: (d) =>
                              _onScrubUpdate(d, value, width),
                          onHorizontalDragEnd: (_) =>
                              unawaited(_onScrubEnd(value)),
                          onHorizontalDragCancel: _cancelScrub,
                        ),
                        if (_playIconVisible && _scrubPreviewSeconds == null)
                          Center(child: _buildCenterPlayButton(value)),
                        _buildScrubOverlay(value),
                      ],
                    );
                  },
                ),
              ),
            ],
            if (showCenterLoading)
              const IgnorePointer(
                child: Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AnimatedOpacity(
                opacity: showChrome ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: IgnorePointer(
                  ignoring: !showChrome,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildFloatingActionBar(),
                      _buildTransferStrip(),
                    ],
                  ),
                ),
              ),
            ),
            if (c != null && _error == null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: AnimatedOpacity(
                  opacity: showChrome ? 1 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: IgnorePointer(
                    ignoring: !showChrome,
                    child: ValueListenableBuilder<VlcPlayerValue>(
                      valueListenable: c,
                      builder: (context, value, _) => _buildBottomBar(value),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
