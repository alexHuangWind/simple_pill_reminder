import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

/// How a medication repeats.
enum ReminderType { everyDay, specificDays }

/// Outcome of a single scheduled dose.
enum DoseStatus { taken, later, skipped, missed }

/// One medication + its repeat rule. Times and weekdays are stored as CSV to
/// keep the MVP schema flat ("08:00,20:00", "1,3,5"). The DB is the single
/// source of truth; notifications are always re-derived from it.
class Medications extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get dose => text().nullable()();
  IntColumn get reminderType => intEnum<ReminderType>()();
  IntColumn get intervalDays => integer().withDefault(const Constant(1))();
  TextColumn get daysOfWeekCsv => text().withDefault(const Constant(''))();
  TextColumn get timesCsv => text()();
  DateTimeColumn get startDate => dateTime().withDefault(currentDateAndTime)();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// A logged dose outcome for a specific medication + scheduled time.
class DoseLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get medicationId =>
      integer().references(Medications, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get scheduledFor => dateTime()();
  IntColumn get status => intEnum<DoseStatus>()();
  DateTimeColumn get actionedAt => dateTime().withDefault(currentDateAndTime)();
}

@DriftDatabase(tables: <Type>[Medications, DoseLogs])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(driftDatabase(name: 'simple_pill_reminder'));

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) => m.createAll(),
        beforeOpen: (OpeningDetails details) async {
          // "Every X days" was removed; its enum index (2) no longer maps. Rewrite
          // any legacy rows to "every day" so they still deserialize. Safe to drop
          // once no device holds pre-removal data.
          await customStatement(
            'UPDATE medications SET reminder_type = 0, interval_days = 1 '
            'WHERE reminder_type = 2',
          );
        },
      );

  // --- medications ---
  Stream<List<Medication>> watchActiveMedications() =>
      (select(medications)
            ..where((Medications m) => m.isActive.equals(true))
            ..orderBy(<OrderClauseGenerator<Medications>>[
              (Medications m) => OrderingTerm.asc(m.name),
            ]))
          .watch();

  Future<List<Medication>> activeMedications() =>
      (select(medications)..where((Medications m) => m.isActive.equals(true)))
          .get();

  Future<int> insertMedication(MedicationsCompanion m) =>
      into(medications).insert(m);

  Future<bool> updateMedication(Medication m) =>
      update(medications).replace(m);

  Future<int> deleteMedication(int id) =>
      (delete(medications)..where((Medications m) => m.id.equals(id))).go();

  // --- dose logs ---
  /// Upsert by (medicationId, scheduledFor): a dose slot has exactly one state.
  Future<void> upsertDoseLog({
    required int medicationId,
    required DateTime scheduledFor,
    required DoseStatus status,
  }) async {
    await (delete(doseLogs)
          ..where((DoseLogs d) =>
              d.medicationId.equals(medicationId) &
              d.scheduledFor.equals(scheduledFor)))
        .go();
    await into(doseLogs).insert(
      DoseLogsCompanion.insert(
        medicationId: medicationId,
        scheduledFor: scheduledFor,
        status: status,
      ),
    );
  }

  Stream<List<DoseLog>> watchDoseLogsBetween(DateTime start, DateTime end) =>
      (select(doseLogs)
            ..where((DoseLogs d) =>
                d.scheduledFor.isBiggerOrEqualValue(start) &
                d.scheduledFor.isSmallerThanValue(end)))
          .watch();

  Stream<List<DoseLog>> watchRecentLogs({int limit = 300}) =>
      (select(doseLogs)
            ..orderBy(<OrderClauseGenerator<DoseLogs>>[
              (DoseLogs d) => OrderingTerm.desc(d.scheduledFor),
            ])
            ..limit(limit))
          .watch();

  /// One-shot read of logs in [start, end) — used by missed-dose detection.
  Future<List<DoseLog>> doseLogsBetween(DateTime start, DateTime end) =>
      (select(doseLogs)
            ..where((DoseLogs d) =>
                d.scheduledFor.isBiggerOrEqualValue(start) &
                d.scheduledFor.isSmallerThanValue(end)))
          .get();

  /// Insert [DoseStatus.missed] rows in one batch. Caller has already filtered
  /// out doses that already have a log, so these are plain inserts.
  Future<void> insertMissedDoses(
      List<({int medicationId, DateTime scheduledFor})> doses) async {
    if (doses.isEmpty) return;
    await batch((Batch b) {
      b.insertAll(
        doseLogs,
        doses
            .map((({int medicationId, DateTime scheduledFor}) d) =>
                DoseLogsCompanion.insert(
                  medicationId: d.medicationId,
                  scheduledFor: d.scheduledFor,
                  status: DoseStatus.missed,
                ))
            .toList(),
      );
    });
  }
}
