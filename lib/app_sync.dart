import 'data/database.dart';
import 'data/pending_actions.dart';
import 'data/schedule.dart';
import 'dev_seed.dart';
import 'notification_service.dart';

/// A dose with no recorded outcome is auto-marked Missed once it is this many
/// minutes past its scheduled time.
const int kMissedGraceMinutes = 60;

/// How far back to scan for un-acted (missed) doses when the app is opened.
/// Bounds the work and avoids retroactively flooding History.
const int kMissedLookbackDays = 14;

/// Keeps notifications in sync with the database, and drains notification-action
/// taps captured while the app was backgrounded/killed.
class AppSync {
  /// Run on app start and on resume.
  static Future<void> bootstrap(AppDatabase db) async {
    await DevSeed.maybeSeed(db);
    await DevSeed.maybeSeedImminentTest(db);
    await drainPending(db); // apply captured taps first, so they win over Missed
    await markMissed(db);
    await resync(db);
  }

  /// Auto-mark past doses with no outcome as Missed. Runs on start/resume so a
  /// user who hasn't opened the app for days still gets an honest record.
  static Future<void> markMissed(AppDatabase db) async {
    final DateTime now = DateTime.now();
    final DateTime cutoff =
        now.subtract(const Duration(minutes: kMissedGraceMinutes));
    final DateTime today = DateTime(now.year, now.month, now.day);
    final DateTime from =
        today.subtract(const Duration(days: kMissedLookbackDays));

    final List<Medication> meds = await db.activeMedications();
    final List<DoseLog> logs = await db.doseLogsBetween(from, now);
    final Set<String> logged = <String>{
      for (final DoseLog l in logs) doseLogKey(l.medicationId, l.scheduledFor),
    };

    final List<({int medicationId, DateTime scheduledFor})> missed =
        missedDoses(
      meds: meds,
      logged: logged,
      from: from,
      cutoff: cutoff,
      today: today,
    );
    await db.insertMissedDoses(missed);
  }

  static Future<void> drainPending(AppDatabase db) async {
    final List<PendingAction> actions = await PendingActions.drain();
    for (final PendingAction a in actions) {
      final DoseStatus? status = _statusFrom(a.status);
      if (status == null) continue;
      await db.upsertDoseLog(
        medicationId: a.medId,
        scheduledFor: a.scheduledFor,
        status: status,
      );
    }
  }

  /// Re-derive every notification from the active medication list.
  static Future<void> resync(AppDatabase db) async {
    final List<Medication> meds = await db.activeMedications();
    await NotificationService.instance.syncSchedules(meds);
  }

  static DoseStatus? _statusFrom(String s) {
    switch (s) {
      case 'taken':
        return DoseStatus.taken;
      case 'skip':
        return DoseStatus.skipped;
    }
    return null;
  }
}
