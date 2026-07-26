import 'package:drift/drift.dart';

import 'data/database.dart';

/// Flip to true to populate a few sample medications on first launch (for demos
/// / screenshots). Ships as false.
const bool kSeedDemoData = false;

/// Flip to true to (re)create a single "TEST DOSE" scheduled ~2 minutes from
/// launch on every start. Used only for on-device reliability testing. Ships as
/// false. This exercises the REAL production path (syncSchedules → exact alarm).
const bool kSeedImminentTest = false;

class DevSeed {
  static Future<void> maybeSeed(AppDatabase db) async {
    if (!kSeedDemoData) return;
    final List<Medication> existing = await db.activeMedications();
    if (existing.isNotEmpty) return;
    await db.insertMedication(MedicationsCompanion.insert(
      name: 'Vitamin D',
      reminderType: ReminderType.everyDay,
      timesCsv: '08:00',
      dose: const Value('1 capsule'),
    ));
    await db.insertMedication(MedicationsCompanion.insert(
      name: 'Metformin',
      reminderType: ReminderType.everyDay,
      timesCsv: '08:00,20:00',
      dose: const Value('500 mg'),
    ));
    await db.insertMedication(MedicationsCompanion.insert(
      name: 'Atorvastatin',
      reminderType: ReminderType.everyDay,
      timesCsv: '21:00',
      dose: const Value('20 mg'),
    ));
  }

  static Future<void> maybeSeedImminentTest(AppDatabase db) async {
    if (!kSeedImminentTest) return;
    final List<Medication> all = await db.activeMedications();
    for (final Medication m in all) {
      if (m.name == 'TEST DOSE') {
        await db.deleteMedication(m.id);
      }
    }
    final DateTime t = DateTime.now().add(const Duration(minutes: 2));
    final String hhmm =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    await db.insertMedication(MedicationsCompanion.insert(
      name: 'TEST DOSE',
      reminderType: ReminderType.everyDay,
      timesCsv: hhmm,
      dose: const Value('reliability test'),
    ));
  }
}
