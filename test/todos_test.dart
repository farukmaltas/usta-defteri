import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:usta_defteri/screens/dashboard_screen.dart';
import 'package:usta_defteri/store.dart';

void main() {
  test('ana sayfa yapılacaklar: geciken ödeme önce, tahsilat, eski teklif, bakım', () async {
    final dir = await Directory.systemTemp.createTemp('usta_todo');
    await Directory('${dir.path}/photos').create();
    final store = AppStore()..attachDirectory(dir);
    final now = DateTime.now();
    String ago(int d) => now.subtract(Duration(days: d)).toIso8601String();
    final f = File('${dir.path}/y.json');
    await f.writeAsString(jsonEncode({
      'app': 'usta_defteri',
      'data': {
        'customers': [],
        'settings': {},
        'jobs': [
          {'id': 'a', 'no': 1, 'title': 'Tahsil', 'createdAt': ago(2), 'status': 'done', 'laborCost': 1000},
          {'id': 'b', 'no': 2, 'title': 'Geciken', 'createdAt': ago(30), 'status': 'done', 'laborCost': 500, 'dueDate': ago(5)},
          {'id': 'c', 'no': 3, 'title': 'Yeni teklif', 'createdAt': ago(1), 'status': 'quote', 'laborCost': 800},
          {'id': 'd', 'no': 4, 'title': 'Eski teklif', 'createdAt': ago(6), 'status': 'quote', 'laborCost': 800},
          {'id': 'e', 'no': 5, 'title': 'Bakım', 'createdAt': ago(300), 'status': 'cancelled', 'maintenanceDue': now.add(const Duration(days: 5)).toIso8601String()},
        ],
      },
      'photos': {},
    }));
    await store.restoreBackup(f.path, merge: false);
    final t = buildTodos(store);
    expect(t.map((x) => x.job.id).toList(), ['b', 'a', 'd', 'e']);
    expect(t.first.kind, TodoKind.overdue);
    expect(t.first.days, 5);
    expect(t[1].kind, TodoKind.collect);
    expect(t[2].kind, TodoKind.quote);
    expect(t[3].kind, TodoKind.maintenance);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  });
}
