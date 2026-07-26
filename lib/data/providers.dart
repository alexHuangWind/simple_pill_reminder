import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'database.dart';

final Provider<AppDatabase> dbProvider = Provider<AppDatabase>((Ref ref) {
  final AppDatabase db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final StreamProvider<List<Medication>> activeMedicationsProvider =
    StreamProvider<List<Medication>>(
  (Ref ref) => ref.watch(dbProvider).watchActiveMedications(),
);

/// Dose logs for the current calendar day (status of today's slots).
final StreamProvider<List<DoseLog>> todayLogsProvider =
    StreamProvider<List<DoseLog>>((Ref ref) {
  final AppDatabase db = ref.watch(dbProvider);
  final DateTime now = DateTime.now();
  final DateTime start = DateTime(now.year, now.month, now.day);
  final DateTime end = start.add(const Duration(days: 1));
  return db.watchDoseLogsBetween(start, end);
});

final StreamProvider<List<DoseLog>> historyProvider =
    StreamProvider<List<DoseLog>>(
  (Ref ref) => ref.watch(dbProvider).watchRecentLogs(),
);

/// Local medicine-name list for autocomplete. Bundled asset, no network.
final FutureProvider<List<String>> medNamesProvider =
    FutureProvider<List<String>>((Ref ref) async {
  final String raw = await rootBundle.loadString('assets/medications.json');
  final List<dynamic> list = jsonDecode(raw) as List<dynamic>;
  return list.map((dynamic e) => e.toString()).toList();
});
