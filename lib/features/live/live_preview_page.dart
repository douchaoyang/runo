import 'package:flutter/material.dart';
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
  late final Player _player;
  late final VideoController _controller;
  bool _secondary = false;
  String? _error;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _player = Player();
    _controller = VideoController(_player);
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final app = context.read<AppState>();
    setState(() {
      _error = null;
      _started = false;
    });
    if (!app.deviceOnline) {
      final ok = await app.probeDevice();
      if (!ok) {
        const msg = '设备未在线，请先在「连接」页加入热点并探测';
        setState(() => _error = msg);
        if (mounted) {
          await context.read<FieldErrorLog>().report(
                title: '实时预览无法开始',
                error: msg,
                contextLabel: '实时页',
              );
        }
        return;
      }
    }
    final host = app.deviceHost ?? DeviceEndpoints.primaryHost;
    final url = DeviceEndpoints.rtspLive(host, secondary: _secondary);
    try {
      await _player.open(Media(url));
      if (mounted) {
        setState(() {
          _started = true;
          _error = null;
        });
      }
    } catch (e, st) {
      if (mounted) {
        setState(() => _error = '打开实时流失败：$e\n$url');
        await context.read<FieldErrorLog>().report(
              title: '打开实时流失败',
              error: 'url=$url\n$e',
              stackTrace: st,
              contextLabel: '实时页 · ${_secondary ? "辅码流" : "主码流"}',
            );
      }
    }
  }

  Future<void> _stop() async {
    await _player.stop();
    if (mounted) setState(() => _started = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Column(
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ColoredBox(
            color: Colors.black,
            child: _started
                ? Video(controller: _controller)
                : Center(
                    child: Text(
                      _error ??
                          (app.deviceOnline
                              ? '点击下方开始预览'
                              : '请先连接设备'),
                      style: const TextStyle(color: Colors.white70),
                      textAlign: TextAlign.center,
                    ),
                  ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              SwitchListTile(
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
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _start,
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
              const SizedBox(height: 8),
              Text(
                '实时流使用 RTSP（media_kit）。列表回放使用系统播放器。',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
