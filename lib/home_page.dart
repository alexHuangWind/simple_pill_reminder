import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';

import 'event_log.dart';
import 'notification_service.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final NotificationService _svc = NotificationService.instance;

  bool _notifEnabled = false;
  bool _exactAllowed = false;
  List<PendingNotificationRequest> _pending = <PendingNotificationRequest>[];
  List<String> _log = <String>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Mirrors the real app: re-check permissions and refresh on resume.
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    final bool notif = await _svc.notificationsEnabled();
    final bool exact = await _svc.exactAlarmsAllowed();
    final List<PendingNotificationRequest> pending = await _svc.pending();
    final List<String> log = await EventLog.read();
    if (!mounted) return;
    setState(() {
      _notifEnabled = notif;
      _exactAllowed = exact;
      _pending = pending;
      _log = log;
    });
  }

  Future<void> _toast(String msg) async {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  Future<TimeOfDay?> _pickTime() {
    final DateTime soon = DateTime.now().add(const Duration(minutes: 2));
    return showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: soon.hour, minute: soon.minute),
      helpText: 'Pick a time (try now + 2 min)',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reliability Spike'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Refresh',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          _permissionCard(),
          const SizedBox(height: 16),
          _section('Quick tests (kill the app right after, then wait)'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              _btn('Show now', () async {
                await _svc.showNow(
                    id: 1, title: 'Vitamin C', body: '1 pill — now');
                await _afterAction('Shown now');
              }),
              _btn('Fire in +1 min', () async {
                await _svc.scheduleOneShot(
                  id: 11,
                  title: 'Vitamin C',
                  body: '1 pill — +1 min test',
                  when: DateTime.now().add(const Duration(minutes: 1)),
                );
                await _afterAction('Scheduled +1 min (id 11)');
              }),
              _btn('Fire in +2 min', () async {
                await _svc.scheduleOneShot(
                  id: 12,
                  title: 'Vitamin C',
                  body: '1 pill — +2 min test',
                  when: DateTime.now().add(const Duration(minutes: 2)),
                );
                await _afterAction('Scheduled +2 min (id 12)');
              }),
            ],
          ),
          const SizedBox(height: 16),
          _section('Recurring tests'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              _btn('Daily at…', () async {
                final TimeOfDay? t = await _pickTime();
                if (t == null) return;
                final String label =
                    '${t.hour.toString().padLeft(2, '0')}:'
                    '${t.minute.toString().padLeft(2, '0')}';
                await _svc.scheduleDaily(
                  id: 100,
                  title: 'Daily dose',
                  body: 'Repeats every day',
                  hour: t.hour,
                  minute: t.minute,
                );
                await _afterAction('Daily set $label (id 100)');
              }),
              _btn('Weekly (today) at…', () async {
                final TimeOfDay? t = await _pickTime();
                if (t == null) return;
                final String label =
                    '${t.hour.toString().padLeft(2, '0')}:'
                    '${t.minute.toString().padLeft(2, '0')}';
                await _svc.scheduleWeekly(
                  id: 200,
                  title: 'Weekly dose',
                  body: 'Repeats weekly',
                  weekday: DateTime.now().weekday,
                  hour: t.hour,
                  minute: t.minute,
                );
                await _afterAction('Weekly set $label (id 200)');
              }),
              _btn('Every 2 days at…', () async {
                final TimeOfDay? t = await _pickTime();
                if (t == null) return;
                await _svc.scheduleEveryXDays(
                  id: 300,
                  title: 'Interval dose',
                  body: 'Every 2 days',
                  days: 2,
                  hour: t.hour,
                  minute: t.minute,
                );
                await _afterAction('Every-2-days set (id 300)');
              }),
            ],
          ),
          const SizedBox(height: 16),
          _pendingCard(),
          const SizedBox(height: 16),
          _logCard(),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Future<void> _afterAction(String msg) async {
    await _toast(msg);
    await _refresh();
  }

  Widget _permissionCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text('Permissions & environment',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 8),
            _statusRow('Notifications', _notifEnabled),
            _statusRow('Exact alarms', _exactAllowed),
            Text('Timezone: ${_svc.timeZoneName}'),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                FilledButton(
                  onPressed: () async {
                    final Map<String, bool> r = await _svc.requestPermissions();
                    await _afterAction('Permissions: $r');
                  },
                  child: const Text('Request permissions'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () => openAppSettings(),
                  child: const Text('Open settings'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusRow(String label, bool ok) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: <Widget>[
          Icon(ok ? Icons.check_circle : Icons.error,
              color: ok ? Colors.green : Colors.red, size: 20),
          const SizedBox(width: 8),
          Text('$label: ${ok ? "OK" : "BLOCKED"}'),
        ],
      ),
    );
  }

  Widget _pendingCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text('Pending (${_pending.length})',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 16)),
                TextButton(
                  onPressed: () async {
                    await _svc.cancelAll();
                    await _afterAction('Cancelled all');
                  },
                  child: const Text('Cancel all'),
                ),
              ],
            ),
            if (_pending.isEmpty)
              const Text('None scheduled.')
            else
              ..._pending.map(
                (PendingNotificationRequest p) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                      'id=${p.id}  ${p.title ?? ""}  [${p.payload ?? ""}]'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _logCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                const Text('Event log',
                    style: TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 16)),
                TextButton(
                  onPressed: () async {
                    await EventLog.clear();
                    await _afterAction('Log cleared');
                  },
                  child: const Text('Clear'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (_log.isEmpty)
              const Text('No events yet.')
            else
              ..._log.take(60).map(
                    (String e) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 1),
                      child: Text(e,
                          style: const TextStyle(
                              fontSize: 12, fontFamily: 'monospace')),
                    ),
                  ),
          ],
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(title,
            style:
                const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      );

  Widget _btn(String label, Future<void> Function() onTap) =>
      FilledButton.tonal(onPressed: onTap, child: Text(label));
}
