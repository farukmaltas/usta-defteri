import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n.dart';
import '../notifications.dart';
import '../drive_backup.dart';
import 'onboarding_screen.dart';
import '../store.dart';
import 'agenda_screen.dart';
import 'customers_screen.dart';
import 'dashboard_screen.dart';
import 'jobs_screen.dart';
import 'settings_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final store = context.read<AppStore>();
      if (!store.settings.onboarded) {
        if (store.jobs.isNotEmpty || store.customers.isNotEmpty || store.settings.businessName.isNotEmpty) {
          // Mevcut kullanıcı: kurulumu gösterme (meslek İşletme bilgilerinden seçilebilir)
          store.settings.onboarded = true;
          store.saveSettings();
        } else {
          Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const OnboardingScreen()));
        }
      }
      if (store.settings.notificationsEnabled) Reminders.requestPermission();
      DriveBackup.instance.autoIfDue(store);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Uygulama arka plana geçerken günlük Drive yedeği zamanı geldiyse al
    if (state == AppLifecycleState.paused) DriveBackup.instance.autoIfDue(context.read<AppStore>());
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AppStore>(); // dil değişince etiketler yenilensin
    final l = context.l;
    const pages = [DashboardScreen(), AgendaScreen(), JobsScreen(), CustomersScreen(), SettingsScreen()];
    return Scaffold(
      body: pages[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.dashboard_outlined), selectedIcon: const Icon(Icons.dashboard), label: l.t('navDashboard')),
          NavigationDestination(icon: const Icon(Icons.calendar_month_outlined), selectedIcon: const Icon(Icons.calendar_month), label: l.t('navAgenda')),
          NavigationDestination(icon: const Icon(Icons.handyman_outlined), selectedIcon: const Icon(Icons.handyman), label: l.t('navJobs')),
          NavigationDestination(icon: const Icon(Icons.people_outline), selectedIcon: const Icon(Icons.people), label: l.t('navCustomers')),
          NavigationDestination(icon: const Icon(Icons.settings_outlined), selectedIcon: const Icon(Icons.settings), label: l.t('navSettings')),
        ],
      ),
    );
  }
}
