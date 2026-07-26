import 'database.dart';

/// A time of day, stored independently of Flutter's TimeOfDay so the data layer
/// stays UI-framework-free.
class DoseTime {
  const DoseTime(this.hour, this.minute);
  final int hour;
  final int minute;

  String get hhmm =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  static DoseTime parse(String s) {
    final List<String> p = s.split(':');
    return DoseTime(int.parse(p[0]), int.parse(p[1]));
  }
}

List<DoseTime> parseTimes(String csv) {
  if (csv.trim().isEmpty) return const <DoseTime>[];
  final List<DoseTime> out = csv
      .split(',')
      .where((String s) => s.trim().isNotEmpty)
      .map((String s) => DoseTime.parse(s.trim()))
      .toList();
  out.sort((DoseTime a, DoseTime b) =>
      (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute));
  return out;
}

String formatTimes(List<DoseTime> times) =>
    times.map((DoseTime t) => t.hhmm).join(',');

/// Weekdays use DateTime convention: Mon=1 .. Sun=7.
Set<int> parseDays(String csv) => csv
    .split(',')
    .where((String s) => s.trim().isNotEmpty)
    .map((String s) => int.parse(s.trim()))
    .toSet();

String formatDays(Set<int> days) {
  final List<int> sorted = days.toList()..sort();
  return sorted.join(',');
}

/// Whether [med] is due on the calendar day [day].
bool isScheduledOn(Medication med, DateTime day) {
  switch (med.reminderType) {
    case ReminderType.everyDay:
      return true;
    case ReminderType.specificDays:
      return parseDays(med.daysOfWeekCsv).contains(day.weekday);
  }
}

/// The concrete dose datetimes for [med] on [day] (empty if not scheduled).
List<DateTime> doseDateTimesOn(Medication med, DateTime day) {
  if (!isScheduledOn(med, day)) return const <DateTime>[];
  return parseTimes(med.timesCsv)
      .map((DoseTime t) =>
          DateTime(day.year, day.month, day.day, t.hour, t.minute))
      .toList();
}

/// Stable key for a dose occurrence, used to match scheduled doses against
/// logged outcomes. A repeating notification can't carry its firing date in the
/// payload, so both the action-capture path and the missed-detection path must
/// agree on how a `(medId, scheduledFor)` pair is identified.
String doseLogKey(int medId, DateTime scheduledFor) =>
    '$medId|${scheduledFor.toIso8601String()}';

/// The most recent occurrence of [hour]:[minute] at or before [now].
///
/// A repeating notification's payload only has the time (HH:MM), not the date,
/// because the same notification fires on many days. So when an action is
/// captured we infer the dose's calendar day: if today's HH:MM is still in the
/// future, the dose must have been yesterday's (e.g. a 23:50 dose tapped at
/// 00:10, or last night's notification tapped this morning).
DateTime mostRecentOccurrence(DateTime now, int hour, int minute) {
  final DateTime candidate = DateTime(now.year, now.month, now.day, hour, minute);
  return candidate.isAfter(now)
      ? candidate.subtract(const Duration(days: 1))
      : candidate;
}

/// Scheduled dose occurrences that count as "missed": strictly before [cutoff]
/// (the grace deadline, e.g. now − 60 min), within the window [from]..[today],
/// due on a day the med is scheduled, and with no outcome already in [logged]
/// (a set of [doseLogKey]s). [today] is the calendar day of "now".
List<({int medicationId, DateTime scheduledFor})> missedDoses({
  required List<Medication> meds,
  required Set<String> logged,
  required DateTime from,
  required DateTime cutoff,
  required DateTime today,
}) {
  final List<({int medicationId, DateTime scheduledFor})> out =
      <({int medicationId, DateTime scheduledFor})>[];
  final Set<String> seen = <String>{};
  for (final Medication med in meds) {
    DateTime day = DateTime(from.year, from.month, from.day);
    final DateTime medStart =
        DateTime(med.startDate.year, med.startDate.month, med.startDate.day);
    if (day.isBefore(medStart)) day = medStart;
    while (!day.isAfter(today)) {
      for (final DateTime at in doseDateTimesOn(med, day)) {
        if (!at.isBefore(cutoff)) continue; // still within grace, or future
        final String key = doseLogKey(med.id, at);
        if (logged.contains(key) || !seen.add(key)) continue;
        out.add((medicationId: med.id, scheduledFor: at));
      }
      day = day.add(const Duration(days: 1));
    }
  }
  return out;
}

String humanRepeat(Medication med) {
  switch (med.reminderType) {
    case ReminderType.everyDay:
      return 'Every day';
    case ReminderType.specificDays:
      const List<String> names = <String>[
        'Mon',
        'Tue',
        'Wed',
        'Thu',
        'Fri',
        'Sat',
        'Sun',
      ];
      final List<int> days = parseDays(med.daysOfWeekCsv).toList()..sort();
      return days.map((int d) => names[d - 1]).join(', ');
  }
}
