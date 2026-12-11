import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../core/protocol/device_endpoints.dart';

class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key});

  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  bool _busy = false;
  late final TextEditingController _hostCtrl;

  @override
  void initState() {
    super.initState();
    _hostCtrl = TextEditingController(text: DeviceEndpoints.primaryHost);
  }

  @override
  void dispose() {
    _hostCtrl.dispose();
    super.dispose();
  }

  Future<void> _guideJoinWifi() async {
    final app = context.read<AppState>();
    final creds = app.credentials;
    if (creds == null) return;

    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('手动加入记录仪 Wi‑Fi'),
        content: Text(
          '在系统设置 → 无线局域网 连接：\n'
          '名称：${creds.ssid}\n'
          '密码：${creds.password}\n\n'
          '连上后返回 App，点「使用此网关」即可，不用扫描。',
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(
                  text: 'SSID: ${creds.ssid}\n密码: ${creds.password}',
                ),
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

  Future<void> _useHost() async {
    final app = context.read<AppState>();
    setState(() => _busy = true);
    // 探测失败也立刻结束 busy，不卡界面
    await app.useKnownHost(_hostCtrl.text, probe: true);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final creds = app.credentials;
    if (app.deviceHost != null &&
        _hostCtrl.text != app.deviceHost &&
        !_hostCtrl.selection.isValid) {
      // keep user edits; only seed once via initState
    }

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('连接记录仪', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          '流程：连上记录仪 Wi‑Fi → 使用网关 ${DeviceEndpoints.primaryHost} → 去实时/录像库。\n'
          '不必反复扫描。',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Wi‑Fi', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Text('SSID：${creds?.ssid ?? '未设置'}'),
                Text('密码：${creds == null ? '未设置' : creds.password}'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _hostCtrl,
          decoration: const InputDecoration(
            labelText: '网关 IP',
            hintText: '192.168.100.1',
            border: OutlineInputBorder(),
          ),
          keyboardType: TextInputType.url,
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy ? null : _useHost,
          icon: const Icon(Icons.link),
          label: const Text('使用此网关（跳过扫描）'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy || creds == null ? null : _guideJoinWifi,
          icon: const Icon(Icons.settings),
          label: const Text('打开系统设置加入 Wi‑Fi'),
        ),
        const SizedBox(height: 20),
        if (_busy) const Center(child: CircularProgressIndicator()),
        if (app.statusMessage != null) ...[
          const SizedBox(height: 12),
          SelectableText(app.statusMessage!),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Icon(
              app.deviceOnline ? Icons.check_circle : Icons.cancel,
              color: app.deviceOnline ? Colors.green : Colors.redAccent,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                app.deviceOnline
                    ? '已连通 · ${app.deviceHost}'
                    : (app.deviceHost != null
                          ? '已记下网关 ${app.deviceHost}（待连 Wi‑Fi）'
                          : '未设置网关'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
