import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'core/protocol/local_http.dart';
import 'home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  await LocalHttp.prepareLocalNetworkPermission();

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
  };

  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState()..bootstrap(),
      child: const RunoApp(),
    ),
  );
}

class RunoApp extends StatelessWidget {
  const RunoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '鲁诺行车',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1B4F72),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(centerTitle: true),
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.iOS: _FadeSlidePageTransitionsBuilder(),
            TargetPlatform.macOS: _FadeSlidePageTransitionsBuilder(),
            TargetPlatform.android: _FadeSlidePageTransitionsBuilder(),
            TargetPlatform.linux: _FadeSlidePageTransitionsBuilder(),
            TargetPlatform.windows: _FadeSlidePageTransitionsBuilder(),
            TargetPlatform.fuchsia: _FadeSlidePageTransitionsBuilder(),
          },
        ),
      ),
      home: const _RootGate(),
    );
  }
}

class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (!app.bootstrapped) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return const HomeShell();
  }
}

/// 淡入 + 轻微上滑，用于 MaterialPageRoute / 设置子页等。
class _FadeSlidePageTransitionsBuilder extends PageTransitionsBuilder {
  const _FadeSlidePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.04),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}
