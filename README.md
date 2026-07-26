# Simple Pill Reminder

An offline, account-free, subscription-free medication reminder app built with Flutter.

Set your medicines and times; the app reminds you on schedule and keeps an honest log of what you took, skipped, or missed — no sign-up, no ads, no cloud, works fully offline.

> This app is a reminder and logbook only. It does **not** provide medical advice, dosing, or drug-interaction guidance. Always follow your doctor or pharmacist.

## Features
- **Reminders that fire on time** — notifications are derived from the local database, using exact alarms on Android and time-sensitive notifications on iOS.
- **Two repeat rules** — every day, or specific weekdays; with multiple times per day.
- **Actionable notifications** — mark a dose *Taken* or *Skipped* straight from the notification; the action is recorded even if the app was killed.
- **Honest history** — doses left unhandled past a grace window are auto-marked *Missed*, and you can back-record any past dose from the History screen.
- **Local medicine-name autocomplete** — from a bundled list, no network.
- **Fully offline & private** — no account, no subscription, no analytics, no backend.

## Tech stack
- Flutter / Dart (minSdk 26, iOS 14+)
- [drift](https://pub.dev/packages/drift) — local database (the single source of truth)
- [flutter_riverpod](https://pub.dev/packages/flutter_riverpod) — state management
- [flutter_local_notifications](https://pub.dev/packages/flutter_local_notifications) + [timezone](https://pub.dev/packages/timezone) — scheduling
- [permission_handler](https://pub.dev/packages/permission_handler) — notification / exact-alarm permissions

## Architecture
- **The database is the single source of truth.** Every notification is re-derived from the active medication list on app start / resume / data change / reboot / timezone change.
- **Schedule types avoid the iOS 64-notification cap:** every-day and specific-day reminders use system repeat rules (one slot each), and scheduling is globally capped at 60.
- **Android** uses `AndroidScheduleMode.alarmClock` + `USE_EXACT_ALARM` to fire through Doze.
- Notification actions are captured into a `SharedPreferences` queue (so they survive the app being killed) and drained into the database on next launch.

## Getting started
```bash
flutter pub get
flutter run
```

> On iOS, if CocoaPods throws an encoding error, prefix the command with `LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8`.

Run the tests with:
```bash
flutter test
```

## License
Released under the [MIT License](LICENSE).
