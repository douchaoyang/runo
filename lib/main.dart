import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'core/error/field_error_log.dart';
import 'core/error/sticky_error_banner.dart';
import 'core/protocol/local_http.dart';
import 'features/connect/wifi_setup_page.dart';
import 'home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  // 尽早触发 iOS「本地网络」权限弹窗（与 Safari 权限相互独立）
  await LocalHttp.prepareLocalNetworkPermission();

  final errorLog = FieldErrorLog();
  await errorLog.load();

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    errorLog.report(
      title: 'Flutter 框架错误',
      error: details.exceptionAsString(),
      contextLabel: details.context?.toString(),
      stackTrace: details.stack,
    );
  };

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: errorLog),
        ChangeNotifierProvider(create: (_) => AppState()..bootstrap()),
      ],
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
      ),
      builder: (context, child) {
        return StickyErrorBannerHost(child: child ?? const SizedBox.shrink());
      },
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
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (app.credentials == null) {
      return WifiSetupPage(onDone: () {});
    }
    return const HomeShell();
  }
}
