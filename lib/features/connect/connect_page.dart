import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../core/error/field_error_log.dart';

class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key});

  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  bool _busy = false;

  Future<void> _guideJoinWifi() async {
    final app = context.read<AppState>();
    final creds = app.credentials;
    if (creds == null) return;

    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('手动加入记录仪 Wi‑Fi'),
        content: Text(
          '个人开发者账号无法由 App 自动加网。\n\n'
          '请在系统设置 → 无线局域网 中连接：\n'
          '名称：${creds.ssid}\n'
          '密码：${creds.password}\n\n'
          '连上后返回本 App，再点「探测设备」。',
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(text: 'SSID: ${creds.ssid}\n密码: ${creds.password}'),
              );
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text('已复制 SSID 和密码'),
                    duration: Duration(seconds: 2),
                  ),
                );
              }
            },
            child: const Text('复制凭据'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('打开设置'),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;

    setState(() => _busy = true);
    await app.connectHotspot();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _probeOnly() async {
    setState(() => _busy = true);
    final app = context.read<AppState>();
    final online = await app.probeDevice();
    if (!online && mounted) {
      await context.read<FieldErrorLog>().report(
            title: '探测设备失败',
            error: app.statusMessage ?? '未发现记录仪网关',
            contextLabel: '连接页 · 探测',
          );
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final creds = app.credentials;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('当前 Wi‑Fi 凭据', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Text('SSID：${creds?.ssid ?? '未设置'}'),
                Text('密码：${creds == null ? '未设置' : creds.password}'),
                const SizedBox(height: 8),
                Text(
                  '因个人 Apple 开发者账号不支持 Hotspot 能力，请手动连上记录仪热点后再探测。密码可在设置中修改。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _busy || creds == null ? null : _guideJoinWifi,
          icon: const Icon(Icons.settings),
          label: const Text('打开系统设置加入 Wi‑Fi'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy ? null : _probeOnly,
          icon: const Icon(Icons.search),
          label: const Text('探测设备'),
        ),
        const SizedBox(height: 20),
        if (_busy) const Center(child: CircularProgressIndicator()),
        if (app.statusMessage != null) ...[
          const SizedBox(height: 12),
          Text(app.statusMessage!),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Icon(
              app.deviceOnline ? Icons.check_circle : Icons.cancel,
              color: app.deviceOnline ? Colors.green : Colors.redAccent,
            ),
            const SizedBox(width: 8),
            Text(
              app.deviceOnline ? '设备在线 · ${app.deviceHost}' : '设备离线',
            ),
          ],
        ),
      ],
    );
  }
}
