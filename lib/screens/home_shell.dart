import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n.dart';
import '../notifications.dart';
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

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.read<AppStore>().settings.notificationsEnabled) Reminders.requestPermission();
    });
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
