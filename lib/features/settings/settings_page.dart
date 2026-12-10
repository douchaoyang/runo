import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../core/error/field_error_log.dart';
import '../../core/storage/wifi_credentials_store.dart';
import '../../widgets/app_about_footer.dart';
import 'error_log_page.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _ssid;
  late final TextEditingController _password;
  bool _obscure = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final creds = context.read<AppState>().credentials;
    _ssid = TextEditingController(text: creds?.ssid ?? '');
    _password = TextEditingController(text: creds?.password ?? '88888888');
  }

  @override
  void dispose() {
    _ssid.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final ssid = _ssid.text.trim();
    final password = _password.text;
    if (ssid.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写 SSID 和密码')),
      );
      return;
    }
    setState(() => _saving = true);
    await context.read<AppState>().saveWifi(
          WifiCredentials(ssid: ssid, password: password),
        );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已保存 Wi‑Fi 信息')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            '记录仪 Wi‑Fi',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            '首次连接请手动填写热点名称与密码，之后可在此修改。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _ssid,
            decoration: const InputDecoration(
              labelText: 'SSID（热点名称）',
              border: OutlineInputBorder(),
            ),
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: _obscure,
            decoration: InputDecoration(
              labelText: '密码',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
              ),
            ),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('保存'),
          ),
          const SizedBox(height: 32),
          Text(
            '真机问题记录',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            '出错时会置顶详细错误（可复制、需手动关闭），并写入本机历史，方便上车断网时事后整理。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.bug_report_outlined),
            title: Text(
              '查看问题记录 (${context.watch<FieldErrorLog>().count})',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ErrorLogPage()),
              );
            },
          ),
          const SizedBox(height: 24),
          Text(
            '关于',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          const Text(
            '鲁诺行车 · 本地连接记录仪查看与下载录像。',
          ),
          const SizedBox(height: 16),
          const AppAboutFooter(compact: true),
        ],
      ),
    );
  }
}
