import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../core/storage/wifi_credentials_store.dart';
import '../../widgets/app_about_footer.dart';

/// 首次启动：手动填写 SSID + 密码
class WifiSetupPage extends StatefulWidget {
  const WifiSetupPage({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<WifiSetupPage> createState() => _WifiSetupPageState();
}

class _WifiSetupPageState extends State<WifiSetupPage> {
  final _ssid = TextEditingController();
  final _password = TextEditingController(text: '88888888');
  bool _obscure = true;
  bool _saving = false;

  @override
  void dispose() {
    _ssid.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    final ssid = _ssid.text.trim();
    final password = _password.text;
    if (ssid.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写热点名称和密码')),
      );
      return;
    }
    setState(() => _saving = true);
    await context.read<AppState>().saveWifi(
          WifiCredentials(ssid: ssid, password: password),
        );
    if (!mounted) return;
    setState(() => _saving = false);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              Text(
                '鲁诺行车',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: scheme.primary,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                '首次使用请填写记录仪 Wi‑Fi 热点名称与密码，信息仅保存在本机。',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 32),
              TextField(
                controller: _ssid,
                decoration: const InputDecoration(
                  labelText: 'SSID（热点名称）',
                  border: OutlineInputBorder(),
                  hintText: '例如 RUNO-XXXX',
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
                  helperText: '常见默认密码 88888888，请按实际设备填写',
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                  ),
                ),
              ),
              const Spacer(),
              FilledButton(
                onPressed: _saving ? null : _continue,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: _saving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('保存并继续'),
                ),
              ),
              const SizedBox(height: 24),
              const AppAboutFooter(),
            ],
          ),
        ),
      ),
    );
  }
}
