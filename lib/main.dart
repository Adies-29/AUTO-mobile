import 'dart:async';

import 'package:auto/core/providers/app_providers.dart';
import 'package:auto/core/providers/auth_provider.dart';
import 'package:auto/core/providers/obd_connection_provider.dart';
import 'package:auto/core/providers/vehicles_provider.dart';
import 'package:auto/features/diagnostic/screens/diagnostic_screen.dart';
import 'package:auto/features/home/screens/home_screen.dart';
import 'package:auto/features/liveData/screens/live_data_screen.dart';
import 'package:auto/features/settings/screens/settings_screen.dart';
import 'package:auto/features/shared/widgets/app_splash_loading.dart';
import 'package:auto/features/shared/widgets/bottom_nav_bar.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';

import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const MainApp());
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: buildAppProviders(navigatorKey: navigatorKey),
      child: MaterialApp(
        navigatorKey: navigatorKey,
        title: 'AUTO Mobile',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          fontFamily: 'Manrope',
          scaffoldBackgroundColor: Colors.white,
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4599FE)),
          useMaterial3: true,
        ),
        home: MainScreen(key: MainScreen.mainKey),
      ),
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  static final GlobalKey<MainScreenState> mainKey =
      GlobalKey<MainScreenState>();

  @override
  State<MainScreen> createState() => MainScreenState();
}

class MainScreenState extends State<MainScreen> {
  int currentIndex = 0;
  bool _isAppLoading = true;

  void selectTab(int index) {
    setState(() => currentIndex = index);
  }

  final List<Widget> pages = [
    const HomeScreen(),
    const LiveDataScreen(),
    const DiagnosticScreen(),
    const SettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    unawaited(_bootstrapSession());
  }

  Future<void> _bootstrapSession() async {
    final obd = context.read<ObdConnectionProvider>();
    final auth = context.read<AuthProvider>();
    final vehicles = context.read<VehiclesProvider>();

    await Future.wait<void>([
      obd.ensureSettingsLoaded(),
      auth.restoreSession(),
      Future<void>.delayed(const Duration(milliseconds: 1200)),
    ]);

    if (!mounted) return;
    if (auth.isLoggedIn && !auth.isOfflineSession) {
      unawaited(vehicles.fetchVehicles());
    } else if (auth.isLoggedIn) {
      unawaited(vehicles.loadSelectedVehicleId());
    }
    setState(() => _isAppLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_isAppLoading) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: AppSplashLoading(),
      );
    }

    return Scaffold(
      body: IndexedStack(index: currentIndex, children: pages),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Container(
            height: 60,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(30),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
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
