import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../core/protocol/device_endpoints.dart';
import '../../widgets/toast.dart';

class ConnectPage extends StatelessWidget {
  const ConnectPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final theme = Theme.of(context);
    final busy = app.connecting;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('连接记录仪', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          '请先连接「行车记录仪」设备 Wi-Fi。\n实时预览请复制实时地址到 VLC 播放。',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 20),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.5,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Wi‑Fi 信息示例', style: theme.textTheme.titleMedium),
              const SizedBox(height: 10),
              SelectableText('SSID：${DeviceEndpoints.tipSsid}'),
              const SizedBox(height: 4),
              SelectableText('密码：${DeviceEndpoints.tipPassword}'),
            ],
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: busy ? null : () => app.connectDashcam(),
          icon: const Icon(Icons.link),
          label: const Text('连接设备网关'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: busy ? null : () => app.openWifiSettings(),
          icon: const Icon(Icons.wifi),
          label: const Text('打开系统设置'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () async {
            await Clipboard.setData(
              const ClipboardData(text: DeviceEndpoints.rtspUrl),
            );
            if (context.mounted) showToast(context, '已复制 RTSP 地址');
          },
          icon: const Icon(Icons.copy),
          label: const Text('复制实时地址'),
        ),
        const SizedBox(height: 28),
        Row(
          children: [
            Icon(
              app.deviceOnline ? Icons.check_circle : Icons.cancel,
              color: app.deviceOnline ? Colors.green : Colors.redAccent,
            ),
            const SizedBox(width: 8),
            Text(
              app.deviceOnline ? '已连接' : '未连接',
              style: theme.textTheme.titleMedium,
            ),
          ],
        ),
        if (app.statusMessage != null &&
            app.statusMessage != '已连接' &&
            app.statusMessage != '未连接') ...[
          const SizedBox(height: 8),
          Text(app.statusMessage!, style: theme.textTheme.bodySmall),
        ],
      ],
    );
  }
}
