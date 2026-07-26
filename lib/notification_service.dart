import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'data/database.dart';
import 'data/pending_actions.dart';
import 'data/schedule.dart';
import 'event_log.dart';

const String kDoseChannelId = 'dose_reminders';
const String kDoseChannelName = 'Medication reminders';
const String kDoseChannelDesc = 'Reminders to take your medication on time';
const String kDoseCategoryId = 'dose_actions';

/// Parses a `dose|<medId>|<HH:MM>` payload and records the action in the
/// SharedPreferences queue. Shared by the foreground and background handlers so
/// taps survive the app being killed (drained into Drift on next launch).
Future<void> _capture(NotificationResponse r, {required bool background}) async {
  final String prefix = background ? '[bg] ' : '';
  await EventLog.append(
    '${prefix}action id=${r.id} action=${r.actionId ?? "(tap)"} payload=${r.payload}',
  );
  final String? payload = r.payload;
  final String? action = r.actionId; // taken | later | skip | null(tap)
  if (payload == null || !payload.startsWith('dose|') || action == null) return;

  final List<String> parts = payload.split('|');
  if (parts.length < 3) return;
  final int medId = int.tryParse(parts[1]) ?? -1;
  if (medId < 0) return;
  final DoseTime t = DoseTime.parse(parts[2]);
  // Infer the dose's calendar day from the tap time: the repeating notification
  // only carries HH:MM, so a late-night dose tapped after midnight (or a tray
  // notification tapped the next morning) lands on its real day, not "today".
  final DateTime scheduledFor =
      mostRecentOccurrence(DateTime.now(), t.hour, t.minute);

  await PendingActions.enqueue(
    medId: medId,
    scheduledFor: scheduledFor,
    status: action,
  );
}

@pragma('vm:entry-point')
void notificationBackgroundHandler(NotificationResponse response) {
  _capture(response, background: true);
}

