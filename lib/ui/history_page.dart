import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../data/providers.dart';

class HistoryPage extends ConsumerWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<DoseLog>> logsAsync = ref.watch(historyProvider);
    final List<Medication> meds =
        ref.watch(activeMedicationsProvider).value ?? <Medication>[];
    final Map<int, String> names = <int, String>{
      for (final Medication m in meds) m.id: m.name,
    };

    return logsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (Object e, _) => Center(child: Text('Error: $e')),
      data: (List<DoseLog> logs) {
        if (logs.isEmpty) {
          return const Center(child: Text('No history yet.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 32),
          itemCount: logs.length,
          itemBuilder: (BuildContext context, int i) {
            final DoseLog l = logs[i];
            final String name =
                names[l.medicationId] ?? 'Medication #${l.medicationId}';
            return ListTile(
              leading: _statusIcon(l.status),
              title: Text(name),
              subtitle: Text(_fmtDateTime(l.scheduledFor)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(_statusLabel(l.status)),
                  const SizedBox(width: 6),
                  const Icon(Icons.edit_outlined, size: 16, color: Colors.grey),
                ],
              ),
              onTap: () => _showEdit(context, ref, l, name),
            );
          },
        );
      },
    );
  }

  /// Back-record / correct a past dose: change its outcome to Taken or Skipped.
  void _showEdit(
      BuildContext context, WidgetRef ref, DoseLog log, String name) {
    showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              title: Text(name,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${_fmtDateTime(log.scheduledFor)} · '
                  '${_statusLabel(log.status)}'),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.check_circle, color: Colors.green),
              title: const Text('Mark as taken'),
              enabled: log.status != DoseStatus.taken,
              onTap: () {
                Navigator.pop(ctx);
                _setStatus(ref, log, DoseStatus.taken);
              },
            ),
            ListTile(
              leading: const Icon(Icons.block, color: Colors.grey),
              title: const Text('Mark as skipped'),
              enabled: log.status != DoseStatus.skipped,
              onTap: () {
                Navigator.pop(ctx);
                _setStatus(ref, log, DoseStatus.skipped);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _setStatus(
      WidgetRef ref, DoseLog log, DoseStatus status) async {
    await ref.read(dbProvider).upsertDoseLog(
          medicationId: log.medicationId,
          scheduledFor: log.scheduledFor,
          status: status,
        );
  }

  Icon _statusIcon(DoseStatus s) {
    switch (s) {
      case DoseStatus.taken:
        return const Icon(Icons.check_circle, color: Colors.green);
      case DoseStatus.skipped:
        return const Icon(Icons.block, color: Colors.grey);
      case DoseStatus.later:
        return const Icon(Icons.snooze, color: Colors.orange);
      case DoseStatus.missed:
        return const Icon(Icons.error_outline, color: Colors.red);
    }
  }

  String _statusLabel(DoseStatus s) {
    switch (s) {
      case DoseStatus.taken:
        return 'Taken';
      case DoseStatus.skipped:
        return 'Skipped';
      case DoseStatus.later:
        return 'Snoozed';
      case DoseStatus.missed:
        return 'Missed';
    }
  }

  String _fmtDateTime(DateTime t) {
    final String d =
        '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
    final String hm =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    return '$d  $hm';
  }
}
