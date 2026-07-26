import 'package:shared_preferences/shared_preferences.dart';

/// A captured notification action (Taken / Later / Skip).
class PendingAction {
  const PendingAction({
    required this.medId,
    required this.scheduledFor,
    required this.status,
  });
  final int medId;
  final DateTime scheduledFor;
  final String status; // 'taken' | 'later' | 'skip'
}

/// A SharedPreferences-backed queue for notification action taps. The
/// background isolate (app killed) can append here without touching Drift;
/// the queue is drained into the database on next app start/resume.
class PendingActions {
  static const String _key = 'pending_dose_actions';

  static Future<void> enqueue({
    required int medId,
    required DateTime scheduledFor,
    required String status,
  }) async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    await p.reload();
    final List<String> list = p.getStringList(_key) ?? <String>[];
    list.add('$medId|${scheduledFor.toIso8601String()}|$status');
    await p.setStringList(_key, list);
  }

  static Future<List<PendingAction>> drain() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    await p.reload();
    final List<String> list = p.getStringList(_key) ?? <String>[];
    await p.remove(_key);
    return list.map((String e) {
      final List<String> parts = e.split('|');
      return PendingAction(
        medId: int.parse(parts[0]),
        scheduledFor: DateTime.parse(parts[1]),
        status: parts[2],
      );
    }).toList();
  }
}