/// Owns ALL notification scheduling. The Drift database is the single source of
/// truth; [syncSchedules] re-derives every notification from it and should be
/// called on app start / resume / data change / reboot / timezone change.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  String _tzName = 'unknown';

  String get timeZoneName => _tzName;

  Future<void> init() async {
    if (_initialized) return;

    tzdata.initializeTimeZones();
    _tzName = (await FlutterTimezone.getLocalTimezone()).identifier;
    tz.setLocalLocation(tz.getLocation(_tzName));

    const AndroidInitializationSettings android =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    final DarwinInitializationSettings ios = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
      notificationCategories: <DarwinNotificationCategory>[
        DarwinNotificationCategory(
          kDoseCategoryId,
          actions: <DarwinNotificationAction>[
            DarwinNotificationAction.plain('taken', 'Taken'),
            DarwinNotificationAction.plain('skip', 'Skip'),
          ],
        ),
      ],
    );

    await _plugin.initialize(
      settings: InitializationSettings(android: android, iOS: ios),
      onDidReceiveNotificationResponse: _onForegroundResponse,
      onDidReceiveBackgroundNotificationResponse: notificationBackgroundHandler,
    );

    await _androidImpl?.createNotificationChannel(
      const AndroidNotificationChannel(
        kDoseChannelId,
        kDoseChannelName,
        description: kDoseChannelDesc,
        importance: Importance.max,
        playSound: true,
      ),
    );

    _initialized = true;
    await EventLog.append('service initialized (tz=$_tzName)');
  }

  AndroidFlutterLocalNotificationsPlugin? get _androidImpl =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  IOSFlutterLocalNotificationsPlugin? get _iosImpl =>
      _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();

  Future<void> _onForegroundResponse(NotificationResponse response) async {
    await _capture(response, background: false);
  }

  // ---------------------------------------------------------------------------
  // Permissions
  // ---------------------------------------------------------------------------
  Future<Map<String, bool>> requestPermissions() async {
    final Map<String, bool> result = <String, bool>{};
    if (defaultTargetPlatform == TargetPlatform.android) {
      result['notifications'] =
          await _androidImpl?.requestNotificationsPermission() ?? false;
      result['exactAlarm'] =
          await _androidImpl?.requestExactAlarmsPermission() ?? false;
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      result['ios'] = await _iosImpl?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    }
    await EventLog.append('permissions requested: $result');
    return result;
  }

  Future<bool> notificationsEnabled() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await _androidImpl?.areNotificationsEnabled() ?? false;
    }
    return true;
  }

  Future<bool> exactAlarmsAllowed() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await _androidImpl?.canScheduleExactNotifications() ?? false;
    }
    return true;
  }

  // ---------------------------------------------------------------------------
  // Notification content
  // ---------------------------------------------------------------------------
  NotificationDetails _doseDetails() {
    final AndroidNotificationDetails android = AndroidNotificationDetails(
      kDoseChannelId,
      kDoseChannelName,
      channelDescription: kDoseChannelDesc,
      // Explicit small icon: scheduled notifications are rebuilt natively from
      // serialized details, which do NOT inherit the init default icon. Without
      // this, the scheduled rebuild has a null icon and is silently dropped.
      icon: 'ic_stat_pill',
      importance: Importance.max,
      priority: Priority.high,
      category: AndroidNotificationCategory.alarm,
      playSound: true,
      actions: const <AndroidNotificationAction>[
        AndroidNotificationAction('taken', 'Taken',
            showsUserInterface: false, cancelNotification: true),
        AndroidNotificationAction('skip', 'Skip',
            showsUserInterface: false, cancelNotification: true),
      ],
    );
    const DarwinNotificationDetails ios = DarwinNotificationDetails(
      categoryIdentifier: kDoseCategoryId,
      interruptionLevel: InterruptionLevel.timeSensitive,
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    return NotificationDetails(android: android, iOS: ios);
  }

  // ---------------------------------------------------------------------------
  // Real scheduling: derive every notification from the medication list.
  // ---------------------------------------------------------------------------

  /// iOS allows at most 64 pending notifications. Stay safely under it; if a
  /// user has enough meds to exceed this, the overflow is logged (not silent).
  static const int _maxScheduled = 60;

  Future<void> syncSchedules(List<Medication> meds) async {
    await _plugin.cancelAll();
    // Notification ids are ephemeral: cancelAll wipes everything and we rebuild
    // from scratch, so a running counter is enough (no need for stable ids).
    int id = 0;
    int scheduled = 0;
    bool truncated = false;

    outer:
    for (final Medication med in meds) {
      final List<DoseTime> times = parseTimes(med.timesCsv);
      for (final DoseTime t in times) {
        final String payload = 'dose|${med.id}|${t.hhmm}';
        final String body = (med.dose != null && med.dose!.trim().isNotEmpty)
            ? 'Take ${med.dose!}'
            : 'Time to take your dose';

        final List<({tz.TZDateTime when, DateTimeComponents? match})> fires =
            <({tz.TZDateTime when, DateTimeComponents? match})>[];
        switch (med.reminderType) {
          case ReminderType.everyDay:
            fires.add((
              when: _nextInstanceOfTime(t.hour, t.minute),
              match: DateTimeComponents.time,
            ));
          case ReminderType.specificDays:
            for (final int weekday in parseDays(med.daysOfWeekCsv)) {
              fires.add((
                when: _nextWeekday(weekday, t.hour, t.minute),
                match: DateTimeComponents.dayOfWeekAndTime,
              ));
            }
        }

        for (final ({tz.TZDateTime when, DateTimeComponents? match}) f
            in fires) {
          if (scheduled >= _maxScheduled) {
            truncated = true;
            break outer;
          }
          await _zoned(
            id: id++,
            title: med.name,
            body: body,
            when: f.when,
            match: f.match,
            payload: payload,
          );
          scheduled++;
        }
      }
    }
    await EventLog.append(
      'synced schedules for ${meds.length} med(s): $scheduled notification(s)'
      '${truncated ? ' (TRUNCATED at $_maxScheduled — too many reminders)' : ''}',
    );
  }

  Future<void> _zoned({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime when,
    required DateTimeComponents? match,
    required String payload,
  }) async {
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: when,
      notificationDetails: _doseDetails(),
      androidScheduleMode: AndroidScheduleMode.alarmClock,
      matchDateTimeComponents: match,
      payload: payload,
    );
  }

  // ---------------------------------------------------------------------------
  // Scheduling helpers
  // ---------------------------------------------------------------------------
  tz.TZDateTime _nextInstanceOfTime(int hour, int minute) {
    final tz.TZDateTime now = tz.TZDateTime.now(tz.local);
    tz.TZDateTime scheduled =
        tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  tz.TZDateTime _nextWeekday(int weekday, int hour, int minute) {
    tz.TZDateTime scheduled = _nextInstanceOfTime(hour, minute);
    while (scheduled.weekday != weekday) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  // ---------------------------------------------------------------------------
  // Spike / dev test methods (used by the reliability test harness)
  // ---------------------------------------------------------------------------
  Future<void> scheduleDaily({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
  }) async {
    await _zoned(
      id: id,
      title: title,
      body: body,
      when: _nextInstanceOfTime(hour, minute),
      match: DateTimeComponents.time,
      payload: 'daily:$id',
    );
    await EventLog.append('scheduled DAILY id=$id');
  }

  Future<void> scheduleWeekly({
    required int id,
    required String title,
    required String body,
    required int weekday,
    required int hour,
    required int minute,
  }) async {
    await _zoned(
      id: id,
      title: title,
      body: body,
      when: _nextWeekday(weekday, hour, minute),
      match: DateTimeComponents.dayOfWeekAndTime,
      payload: 'weekly:$id',
    );
    await EventLog.append('scheduled WEEKLY id=$id weekday=$weekday');
  }

  Future<void> scheduleEveryXDays({
    required int id,
    required String title,
    required String body,
    required int days,
    required int hour,
    required int minute,
  }) async {
    await _zoned(
      id: id,
      title: title,
      body: body,
      when: _nextInstanceOfTime(hour, minute),
      match: null,
      payload: 'everyx:$days:$id',
    );
    await EventLog.append('scheduled EVERY $days DAYS id=$id');
  }

  Future<void> scheduleOneShot({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    String? payload,
  }) async {
    await _zoned(
      id: id,
      title: title,
      body: body,
      when: tz.TZDateTime.from(when, tz.local),
      match: null,
      payload: payload ?? 'oneshot:$id',
    );
    await EventLog.append('scheduled ONE-SHOT id=$id at ${when.toIso8601String()}');
  }

  Future<void> showNow({
    required int id,
    required String title,
    required String body,
  }) async {
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: _doseDetails(),
      payload: 'now:$id',
    );
    await EventLog.append('SHOW NOW id=$id');
  }

  Future<List<PendingNotificationRequest>> pending() =>
      _plugin.pendingNotificationRequests();

  Future<void> cancelAll() async {
    await _plugin.cancelAll();
    await EventLog.append('cancelled ALL');
  }
}
