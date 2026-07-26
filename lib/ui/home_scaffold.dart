import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../notification_service.dart';
import 'history_page.dart';
import 'medications_page.dart';
import 'settings_page.dart';
import 'today_page.dart';

class HomeScaffold extends ConsumerStatefulWidget {
  const HomeScaffold({super.key});

  @override
  ConsumerState<HomeScaffold> createState() => _HomeScaffoldState();
}

class _HomeScaffoldState extends ConsumerState<HomeScaffold>
    with WidgetsBindingObserver {
  int _index = 0;
  bool _notifEnabled = true;

  static const List<String> _titles = <String>['Today', 'Medications', 'History'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkNotif();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkNotif();
  }

  Future<void> _checkNotif() async {
    final bool n = await NotificationService.instance.notificationsEnabled();
    if (mounted) setState(() => _notifEnabled = n);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_index]),
        actions: <Widget>[
          if (!_notifEnabled)
            IconButton(
              tooltip: 'Notifications are off',
              icon: const Icon(Icons.notification_important, color: Colors.red),
              onPressed: _showNotifDialog,
            ),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(
                    builder: (_) => const SettingsPage()))
                .then((_) => _checkNotif()),
          ),
        ],
      ),
      body: IndexedStack(
        index: _index,
        children: const <Widget>[
          TodayPage(),
          MedicationsPage(),
          HistoryPage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (int i) => setState(() => _index = i),
        destinations: const <NavigationDestination>[
          NavigationDestination(
              icon: Icon(Icons.today_outlined),
              selectedIcon: Icon(Icons.today),
              label: 'Today'),
          NavigationDestination(
              icon: Icon(Icons.medication_outlined),
              selectedIcon: Icon(Icons.medication),
              label: 'Meds'),
          NavigationDestination(
              icon: Icon(Icons.history_outlined),
              selectedIcon: Icon(Icons.history),
              label: 'History'),
        ],
      ),
    );
  }

  Future<void> _showNotifDialog() async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Notifications are off'),
        content: const Text(
          'Without notification permission this app cannot remind you to take '
          'your medication on time.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await NotificationService.instance.requestPermissions();
              await _checkNotif();
            },
            child: const Text('Turn on notifications'),
          ),
        ],
      ),
    );
  }
}
