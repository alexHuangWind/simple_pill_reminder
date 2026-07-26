// Unit tests for the pure scheduling/missed-dose logic. These cover the two
// correctness-sensitive pieces of the dose-record loop without needing a DB or
// a device:
//   - mostRecentOccurrence: cross-midnight date inference for captured actions
//   - missedDoses: which past, un-acted doses become "Missed"

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_pill_reminder/data/database.dart';
import 'package:simple_pill_reminder/data/schedule.dart';

Medication _med({
  int id = 1,
  ReminderType type = ReminderType.everyDay,
  String times = '08:00',
  String days = '',
  int interval = 1,
  DateTime? start,
}) {
  return Medication(
    id: id,
    name: 'Test',
    reminderType: type,
    intervalDays: interval,
    daysOfWeekCsv: days,
    timesCsv: times,
    startDate: start ?? DateTime(2026, 1, 1),
    isActive: true,
    createdAt: DateTime(2026, 1, 1),
  );
}

void main() {
  group('mostRecentOccurrence', () {
    test('time already passed today -> today', () {
      final DateTime now = DateTime(2026, 6, 14, 10, 0);
      expect(mostRecentOccurrence(now, 8, 0), DateTime(2026, 6, 14, 8, 0));
    });

    test('time still in the future today -> yesterday', () {
      // 22:00 dose, tapped at 08:00 next morning from the tray.
      final DateTime now = DateTime(2026, 6, 14, 8, 0);
      expect(mostRecentOccurrence(now, 22, 0), DateTime(2026, 6, 13, 22, 0));
    });

    test('late dose tapped just after midnight -> previous day', () {
      final DateTime now = DateTime(2026, 6, 14, 0, 10);
      expect(mostRecentOccurrence(now, 23, 50), DateTime(2026, 6, 13, 23, 50));
    });

    test('exactly now -> today (not after)', () {
      final DateTime now = DateTime(2026, 6, 14, 8, 0);
      expect(mostRecentOccurrence(now, 8, 0), DateTime(2026, 6, 14, 8, 0));
    });
  });

  group('missedDoses', () {
    // now = 2026-06-14 10:00, grace deadline (cutoff) = 09:00.
    final DateTime now = DateTime(2026, 6, 14, 10, 0);
    final DateTime cutoff = now.subtract(const Duration(minutes: 60));
    final DateTime today = DateTime(2026, 6, 14);
    final DateTime from = today.subtract(const Duration(days: 14));

    test('everyday med, no logs -> one missed per day since start', () {
      // Started 2 days ago -> days 12, 13, 14 all at 08:00 (< 09:00 cutoff).
      final List<({int medicationId, DateTime scheduledFor})> missed =
          missedDoses(
        meds: <Medication>[_med(start: DateTime(2026, 6, 12))],
        logged: <String>{},
        from: from,
        cutoff: cutoff,
        today: today,
      );
      expect(missed.length, 3);
      expect(missed.map((e) => e.scheduledFor), <DateTime>[
        DateTime(2026, 6, 12, 8, 0),
        DateTime(2026, 6, 13, 8, 0),
        DateTime(2026, 6, 14, 8, 0),
      ]);
    });

    test('a logged dose is not re-marked missed', () {
      final List<({int medicationId, DateTime scheduledFor})> missed =
          missedDoses(
        meds: <Medication>[_med(start: DateTime(2026, 6, 12))],
        logged: <String>{doseLogKey(1, DateTime(2026, 6, 13, 8, 0))},
        from: from,
        cutoff: cutoff,
        today: today,
      );
      expect(missed.length, 2);
      expect(
        missed.any((e) => e.scheduledFor == DateTime(2026, 6, 13, 8, 0)),
        isFalse,
      );
    });

    test('dose within the grace window is not yet missed', () {
      // 09:30 today is after the 09:00 cutoff -> not missed yet.
      final List<({int medicationId, DateTime scheduledFor})> missed =
          missedDoses(
        meds: <Medication>[
          _med(times: '09:30', start: DateTime(2026, 6, 14)),
        ],
        logged: <String>{},
        from: from,
        cutoff: cutoff,
        today: today,
      );
      expect(missed, isEmpty);
    });

    test('specific-days med only misses on its scheduled weekdays', () {
      // 2026-06-14 is a Sunday(7); 12=Fri(5), 13=Sat(6). Med on Mon/Fri (1,5).
      final List<({int medicationId, DateTime scheduledFor})> missed =
          missedDoses(
        meds: <Medication>[
          _med(
            type: ReminderType.specificDays,
            days: '1,5',
            start: DateTime(2026, 6, 8),
          ),
        ],
        logged: <String>{},
        from: from,
        cutoff: cutoff,
        today: today,
      );
      // Within 06-08..06-14: Mondays 06-08; Fridays 06-12. Both at 08:00.
      expect(missed.map((e) => e.scheduledFor), <DateTime>[
        DateTime(2026, 6, 8, 8, 0),
        DateTime(2026, 6, 12, 8, 0),
      ]);
    });

    test('multiple dose times in a day each get evaluated', () {
      final List<({int medicationId, DateTime scheduledFor})> missed =
          missedDoses(
        meds: <Medication>[
          _med(times: '08:00,20:00', start: DateTime(2026, 6, 14)),
        ],
        logged: <String>{},
        from: from,
        cutoff: cutoff,
        today: today,
      );
      // Today 08:00 < 09:00 cutoff -> missed; 20:00 is future -> not missed.
      expect(missed.map((e) => e.scheduledFor),
          <DateTime>[DateTime(2026, 6, 14, 8, 0)]);
    });
  });
}
