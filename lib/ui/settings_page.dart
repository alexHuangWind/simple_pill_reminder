import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../home_page.dart' as spike;
import '../notification_service.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _notif = true;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final bool n = await NotificationService.instance.notificationsEnabled();
    if (mounted) setState(() => _notif = n);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'No account · No subscription · Works offline',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          ListTile(
            leading: Icon(
              _notif ? Icons.notifications_active : Icons.notifications_off,
              color: _notif ? Colors.green : Colors.red,
            ),
            title: const Text('Notifications'),
            subtitle: Text(_notif ? 'Enabled' : 'Disabled — reminders cannot fire'),
            trailing: TextButton(
              onPressed: () async {
                await NotificationService.instance.requestPermissions();
                await _check();
              },
              child: const Text('Request'),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.battery_saver),
            title: const Text('Background reliability'),
            subtitle: const Text(
                'Turn off battery optimization so reminders keep working in '
                'the background and after a phone restart'),
            trailing: TextButton(
              onPressed: () => Permission.ignoreBatteryOptimizations.request(),
              child: const Text('Allow'),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.settings),
            title: const Text('Open system settings'),
            onTap: () => openAppSettings(),
          ),
          const Divider(),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'This app is a reminder and logbook only. It does not provide '
              'medical advice, dosing, or drug-interaction guidance. Always '
              'follow your doctor or pharmacist.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ),
          // Dev-only: the reliability test harness ships hidden in release.
          if (kDebugMode) ...<Widget>[
            const Divider(),
            ListTile(
              leading: const Icon(Icons.science_outlined),
              title: const Text('Reliability test harness (dev)'),
              subtitle: const Text('Notification kill/reboot/timezone testing'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const spike.HomePage()),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
