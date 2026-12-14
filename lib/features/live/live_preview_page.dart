import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../core/error/field_error_log.dart';
import '../../core/protocol/device_endpoints.dart';

class LivePreviewPage extends StatefulWidget {
  const LivePreviewPage({super.key});

  @override
  State<LivePreviewPage> createState() => _LivePreviewPageState();
}

class _LivePreviewPageState extends State<LivePreviewPage> {
  Player? _player;
  VideoController? _video;
  final _subs = <StreamSubscription<dynamic>>[];
  Timer? _noPlayingTimer;

  late final TextEditingController _urlCtrl;
  String? _error;
  bool _started = false;
  bool _busy = false;

  final _timeline = <String>[];
  final _sw = Stopwatch();

  void _mark(String event) {
    if (!_sw.isRunning) _sw.start();
    _timeline.add('+${_sw.elapsedMilliseconds}ms $event');
  }

  Future<void> _flushSessionLog({String? title}) async {
    if (!mounted) return;
    final log = context.read<FieldErrorLog>();
    if (!log.enabled) return;
    await log.report(
      title: title ?? 'RTSP 会话时间线',
      error: _timeline.join('\n'),
      contextLabel: '实时页 · media_kit',
      showBanner: false,
    );
  }

  /// 本机 MediaMTX 自测流；真机改回 [DeviceEndpoints.liveRtspUrl]。
  static const _defaultTestRtspUrl = 'rtsp://192.168.11.73:8554/cam1/h264';

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: _defaultTestRtspUrl);
  }

  @override
  void dispose() {
    _noPlayingTimer?.cancel();
    _urlCtrl.dispose();
    unawaited(_disposePlayer(flushLog: false));
    super.dispose();
  }

  Future<void> _disposePlayer({bool flushLog = true}) async {
    _noPlayingTimer?.cancel();
    _noPlayingTimer = null;
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    final p = _player;
    _player = null;
    _video = null;
    if (p != null) {
      _mark('dispose_called');
      try {
        await p.dispose();
      } catch (e) {
        _mark('dispose_error=$e');
      }
    }
    if (flushLog && _timeline.isNotEmpty) {
      await _flushSessionLog();
      _timeline.clear();
      _sw.reset();
    }
  }

  /// 解析输入框地址；空则回退默认设备流。
  String? _resolveUrl() {
    final raw = _urlCtrl.text.trim();
    final url = raw.isEmpty ? DeviceEndpoints.liveRtspUrl : raw;
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return null;
    }
    if (uri.scheme.toLowerCase() != 'rtsp') {
      return null;
    }
    return url;
  }

  bool _isDeviceUrl(String url) {
    final host = Uri.tryParse(url)?.host;
    return host == DeviceEndpoints.primaryHost;
  }

  Future<void> _configureRtsp(Player player) async {
    // 对齐 VLC iOS 默认（VLCConstants / VLCAppDelegate）：
    // - rtsp-tcp = NO  → mpv: rtsp-transport=udp（mpv 默认是 tcp，设备会 461）
    // - network-caching = 999ms → mpv: cache-secs / demuxer-readahead-secs ≈ 1s
    // 注意：VLC 走 live555，media_kit 走 FFmpeg lavf，无法 1:1 复刻；
    // 此前日志里的 analyzeduration=0.1 / probe-info=nostreams 来自我们设过的
    // profile=low-latency，不是 media_kit 默认，已去掉。
    const props = <String, String>{
      'rtsp-transport': 'udp',
      'cache': 'yes',
      'cache-secs': '1',
      'demuxer-readahead-secs': '1',
    };
    if (player.platform is NativePlayer) {
      final native = player.platform as NativePlayer;
      for (final e in props.entries) {
        try {
          await native.setProperty(e.key, e.value);
          String? got;
          try {
            got = await native.getProperty(e.key);
          } catch (err) {
            got = 'get_fail:$err';
          }
          _mark('set ${e.key}=${e.value} got=$got');
        } catch (err) {
          _mark('setProperty_fail ${e.key}: $err');
        }
      }
      // 记下 media_kit 实际 lavf 默认，便于对照
      for (final key in const [
        'demuxer-lavf-o',
        'demuxer-lavf-analyzeduration',
        'demuxer-lavf-probe-info',
      ]) {
        try {
          final got = await native.getProperty(key);
          _mark('lavf_default $key=$got');
        } catch (err) {
          _mark('lavf_default $key get_fail:$err');
        }
      }
    } else {
      _mark('platform_not_NativePlayer=${player.platform.runtimeType}');
    }
  }

  bool _interestingLog(PlayerLog log) {
    if (log.level == 'error' || log.level == 'warn' || log.level == 'fatal') {
      return true;
    }
    if (log.level != 'debug' && log.level != 'v' && log.level != 'info') {
      return false;
    }
    final t = '${log.prefix} ${log.text}'.toLowerCase();
    return t.contains('rtsp') ||
        t.contains('lavf') ||
        t.contains('461') ||
        t.contains('setup') ||
        t.contains('describe') ||
        t.contains('transport') ||
        t.contains('udp') ||
        t.contains('tcp');
  }

  void _attachStreams(Player player) {
    _subs.add(
      player.stream.error.listen((e) {
        _mark('error=$e');
        if (mounted) setState(() => _error = e);
      }),
    );
    _subs.add(
      player.stream.playing.listen((v) {
        _mark('playing=$v');
        if (v) {
          _noPlayingTimer?.cancel();
          _noPlayingTimer = null;
        }
      }),
    );
    _subs.add(player.stream.buffering.listen((v) => _mark('buffering=$v')));
    _subs.add(
      player.stream.width.listen((w) {
        if (w != null) _mark('width=$w');
      }),
    );
    _subs.add(
      player.stream.height.listen((h) {
        if (h != null) _mark('height=$h');
      }),
    );
    _subs.add(
      player.stream.log.listen((log) {
        if (_interestingLog(log)) {
          _mark('mpv[${log.level}] ${log.prefix}: ${log.text}');
        }
      }),
    );
  }

  Future<void> _start() async {
    if (_busy) return;
    final url = _resolveUrl();
    if (url == null) {
      setState(() => _error = '请填写合法的 rtsp:// 地址');
      return;
    }

    // Debug 跳过；Release 仅设备流才探测记录仪
    if (!kDebugMode && _isDeviceUrl(url)) {
      final app = context.read<AppState>();
      if (!app.deviceOnline) {
        final ok = await app.ensureConnected();
        if (!ok || !mounted) {
          setState(() => _error = '未连接行车记录仪');
          return;
        }
      }
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    _timeline.clear();
    _sw
      ..reset()
      ..start();
    _mark('session_start ios=${Platform.operatingSystemVersion}');
    _mark('url=$url');
    _mark('player=media_kit');
    _mark('custom_url=${!_isDeviceUrl(url)}');
    try {
      await _disposePlayer(flushLog: false);
      final player = Player(
        configuration: const PlayerConfiguration(logLevel: MPVLogLevel.debug),
      );
      final video = VideoController(player);
      _mark('created');
      _attachStreams(player);
      await _configureRtsp(player);
      _mark('open_called');
      await player.open(Media(url), play: true);
      _mark(
        'open_returned playing=${player.state.playing} '
        'buffering=${player.state.buffering}',
      );
      if (!mounted) {
        await player.dispose();
        return;
      }
      setState(() {
        _player = player;
        _video = video;
        _started = true;
      });
      _noPlayingTimer?.cancel();
      _noPlayingTimer = Timer(const Duration(seconds: 10), () {
        if (!mounted) return;
        if (_player?.state.playing != true) {
          _mark(
            'timeout_no_playing after 10s '
            'playing=${_player?.state.playing} '
            'buffering=${_player?.state.buffering} '
            'w=${_player?.state.width} h=${_player?.state.height}',
          );
          unawaited(_flushSessionLog(title: 'RTSP 10s 无 playing'));
        }
      });
    } catch (e, st) {
      _mark('open_exception=$e');
      if (!mounted) return;
      setState(() {
        _error = '打开实时流失败：$e';
        _started = false;
      });
      await context.read<FieldErrorLog>().report(
        title: '打开实时流失败',
        error: '${_timeline.join('\n')}\n$e',
        stackTrace: st,
        contextLabel: '实时页',
        showBanner: false,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      _mark('stop_called');
      await _disposePlayer();
      if (mounted) {
        setState(() {
          _started = false;
          _error = null;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openLandscape() async {
    if (_video == null || !_started) {
      await _start();
      if (!mounted || _video == null) return;
    }
    final flip = context.read<AppState>().liveFlip180;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _LiveLandscapePage(controller: _video!, flip180: flip),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final flip = app.liveFlip180;
    // 实时流为 4:3；录像回放仍是 16:9
    Widget video = AspectRatio(
      aspectRatio: 4 / 3,
      child: ColoredBox(
        color: Colors.black,
        child: _video != null && _started
            ? Video(controller: _video!, controls: NoVideoControls)
            : Center(
                child: Text(
                  _error ?? '点击下方开始预览',
                  style: const TextStyle(color: Colors.white70),
                  textAlign: TextAlign.center,
                ),
              ),
      ),
    );

    if (flip) {
      video = Transform.rotate(angle: 3.1415926535, child: video);
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        video,
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _urlCtrl,
          enabled: !_busy && !_started,
          decoration: InputDecoration(
            labelText: 'RTSP 地址',
            hintText: _defaultTestRtspUrl,
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: IconButton(
              tooltip: '填入设备默认流',
              onPressed: (_busy || _started)
                  ? null
                  : () => setState(
                      () => _urlCtrl.text = DeviceEndpoints.liveRtspUrl,
                    ),
              icon: const Icon(Icons.restart_alt),
            ),
          ),
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableSuggestions: false,
          style: const TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 4),
        Text(
          '可改成任意 rtsp:// 地址自测。',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('画面翻转 180°'),
          subtitle: const Text('仅本机显示，不改记录仪'),
          value: flip,
          onChanged: (v) => app.setLiveFlip180(v),
        ),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy ? null : _start,
                icon: const Icon(Icons.play_arrow),
                label: const Text('开始预览'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: (_started && !_busy) ? _stop : null,
                icon: const Icon(Icons.stop),
                label: const Text('停止'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _busy ? null : _openLandscape,
          icon: const Icon(Icons.fullscreen),
          label: const Text('全屏查看'),
        ),
      ],
    );
  }
}

class _LiveLandscapePage extends StatefulWidget {
  const _LiveLandscapePage({required this.controller, required this.flip180});

  final VideoController controller;
  final bool flip180;

  @override
  State<_LiveLandscapePage> createState() => _LiveLandscapePageState();
}

class _LiveLandscapePageState extends State<_LiveLandscapePage> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget video = Video(
      controller: widget.controller,
      controls: NoVideoControls,
    );
    if (widget.flip180) {
      video = Transform.rotate(angle: 3.1415926535, child: video);
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Center(child: video),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close, color: Colors.white, size: 28),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
