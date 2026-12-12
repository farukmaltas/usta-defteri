import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'l10n.dart';
import 'models.dart';
import 'store.dart';
import 'utils.dart';

/// Yerel bildirimler: yarınki işler, yaklaşan saatli işler, bekleyen alacaklar.
/// Veri her değiştiğinde tüm bildirimler yeniden planlanır.
class Reminders {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static Timer? _debounce;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'usta_reminders',
      'Hatırlatmalar',
      channelDescription: 'İş ve tahsilat hatırlatmaları',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  static Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(
        const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      );
      _ready = true;
    } catch (e) {
      debugPrint('Bildirim başlatılamadı: $e');
    }
  }

  static Future<void> requestPermission() async {
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (e) {
      debugPrint('Bildirim izni istenemedi: $e');
    }
  }

  /// Arka arkaya değişikliklerde tek sefer planlamak için kısa gecikme.
  static void scheduleSoon(AppStore store) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () => reschedule(store));
  }

  static Future<void> _at(int id, DateTime when, String title, String body) {
    // Yerel saat anlık zamana çevrilir; cihaz saat dilimi paketi gerekmez.
    return _plugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(when, tz.UTC),
      _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  static Future<void> reschedule(AppStore store) async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
      final s = store.settings;
      if (!s.notificationsEnabled) return;
      final l = L10n(s.languageCode);
      final now = DateTime.now();
      var id = 1;

      final upcoming = store.jobs
          .where((j) =>
              j.scheduledDate != null &&
              j.status != JobStatus.done &&
              j.scheduledDate!.isAfter(now) &&
              j.scheduledDate!.isBefore(now.add(const Duration(days: 30))))
          .toList()
        ..sort((a, b) => a.scheduledDate!.compareTo(b.scheduledDate!));

      for (final j in upcoming.take(40)) {
        final d = j.scheduledDate!;
        final who = store.customerById(j.customerId)?.name ?? '';
        final body = [
          if (who.isNotEmpty) who,
          if (hasTime(d)) formatTime(d),
          if (j.address.isNotEmpty) j.address,
        ].join(' • ');

        final eveningBefore = DateTime(d.year, d.month, d.day - 1, 20);
        if (eveningBefore.isAfter(now)) {
          await _at(id++, eveningBefore, l.t('notifTomorrow', {'title': j.title}), body);
        }
        if (hasTime(d)) {
          final hourBefore = d.subtract(const Duration(hours: 1));
          if (hourBefore.isAfter(now)) {
            await _at(id++, hourBefore, '${l.t('notifSoon', {'time': formatTime(d)})}: ${j.title}', body);
          }
        }
      }

      // Periyodik bakım: tarihi gelen işler için o gün 10:00'da hatırlatma (60 gün içi).
      for (final j in store.maintenanceDueSoon(days: 60).take(30)) {
        final due = j.maintenanceDue!;
        final at = DateTime(due.year, due.month, due.day, 10);
        if (!at.isAfter(now)) continue;
        final who = store.customerById(j.customerId)?.name ?? '';
        await _at(id++, at, l.t('maintNotifTitle'), [if (who.isNotEmpty) who, j.title].join(' • '));
      }

      // Tamamlanmış ama ödemesi kalan işler: bir sonraki sabah 10:00'da tek özet bildirim.
      final debts = store.jobs.where((j) => j.hasDebt && j.status == JobStatus.done).toList();
      if (debts.isNotEmpty) {
        final total = debts.fold<double>(0, (sum, j) => sum + j.balance);
        var at = DateTime(now.year, now.month, now.day, 10);
        if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
        await _at(
          9000,
          at,
          l.t('notifDebtTitle'),
          l.t('notifDebtBody', {'count': '${debts.length}', 'total': formatMoney(total, s)}),
        );
      }
    } catch (e) {
      debugPrint('Bildirim planlanamadı: $e');
    }
  }
}
