import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n.dart';
import '../notifications.dart';
import '../drive_backup.dart';
import 'onboarding_screen.dart';
import '../store.dart';
import 'add_sheet.dart';
import 'customers_screen.dart';
import 'dashboard_screen.dart';
import 'money_screen.dart';
import '../widgets.dart';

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
    // 0 Bugün · 1 İşler (Liste/Ajanda) · 2 "+" (sekme değil, ekleme menüsü) · 3 Müşteriler · 4 Para
    const pages = <int, Widget>{0: DashboardScreen(), 1: JobsTab(), 3: CustomersScreen(), 4: MoneyScreen()};
    return Scaffold(
      body: pages[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) {
          if (i == 2) {
            showAddSheet(context);
          } else {
            setState(() => _index = i);
          }
        },
        destinations: [
          NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home), label: l.t('navToday')),
          NavigationDestination(icon: const Icon(Icons.handyman_outlined), selectedIcon: const Icon(Icons.handyman), label: l.t('navJobs')),
          NavigationDestination(
            icon: Container(
              width: 52,
              height: 40,
              decoration: BoxDecoration(color: AppColors.amber, borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.add, color: AppColors.navy, size: 28),
            ),
            label: l.t('navAdd'),
          ),
          NavigationDestination(icon: const Icon(Icons.people_outline), selectedIcon: const Icon(Icons.people), label: l.t('navCustomers')),
          NavigationDestination(icon: const Icon(Icons.account_balance_wallet_outlined), selectedIcon: const Icon(Icons.account_balance_wallet), label: l.t('navMoney')),
        ],
      ),
    );
  }
}
