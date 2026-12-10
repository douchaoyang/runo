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

  Future<void> _refreshCurrentLibrary() async {
    final key = _index == 2 ? _deviceLibraryKey : _localLibraryKey;
    await key.currentState?.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final titles = ['连接', '实时', '设备录像', '本地', '设置'];
    final showRefresh = _index == 2 || _index == 3;

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_index]),
        actions: [
          if (showRefresh)
            IconButton(
              tooltip: '刷新列表',
              onPressed: _refreshCurrentLibrary,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: IndexedStack(
        index: _index,
        children: [
          const ConnectPage(),
          const LivePreviewPage(),
          VideoLibraryView(key: _deviceLibraryKey, kind: LibraryKind.device),
          VideoLibraryView(key: _localLibraryKey, kind: LibraryKind.local),
          const SettingsPage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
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
