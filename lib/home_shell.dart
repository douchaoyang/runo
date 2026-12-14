import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'features/connect/connect_page.dart';
import 'features/library/video_library_view.dart';
import 'features/live/live_preview_page.dart';
import 'features/settings/settings_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  final _deviceLibraryKey = GlobalKey<VideoLibraryViewState>();
  final _localLibraryKey = GlobalKey<VideoLibraryViewState>();

  /// 弹窗展示中忽略重复点击，避免叠多个提示
  bool _dialogShowing = false;

  Future<void> _onTabSelected(int i) async {
    // 实时 / 设备：先确认已连接（Debug 跳过，方便自测 RTSP）
    if (!kDebugMode && (i == 1 || i == 2)) {
      final app = context.read<AppState>();
      if (!app.deviceOnline) {
        if (_dialogShowing || app.connecting) return;
        final ok = await app.ensureConnected();
        if (!mounted) return;
        if (!ok) {
          if (_dialogShowing) return;
          _dialogShowing = true;
          try {
            final action = await showDialog<String>(
              context: context,
              barrierDismissible: true,
              builder: (ctx) => AlertDialog(
                title: const Text('未连接行车记录仪'),
                content: const Text(
                  '请先到「连接」页连接记录仪，或打开系统设置加入记录仪 Wi‑Fi。',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, 'wifi'),
                    child: const Text('打开系统设置'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, 'connect'),
                    child: const Text('去连接'),
                  ),
                ],
              ),
            );
            if (!mounted) return;
            if (action == 'wifi') {
              await app.openWifiSettings();
            }
            setState(() => _index = 0);
            return;
          } finally {
            _dialogShowing = false;
          }
        }
      }
    }

    setState(() => _index = i);
    if (i == 2) {
      _deviceLibraryKey.currentState?.refresh();
    } else if (i == 3) {
      _localLibraryKey.currentState?.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final connecting = context.watch<AppState>().connecting;

    return Stack(
      children: [
        Scaffold(
          body: SafeArea(
            bottom: false,
            child: IndexedStack(
              index: _index,
              children: [
                const ConnectPage(),
                const LivePreviewPage(),
                VideoLibraryView(
                  key: _deviceLibraryKey,
                  kind: LibraryKind.device,
                ),
                VideoLibraryView(
                  key: _localLibraryKey,
                  kind: LibraryKind.local,
                ),
                const SettingsPage(),
              ],
            ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: connecting ? (_) {} : _onTabSelected,
            destinations: const [
              NavigationDestination(icon: Icon(Icons.wifi), label: '连接'),
              NavigationDestination(icon: Icon(Icons.live_tv), label: '实时'),
              NavigationDestination(icon: Icon(Icons.sd_card), label: '设备'),
              NavigationDestination(icon: Icon(Icons.folder), label: '本地'),
              NavigationDestination(icon: Icon(Icons.settings), label: '设置'),
            ],
          ),
        ),
        if (connecting)
          const ModalBarrier(dismissible: false, color: Color(0x33000000)),
        if (connecting)
          const Center(
            child: Card(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 28, vertical: 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 14),
                    Text('正在连接行车记录仪…'),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
