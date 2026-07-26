import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../data/providers.dart';
import '../data/schedule.dart';
import 'add_edit_page.dart';

/// One scheduled dose for today.
class _Dose {
  _Dose(this.med, this.at);
  final Medication med;
  final DateTime at;
}

class TodayPage extends ConsumerWidget {
  const TodayPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Medication>> medsAsync =
        ref.watch(activeMedicationsProvider);
    final AsyncValue<List<DoseLog>> logsAsync = ref.watch(todayLogsProvider);

    return medsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (Object e, _) => Center(child: Text('Error: $e')),
      data: (List<Medication> meds) {
        final DateTime now = DateTime.now();
        final DateTime today = DateTime(now.year, now.month, now.day);
        final List<_Dose> doses = <_Dose>[];
        for (final Medication m in meds) {
          for (final DateTime at in doseDateTimesOn(m, today)) {
            doses.add(_Dose(m, at));
          }
        }
        doses.sort((_Dose a, _Dose b) => a.at.compareTo(b.at));

        final List<DoseLog> logs = logsAsync.value ?? <DoseLog>[];
        DoseStatus? statusFor(_Dose d) {
          for (final DoseLog l in logs) {
            if (l.medicationId == d.med.id &&
                l.scheduledFor.isAtSameMomentAs(d.at)) {
              return l.status;
            }
          }
          return null;
        }

        if (meds.isEmpty) {
          return _EmptyState();
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: <Widget>[
            _StatusLine(doses: doses, statusFor: statusFor, now: now),
            const SizedBox(height: 8),
            if (doses.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('Nothing scheduled for today.')),
              )
            else
              ...doses.map((_Dose d) => _DoseCard(
                    dose: d,
                    status: statusFor(d),
                    onSet: (DoseStatus s) =>
                        _setStatus(ref, d, s),
                  )),
          ],
        );
      },
    );
  }

  Future<void> _setStatus(WidgetRef ref, _Dose d, DoseStatus s) async {
    final AppDatabase db = ref.read(dbProvider);
    await db.upsertDoseLog(
      medicationId: d.med.id,
      scheduledFor: d.at,
      status: s,
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({
    required this.doses,
    required this.statusFor,
    required this.now,
  });
  final List<_Dose> doses;
  final DoseStatus? Function(_Dose) statusFor;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final List<_Dose> pending = doses
        .where((_Dose d) =>
            statusFor(d) == null || statusFor(d) == DoseStatus.later)
        .toList();
    final int missed =
        doses.where((_Dose d) => statusFor(d) == DoseStatus.missed).length;
    String text;
    if (doses.isEmpty) {
      text = 'Nothing scheduled today';
    } else if (pending.isEmpty) {
      // Don't claim "all done" if some doses were missed — keep it honest.
      text = missed > 0 ? '$missed missed today' : 'All done for today 🎉';
    } else {
      final _Dose? next = pending
          .where((_Dose d) => d.at.isAfter(now))
          .fold<_Dose?>(null, (_Dose? acc, _Dose d) => acc ?? d);
      if (next != null) {
        text = 'Next: ${next.med.name} at ${_fmt(next.at)}';
      } else {
        text = '${pending.length} reminder(s) left today';
      }
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: <Widget>[
            const Icon(Icons.today),
            const SizedBox(width: 12),
            Expanded(
              child: Text(text,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }
}

class _DoseCard extends StatelessWidget {
  const _DoseCard({
    required this.dose,
    required this.status,
    required this.onSet,
  });
  final _Dose dose;
  final DoseStatus? status;
  final ValueChanged<DoseStatus> onSet;

  @override
  Widget build(BuildContext context) {
    final bool done = status == DoseStatus.taken ||
        status == DoseStatus.skipped;
    return Card(
      child: ListTile(
        leading: SizedBox(
          width: 52,
          child: Text(
            _fmt(dose.at),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        title: Text(dose.med.name),
        subtitle: Text(
          <String?>[
            dose.med.dose,
            _statusLabel(status),
          ].whereType<String>().where((String s) => s.isNotEmpty).join(' · '),
        ),
        trailing: done
            ? Icon(
                status == DoseStatus.taken ? Icons.check_circle : Icons.block,
                color: status == DoseStatus.taken ? Colors.green : Colors.grey,
              )
            : FilledButton(
                onPressed: () => onSet(DoseStatus.taken),
                child: const Text('Taken'),
              ),
        onTap: () => _showActions(context),
      ),
    );
  }

  void _showActions(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.check_circle, color: Colors.green),
              title: const Text('Taken'),
              onTap: () {
                Navigator.pop(ctx);
                onSet(DoseStatus.taken);
              },
            ),
            ListTile(
              leading: const Icon(Icons.block),
              title: const Text('Skip'),
              onTap: () {
                Navigator.pop(ctx);
                onSet(DoseStatus.skipped);
              },
            ),
          ],
        ),
      ),
    );
  }

  String? _statusLabel(DoseStatus? s) {
    switch (s) {
      case DoseStatus.taken:
        return 'Taken';
      case DoseStatus.skipped:
        return 'Skipped';
      case DoseStatus.later:
        return 'Snoozed';
      case DoseStatus.missed:
        return 'Missed';
      case null:
        return null;
    }
  }
}

class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.medication_outlined, size: 64),
            const SizedBox(height: 16),
            Text('No reminders yet',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text('Add your first medicine reminder.'),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                    builder: (_) => const AddEditPage()),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Add a reminder'),
            ),
          ],
        ),
      ),
    );
  }
}

String _fmt(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
