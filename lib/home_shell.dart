import 'package:flutter/material.dart';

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

  void _onTabSelected(int i) {
    setState(() => _index = i);
    // 切到设备页时再拉列表；失败由页面软处理，不卡主界面
    if (i == 2) {
      _deviceLibraryKey.currentState?.refresh();
    } else if (i == 3) {
      _localLibraryKey.currentState?.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _index,
          children: [
            const ConnectPage(),
            const LivePreviewPage(),
            VideoLibraryView(key: _deviceLibraryKey, kind: LibraryKind.device),
            VideoLibraryView(key: _localLibraryKey, kind: LibraryKind.local),
            const SettingsPage(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _onTabSelected,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.wifi), label: '连接'),
          NavigationDestination(icon: Icon(Icons.live_tv), label: '实时'),
          NavigationDestination(icon: Icon(Icons.sd_card), label: '设备'),
          NavigationDestination(icon: Icon(Icons.folder), label: '本地'),
          NavigationDestination(icon: Icon(Icons.settings), label: '设置'),
        ],
      ),
    );
  }
}
