import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_vlc_player/flutter_vlc_player.dart';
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
  VlcPlayerController? _controller;
  bool _secondary = false;
  String? _error;
  bool _started = false;
  bool _busy = false;

  @override
  void dispose() {
    _disposePlayer();
    super.dispose();
  }

  Future<void> _disposePlayer() async {
    final c = _controller;
    _controller = null;
    if (c != null) {
      try {
        await c.stop();
      } catch (_) {}
      await c.dispose();
    }
  }

  Future<void> _start() async {
    final app = context.read<AppState>();
    if (!app.deviceOnline) {
      final ok = await app.ensureConnected();
      if (!ok || !mounted) {
        setState(() => _error = '未连接行车记录仪');
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    await _disposePlayer();
    final host = app.deviceHost;
    final url = DeviceEndpoints.rtspLive(host, secondary: _secondary);
    try {
      final controller = VlcPlayerController.network(
        url,
        hwAcc: HwAcc.auto,
        autoPlay: true,
        options: VlcPlayerOptions(
          advanced: VlcAdvancedOptions([
            VlcAdvancedOptions.networkCaching(800),
          ]),
          rtp: VlcRtpOptions([VlcRtpOptions.rtpOverRtsp(true)]),
        ),
      );
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _started = true;
        _busy = false;
      });
    } catch (e, st) {
      if (!mounted) return;
      setState(() {
        _error = '打开实时流失败：$e';
        _started = false;
        _busy = false;
      });
      await context.read<FieldErrorLog>().report(
        title: '打开实时流失败',
        error: 'url=$url\n$e',
        stackTrace: st,
        contextLabel: '实时页',
      );
    }
  }

  Future<void> _stop() async {
    await _disposePlayer();
    if (mounted) {
      setState(() {
        _started = false;
        _error = null;
      });
    }
  }

  Future<void> _openLandscape() async {
    if (_controller == null || !_started) {
      await _start();
      if (!mounted || _controller == null) return;
    }
    final flip = context.read<AppState>().liveFlip180;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            _LiveLandscapePage(controller: _controller!, flip180: flip),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final flip = app.liveFlip180;

    Widget video = AspectRatio(
      aspectRatio: 16 / 9,
      child: ColoredBox(
        color: Colors.black,
        child: _controller != null && _started
            ? VlcPlayer(
                controller: _controller!,
                aspectRatio: 16 / 9,
                placeholder: const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
              )
            : Center(
                child: Text(
                  _error ?? (app.deviceOnline ? '点击下方开始预览' : '请先连接设备'),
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
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('使用辅码流'),
          value: _secondary,
          onChanged: (v) async {
            setState(() => _secondary = v);
            if (_started) {
              await _stop();
              await _start();
            }
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('画面翻转 180°'),
          subtitle: const Text('仅本机显示，不改动记录仪'),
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
                onPressed: _started ? _stop : null,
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
        const SizedBox(height: 8),
        Text(
          '实时流使用 VLC（RTSP）。列表回放使用系统播放器。',
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _LiveLandscapePage extends StatefulWidget {
  const _LiveLandscapePage({required this.controller, required this.flip180});

  final VlcPlayerController controller;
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
    Widget video = VlcPlayer(
      controller: widget.controller,
      aspectRatio: 16 / 9,
      placeholder: const Center(
        child: CircularProgressIndicator(color: Colors.white),
      ),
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
