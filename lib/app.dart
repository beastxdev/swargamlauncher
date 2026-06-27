import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import 'core/state/app_providers.dart';
import 'core/theme/app_theme.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/splash_screen.dart';
import 'services/discord_rpc_service.dart';
import 'widgets/title_bar.dart';

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    await DiscordRpcService.instance.initialize();
    await windowManager.ensureInitialized();
    const options = WindowOptions(
      title: 'Swargam Launcher',
      minimumSize: Size(1080, 680),
      center: true,
      backgroundColor: Colors.transparent,
      titleBarStyle: TitleBarStyle.hidden,
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  runApp(const ProviderScope(child: SwargamLauncherRoot()));
}

class SwargamLauncherRoot extends StatefulWidget {
  const SwargamLauncherRoot({super.key});

  @override
  State<SwargamLauncherRoot> createState() => _SwargamLauncherRootState();
}

class _SwargamLauncherRootState extends State<SwargamLauncherRoot>
    with WindowListener {
  @override
  void initState() {
    super.initState();
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      windowManager.addListener(this);
    }
  }

  @override
  void dispose() {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      windowManager.removeListener(this);
    }
    super.dispose();
  }

  @override
  Future<void> onWindowClose() async {
    await DiscordRpcService.instance.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const SwargamLauncherApp();
  }
}

class SwargamLauncherApp extends ConsumerWidget {
  const SwargamLauncherApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final startupState = ref.watch(startupProvider);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Swargam Launcher',
      theme: AppTheme.dark,
      builder: (context, child) {
        return Scaffold(
          body: Column(
            children: [
              const TitleBar(),
              Expanded(child: child ?? const SizedBox.shrink()),
            ],
          ),
        );
      },
      home: startupState.when(
        data: (username) {
          if (username != null && username.trim().isNotEmpty) {
            return HomeScreen(username: username);
          }
          return const LoginScreen();
        },
        loading: () => const SplashScreen(),
        error: (_, stackTrace) => const LoginScreen(),
      ),
    );
  }
}
