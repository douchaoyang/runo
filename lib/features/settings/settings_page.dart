import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../core/protocol/date_archive.dart';
import '../../widgets/app_about_footer.dart';
import '../../widgets/toast.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _busy = false;

  Future<void> _syncDeviceTime() async {
    final app = context.read<AppState>();
    if (!await app.ensureConnected()) {
      if (mounted) showToast(context, '未连接行车记录仪，无法同步设备时间');
      return;
    }
    setState(() => _busy = true);
    try {
      final now = DateTime.now();
      await app.device.syncDeviceTime(now);
      if (mounted) showToast(context, '同步成功 ${formatSyncTime(now)}');
    } catch (e) {
      if (mounted) showToast(context, '同步失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('记录仪', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Text('连接记录仪热点后可同步设备时间。', style: theme.textTheme.bodySmall),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: _busy ? null : _syncDeviceTime,
          child: const Text('同步设备时间'),
        ),
        if (_busy) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
        ],
        const SizedBox(height: 28),
        Text('关于', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        const Text('鲁诺行车 · 本地连接记录仪查看与下载录像。'),
        const SizedBox(height: 16),
        const AppAboutFooter(),
      ],
    );
  }
}
