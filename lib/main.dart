import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/localization/app_strings.dart';
import 'core/theme/app_theme.dart';
import 'screens/login_otp_screen.dart';
import 'screens/parcel_tab_screen.dart';
import 'screens/passenger_home_screen.dart';
import 'screens/profile_hub_screen.dart';
import 'screens/profile_setup_screen.dart';
import 'screens/services_pass_screen.dart';
import 'screens/wallet_screen.dart';
import 'services/native_bridge_service.dart';
import 'state/passenger_controller.dart';
import 'widgets/ai_assistant_sheet.dart';
import 'widgets/ota_update_dialog.dart';
import 'widgets/vehicle_art.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const GoTurantPassengerApp());
}

class GoTurantPassengerApp extends StatelessWidget {
  const GoTurantPassengerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => PassengerController(),
      child: Consumer<PassengerController>(
        builder: (_, ctrl, __) => MaterialApp(
          title: 'GoTurant',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ctrl.isDark ? ThemeMode.dark : ThemeMode.light,
          home: const _PassengerGate(),
        ),
      ),
    );
  }
}

class _PassengerGate extends StatefulWidget {
  const _PassengerGate();

  @override
  State<_PassengerGate> createState() => _PassengerGateState();
}

class _PassengerGateState extends State<_PassengerGate> with WidgetsBindingObserver {
  int _tabIndex = 0;
  bool _splashDone = false;
  bool _otaDialogShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NativeBridgeService.setAppInForeground(true);
    Timer(const Duration(milliseconds: 850), () {
      if (mounted) setState(() => _splashDone = true);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isFg = state == AppLifecycleState.resumed;
    if (isFg) {
      try {
        context.read<PassengerController>().onAppResumed();
      } catch (_) {
        NativeBridgeService.setAppInForeground(true);
      }
    } else {
      NativeBridgeService.setAppInForeground(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _maybeShowOtaDialog(BuildContext context, PassengerController ctrl) {
    if (_otaDialogShown || !ctrl.hasUpdateAvailable) return;
    _otaDialogShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => OtaUpdateDialog(
          appTitle: 'GoTurant',
          versionName: ctrl.latestVersion,
          releaseNotes: ctrl.releaseNotes,
          downloadUrl: ctrl.updateDownloadUrl,
          onLater: () {
            Navigator.pop(ctx);
            ctrl.dismissOtaForSession();
          },
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<PassengerController>();
    final lang = ctrl.language;

    if (!_splashDone || ctrl.initializing) {
      return const _BrandSplashScreen(
        title: 'GoTurant',
        subtitle: 'E-Rickshaw • Auto • Bike • Cab',
      );
    }

    if (!ctrl.isLoggedIn) {
      return const LoginOtpScreen();
    }

    if (ctrl.needsProfileSetup) {
      return const ProfileSetupScreen();
    }

    _maybeShowOtaDialog(context, ctrl);

    final pages = [
      const PassengerHomeScreen(),
      ServicesPassScreen(onGoToRide: () => setState(() => _tabIndex = 0)),
      ParcelTabScreen(onGoToRideBooking: () => setState(() => _tabIndex = 0)),
      ProfileHubScreen(
        onOpenWallet: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => Scaffold(
                appBar: AppBar(title: const Text('Wallet & Payments')),
                body: const WalletScreen(),
              ),
            ),
          );
        },
        onOpenServices: () => setState(() => _tabIndex = 1),
        onBookRide: () => setState(() => _tabIndex = 0),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            GoTurantOvalBadge(
              label: AppStrings.get(lang, 'appTitle'),
              fontSize: 16,
            ),
          ],
        ),
        actions: [
          if (ctrl.aiAssistantEnabled)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () => PassengerAiAssistantSheet.open(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: ctrl.isDark
                        ? AppTheme.primaryYellow.withAlpha(32)
                        : AppTheme.charcoal,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: AppTheme.primaryYellow,
                      width: 1.2,
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.auto_awesome, size: 15, color: AppTheme.primaryYellow),
                      SizedBox(width: 4),
                      Text(
                        'Ask',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.primaryYellow,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          IconButton(
            onPressed: ctrl.toggleTheme,
            tooltip: ctrl.isDark ? 'White Mode' : 'Dark Mode',
            icon: Icon(
              ctrl.isDark ? Icons.wb_sunny_rounded : Icons.nightlight_round,
              color: ctrl.isDark ? AppTheme.primaryYellow : AppTheme.charcoal,
            ),
          ),
          TextButton(
            onPressed: ctrl.toggleLanguage,
            child: Text(
              lang == AppLanguage.en ? 'EN | हिं' : 'हिं | EN',
              style: TextStyle(
                color: ctrl.isDark ? AppTheme.primaryYellow : AppTheme.accentBlue,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (ctrl.hasUpdateAvailable)
            MaterialBanner(
              backgroundColor: AppTheme.primaryYellow.withAlpha(45),
              leading:
                  const Icon(Icons.system_update, color: AppTheme.primaryYellowDark),
              content: Text(
                'GoTurant v${ctrl.latestVersion} is ready! Tap Update for live 1–100% in-app install.',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
              ),
              actions: [
                TextButton(
                  onPressed: ctrl.dismissOtaForSession,
                  child: const Text('Later'),
                ),
                ElevatedButton(
                  onPressed: () {
                    showDialog(
                      context: context,
                      barrierDismissible: false,
                      builder: (ctx) => OtaUpdateDialog(
                        appTitle: 'GoTurant',
                        versionName: ctrl.latestVersion,
                        releaseNotes: ctrl.releaseNotes,
                        downloadUrl: ctrl.updateDownloadUrl,
                        onLater: () {
                          Navigator.pop(ctx);
                          ctrl.dismissOtaForSession();
                        },
                      ),
                    );
                  },
                  child: const Text('Update'),
                ),
              ],
            ),
          Expanded(
            child: IndexedStack(
              index: _tabIndex,
              children: pages,
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        indicatorColor: AppTheme.primaryYellow.withAlpha(90),
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Ride',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view),
            label: 'All Services',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'Parcel',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

class _BrandSplashScreen extends StatelessWidget {
  final String title;
  final String subtitle;

  const _BrandSplashScreen({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.85, end: 1.0),
                  duration: const Duration(milliseconds: 550),
                  curve: Curves.easeOutBack,
                  builder: (_, scale, child) =>
                      Transform.scale(scale: scale, child: child),
                  child: Column(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(30),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withAlpha(32),
                              blurRadius: 24,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(30),
                          child: Image.asset(
                            'assets/images/app_icon.jpg',
                            width: 118,
                            height: 118,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const GoTurantOvalBadge(fontSize: 28),
                      const SizedBox(height: 10),
                      Text(
                        subtitle.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.4,
                          color: Color(0xFF4B5563),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 26),
                const SizedBox(
                  width: 140,
                  child: LinearProgressIndicator(
                    color: Color(0xFFFFCA20),
                    backgroundColor: Color(0xFFE5E7EB),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
