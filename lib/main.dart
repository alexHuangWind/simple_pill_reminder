import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_sync.dart';
import 'data/providers.dart';
import 'notification_service.dart';
import 'ui/home_scaffold.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.instance.init();
  runApp(const ProviderScope(child: PillApp()));
}

class PillApp extends ConsumerStatefulWidget {
  const PillApp({super.key});

  @override
  ConsumerState<PillApp> createState() => _PillAppState();
}

class _PillAppState extends ConsumerState<PillApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Drain notification taps captured while killed, then re-sync schedules.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppSync.bootstrap(ref.read(dbProvider));
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      AppSync.bootstrap(ref.read(dbProvider));
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Simple Pill Reminder',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF2BB673),
        useMaterial3: true,
      ),
      home: const HomeScaffold(),
    );
  }
}
