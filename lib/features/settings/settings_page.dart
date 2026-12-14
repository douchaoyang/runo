import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../core/error/field_error_log.dart';
import '../../widgets/app_about_footer.dart';
import 'error_log_page.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _busy = false;

  Future<void> _showResult(String title, String message, {bool ok = true}) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SelectableText(message),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  Future<void> _runDeviceAction(
    String label,
    Future<String> Function() action, {
    bool confirmDestructive = false,
    String? confirmText,
  }) async {
    final app = context.read<AppState>();
    // Debug 下 ensureConnected 直接 true；Release 仍会探测
    if (!app.deviceOnline) {
      final ok = await app.ensureConnected();
      if (!mounted) return;
      if (!ok) {
        await _showResult('无法执行', '未连接行车记录仪，无法执行$label', ok: false);
        return;
      }
    }
    if (confirmDestructive) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(label),
          content: Text(confirmText ?? '确认执行？此操作不可恢复。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确认'),
            ),
          ],
        ),
      );
      if (go != true) return;
    }
    setState(() => _busy = true);
    try {
      final body = await action();
      if (!mounted) return;
      await _showResult('$label成功', body.trim().isEmpty ? '操作已完成' : body.trim());
    } catch (e) {
      if (!mounted) return;
      await _showResult('$label失败', e.toString(), ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final log = context.watch<FieldErrorLog>();

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('记录仪', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(
          'SD 卡满请手动格式化。画面翻转仅影响本机预览。',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        FilledButton.tonal(
          onPressed: _busy
              ? null
              : () => _runDeviceAction(
                    '格式化 SD 卡',
                    () => app.device.formatSd(),
                    confirmDestructive: true,
                    confirmText: '将清空记录仪 SD 卡上的全部录像，且不可恢复。确认格式化？',
                  ),
          child: const Text('格式化 SD 卡'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _busy
              ? null
              : () => _runDeviceAction(
                    '同步设备时间',
                    () => app.device.syncDeviceTime(),
                  ),
          child: const Text('同步设备时间'),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('实时画面翻转 180°'),
          subtitle: const Text('仅本机显示'),
          value: app.liveFlip180,
          onChanged: app.setLiveFlip180,
        ),
        if (_busy) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
        ],
        const SizedBox(height: 28),
        Text('真机问题记录', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('记录真机问题'),
          value: log.enabled,
          onChanged: (v) => log.setEnabled(v),
        ),
        if (log.enabled)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.bug_report_outlined),
            title: Text('查看问题记录 (${log.count})'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ErrorLogPage()),
              );
            },
          ),
        const SizedBox(height: 24),
        Text('关于', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        const Text('鲁诺行车 · 本地连接记录仪查看与下载录像。'),
        const SizedBox(height: 16),
        const AppAboutFooter(),
      ],
    );
  }
}
