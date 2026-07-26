import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../data/providers.dart';
import '../data/schedule.dart';
import 'add_edit_page.dart';

class MedicationsPage extends ConsumerWidget {
  const MedicationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Medication>> medsAsync =
        ref.watch(activeMedicationsProvider);
    return Scaffold(
      body: medsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object e, _) => Center(child: Text('Error: $e')),
        data: (List<Medication> meds) {
          if (meds.isEmpty) {
            return const Center(child: Text('No medications yet.'));
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 96),
            itemCount: meds.length,
            itemBuilder: (BuildContext context, int i) {
              final Medication m = meds[i];
              final String times = parseTimes(m.timesCsv)
                  .map((DoseTime t) => t.hhmm)
                  .join(', ');
              return Card(
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.medication)),
                  title: Text(m.name),
                  subtitle: Text(<String?>[
                    m.dose,
                    humanRepeat(m),
                    times,
                  ].whereType<String>().where((String s) => s.isNotEmpty).join(' · ')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => AddEditPage(med: m)),
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const AddEditPage()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
    );
  }
}
