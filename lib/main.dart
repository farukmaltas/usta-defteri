import 'dart:ui';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'cloud_sync.dart';
import 'l10n.dart';
import 'notifications.dart';
import 'screens/home_shell.dart';
import 'screens/lock_screen.dart';
import 'store.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  final store = AppStore();
  await store.load();
  store.cleanupOrphanPhotos();
  await Reminders.init();
  store.addListener(() => Reminders.scheduleSoon(store));
  Reminders.scheduleSoon(store);
  await CloudSync.instance.init(store); // internet olmasa da açılış engellenmez
  await _initCrashReports(store);
  runApp(ChangeNotifierProvider<AppStore>.value(value: store, child: const UstaApp()));
}

/// Çökme ve hata raporları (Firebase Crashlytics). Kullanıcı ayarlardan kapatabilir.
Future<void> _initCrashReports(AppStore store) async {
  if (!CloudSync.instance.ready) return;
  try {
    final c = FirebaseCrashlytics.instance;
    await c.setCrashlyticsCollectionEnabled(store.settings.crashReports && !kDebugMode);
    FlutterError.onError = c.recordFlutterFatalError;
    PlatformDispatcher.instance.onError = (error, stack) {
      c.recordError(error, stack, fatal: true);
      return true;
    };
  } catch (e) {
    debugPrint('Crashlytics başlatılamadı: $e');
  }
}

class UstaApp extends StatelessWidget {
  const UstaApp({super.key});

  @override
  Widget build(BuildContext context) {
    final lang = context.select<AppStore, String>((s) => s.settings.languageCode);
    final mode = context.select<AppStore, String>((s) => s.settings.themeMode);
    return MaterialApp(
      title: L10n(lang).t('appName'),
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: switch (mode) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      locale: Locale(lang),
      supportedLocales: L10n.supported.map((c) => Locale(c)).toList(),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // Kilit, tüm sayfaların üstünde durur; uygulama arkada açık kalır
      builder: (context, child) => LockGate(child: child ?? const SizedBox()),
      home: const HomeShell(),
    );
  }

  ThemeData _theme(Brightness b) {
    final dark = b == Brightness.dark;
    // Kurumsal palet: lacivert üst/alt çubuk, amber vurgu, gri-mavi zemin, beyaz kartlar.
    // Koyu temada orta mavi ana renk: üzerinde beyaz yazı okunur.
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.navy, brightness: b).copyWith(
      primary: dark ? const Color(0xFF3D73C2) : AppColors.navy,
      onPrimary: Colors.white,
      secondary: AppColors.amber,
    );
    final linkColor = dark ? const Color(0xFF9CC0F5) : AppColors.navy;
    // Koyu temada zemin saydamdır; arkada üstten siyaha inen bulutlu ışıma (DarkBackdrop) görünür.
    final bg = dark ? Colors.transparent : const Color(0xFFE3E9F1);
    final card = dark ? const Color(0x17FFFFFF) : Colors.white;
    final line = dark ? const Color(0x24FFFFFF) : const Color(0xFFD3DCE7);
    final bar = dark ? Colors.transparent : AppColors.navy;
    final radius = BorderRadius.circular(14);

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Roboto',
      pageTransitionsTheme: dark
          ? const PageTransitionsTheme(builders: {
              TargetPlatform.android: BackdropPageTransitions(),
              TargetPlatform.iOS: BackdropPageTransitions(),
            })
          : null,
      dialogTheme: dark ? const DialogThemeData(backgroundColor: Color(0xFF151B24)) : null,
      bottomSheetTheme: dark ? const BottomSheetThemeData(backgroundColor: Color(0xFF151B24)) : null,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      appBarTheme: AppBarTheme(
        backgroundColor: bar,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: const TextStyle(fontFamily: 'Roboto', fontSize: 20, fontWeight: FontWeight.w600, color: Colors.white),
      ),
      cardTheme: CardThemeData(
        color: card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.all(4),
        shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: line)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: dark ? const Color(0xE6080B10) : bar,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.amber,
        elevation: 0,
        iconTheme: WidgetStateProperty.resolveWith((st) => IconThemeData(
              color: st.contains(WidgetState.selected) ? AppColors.navy : Colors.white70,
            )),
        labelTextStyle: WidgetStateProperty.resolveWith((st) => TextStyle(
              fontFamily: 'Roboto',
              fontSize: 12,
              fontWeight: st.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
              color: st.contains(WidgetState.selected) ? Colors.white : Colors.white70,
            )),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: card,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: line)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: line)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
      ),
      dividerColor: line,
      dividerTheme: DividerThemeData(color: line),
      chipTheme: ChipThemeData(
        backgroundColor: card,
        side: BorderSide(color: line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          textStyle: const TextStyle(fontFamily: 'Roboto', fontSize: 15, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          textStyle: const TextStyle(fontFamily: 'Roboto', fontSize: 15, fontWeight: FontWeight.w600),
          foregroundColor: linkColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          side: BorderSide(color: dark ? line : const Color(0xFFC9D3E2)),
          backgroundColor: card,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: linkColor,
          textStyle: const TextStyle(fontFamily: 'Roboto', fontSize: 14, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        extendedTextStyle: const TextStyle(fontFamily: 'Roboto', fontWeight: FontWeight.w600),
      ),
    );
  }
}
