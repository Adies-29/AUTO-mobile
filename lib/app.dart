import 'dart:async';

import 'package:auto/core/providers/ai_companion_provider.dart';
import 'package:auto/core/providers/app_providers.dart';
import 'package:auto/core/providers/auth_provider.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/theme/colors.dart';
import 'package:auto/core/theme/theme.dart';
import 'package:auto/features/diagnostic/screens/diagnostic_screen.dart';
import 'package:auto/features/home/screens/home_screen.dart';
import 'package:auto/features/liveData/screens/live_data_screen.dart';
import 'package:auto/features/settings/screens/settings_screen.dart';
import 'package:auto/features/shared/widgets/bottom_nav_bar.dart';
import 'package:auto/features/shared/widgets/ai%20companion/auri_controller.dart';
import 'package:auto/features/shared/widgets/ai%20companion/floating_ai_companion.dart';
import 'package:auto/features/shared/widgets/loading_overlay.dart';
import 'package:auto/features/shared/widgets/tanya_ai.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: buildAppProviders(navigatorKey: rootNavigatorKey),
      child: Builder(
        builder: (context) => MaterialApp(
          navigatorKey: rootNavigatorKey,
          navigatorObservers: [context.read<AiCompanionNavigatorObserver>()],
          title: 'AUTO Mobile',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.theme,
          builder: (context, child) {
            final companion = context.watch<AiCompanionProvider>();
            final auth = context.watch<AuthProvider>();
            final obd = context.watch<ObdConnectionProvider>();
            return LoadingOverlay(
              isLoading: obd.isConnecting,
              child: FloatingAiCompanion(
                controller: context.read<AuriController>(),
                autoHideAfter: const Duration(seconds: 15),
                enabled: companion.canShow && auth.isLoggedIn,
                onOpenChat: () async {
                  await showModalBottomSheet<void>(
                    context: rootNavigatorKey.currentContext!,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => const TanyaAiScreen(),
                  );
                },
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
          home: const MyAppScreen(),
        ),
      ),
    );
  }
}

class MyAppScreen extends StatefulWidget {
  const MyAppScreen({super.key});

  @override
  State<MyAppScreen> createState() => _MyAppScreenState();
}

class _MyAppScreenState extends State<MyAppScreen> {
  int currentIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_initializeAppState());
    });
  }

  Future<void> _initializeAppState() async {
    await Future.wait<void>([
      context.read<AiCompanionProvider>().loadSettings(),
      context.read<AuthProvider>().restoreSession(),
    ]);
    if (mounted) {
      context.read<AiCompanionProvider>().setAppReady(true);
    }
  }

  final List<Widget> pages = [
    const HomeScreen(),
    const LiveDataScreen(),
    const DiagnosticScreen(),
    const SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: currentIndex, children: pages),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.only(left: 16, right: 16, bottom: 16),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(30),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 15,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(30),
            child: BottomNavBar(
              currentIndex: currentIndex,
              onTap: (index) => setState(() => currentIndex = index),
            ),
          ),
        ),
      ),
    );
  }
}
