import 'package:shared_preferences/shared_preferences.dart';

/// A tiny on-device audit log, persisted in SharedPreferences so it survives
/// the app being killed. Critical for the reliability spike: every scheduling
/// action and every notification action-tap is recorded with a timestamp, and
/// action-taps are logged even when fired from the background isolate.
class EventLog {
  static const String _key = 'event_log';
  static const int _max = 300;

  static Future<void> append(String message) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await _appendWith(prefs, message);
  }

  /// Called from the background isolate (app may be terminated). Reload first
  /// because this isolate may hold a stale snapshot.
  static Future<void> appendFromBackground(String message) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    await _appendWith(prefs, '[bg] $message');
  }

  static Future<void> _appendWith(
    SharedPreferences prefs,
    String message,
  ) async {
    final List<String> list = prefs.getStringList(_key) ?? <String>[];
    list.add('${DateTime.now().toIso8601String()}  $message');
    if (list.length > _max) {
      list.removeRange(0, list.length - _max);
    }
    await prefs.setStringList(_key, list);
  }

  /// Most-recent-first.
  static Future<List<String>> read() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final List<String> list = prefs.getStringList(_key) ?? <String>[];
    return list.reversed.toList();
  }

  static Future<void> clear() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
