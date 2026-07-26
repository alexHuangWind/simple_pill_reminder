import 'package:flutter/material.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_sync.dart';
import '../data/database.dart';
import '../data/providers.dart';
import '../data/schedule.dart';

class AddEditPage extends ConsumerStatefulWidget {
  const AddEditPage({super.key, this.med});
  final Medication? med;

  @override
  ConsumerState<AddEditPage> createState() => _AddEditPageState();
}

class _AddEditPageState extends ConsumerState<AddEditPage> {
  final TextEditingController _doseController = TextEditingController();
  TextEditingController? _nameController;

  ReminderType _type = ReminderType.everyDay;
  final Set<int> _days = <int>{};
  List<TimeOfDay> _times = <TimeOfDay>[const TimeOfDay(hour: 8, minute: 0)];

  bool get _isEdit => widget.med != null;

  @override
  void initState() {
    super.initState();
    final Medication? m = widget.med;
    if (m != null) {
      _doseController.text = m.dose ?? '';
      _type = m.reminderType;
      _days.addAll(parseDays(m.daysOfWeekCsv));
      _times = parseTimes(m.timesCsv)
          .map((DoseTime t) => TimeOfDay(hour: t.hour, minute: t.minute))
          .toList();
      if (_times.isEmpty) {
        _times = <TimeOfDay>[const TimeOfDay(hour: 8, minute: 0)];
      }
    } else {
      _days.add(DateTime.now().weekday);
    }
  }

  @override
  void dispose() {
    _doseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<String>> names = ref.watch(medNamesProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit reminder' : 'Add reminder'),
        actions: <Widget>[
          if (_isEdit)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
        children: <Widget>[
          _sectionTitle('Medicine'),
          Autocomplete<String>(
            initialValue: TextEditingValue(text: widget.med?.name ?? ''),
            optionsBuilder: (TextEditingValue v) {
              if (v.text.trim().isEmpty) return const Iterable<String>.empty();
              final List<String> all = names.value ?? <String>[];
              final String q = v.text.toLowerCase();
              return all
                  .where((String n) => n.toLowerCase().contains(q))
                  .take(8);
            },
            fieldViewBuilder: (BuildContext context,
                TextEditingController controller,
                FocusNode focusNode,
                VoidCallback onSubmit) {
              _nameController = controller;
              return TextField(
                controller: controller,
                focusNode: focusNode,
                decoration: const InputDecoration(
                  labelText: 'Medicine name',
                  hintText: 'e.g. Vitamin C',
                  border: OutlineInputBorder(),
                ),
              );
            },
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4, left: 4),
            child: Text(
              'Suggestions only speed up typing. Not medical advice.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _doseController,
            decoration: const InputDecoration(
              labelText: 'Dose (optional)',
              hintText: 'e.g. 1 pill, 5 mg',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          _sectionTitle('Reminder'),
          _timesEditor(),
          const SizedBox(height: 16),
          SegmentedButton<ReminderType>(
            segments: const <ButtonSegment<ReminderType>>[
              ButtonSegment<ReminderType>(
                  value: ReminderType.everyDay, label: Text('Every day')),
              ButtonSegment<ReminderType>(
                  value: ReminderType.specificDays, label: Text('Specific days')),
            ],
            selected: <ReminderType>{_type},
            onSelectionChanged: (Set<ReminderType> s) =>
                setState(() => _type = s.first),
          ),
          const SizedBox(height: 12),
          if (_type == ReminderType.specificDays) _weekdayChips(),
          const SizedBox(height: 24),
          Card(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(_summary(),
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _save,
        icon: const Icon(Icons.check),
        label: const Text('Save reminder'),
      ),
    );
  }

  Widget _sectionTitle(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      );

  Widget _timesEditor() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            ..._times.asMap().entries.map((MapEntry<int, TimeOfDay> e) {
              return InputChip(
                label: Text(e.value.format(context)),
                onDeleted: _times.length > 1
                    ? () => setState(() => _times.removeAt(e.key))
                    : null,
                onPressed: () async {
                  final TimeOfDay? picked = await showTimePicker(
                      context: context, initialTime: e.value);
                  if (picked != null) {
                    setState(() => _times[e.key] = picked);
                  }
                },
              );
            }),
            ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: const Text('Add time'),
              onPressed: () async {
                final TimeOfDay? picked = await showTimePicker(
                    context: context,
                    initialTime: const TimeOfDay(hour: 20, minute: 0));
                if (picked != null) setState(() => _times.add(picked));
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _weekdayChips() {
    const List<String> labels = <String>[
      'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun',
    ];
    return Wrap(
      spacing: 6,
      children: List<Widget>.generate(7, (int i) {
        final int weekday = i + 1;
        return FilterChip(
          label: Text(labels[i]),
          selected: _days.contains(weekday),
          onSelected: (bool sel) => setState(() {
            if (sel) {
              _days.add(weekday);
            } else {
              _days.remove(weekday);
            }
          }),
        );
      }),
    );
  }

  String _summary() {
    final String name = (_nameController?.text.trim().isNotEmpty ?? false)
        ? _nameController!.text.trim()
        : (widget.med?.name ?? 'Medicine');
    final String dose =
        _doseController.text.trim().isEmpty ? '' : ' · ${_doseController.text.trim()}';
    final String times = _times
        .map((TimeOfDay t) => t.format(context))
        .join(', ');
    String repeat;
    switch (_type) {
      case ReminderType.everyDay:
        repeat = 'every day';
      case ReminderType.specificDays:
        repeat = _days.isEmpty ? 'no days selected' : 'on selected days';
    }
    return '$name$dose · $times · $repeat';
  }

  Future<void> _save() async {
    final String name = _nameController?.text.trim() ?? '';
    if (name.isEmpty) {
      _toast('Please enter a medicine name');
      return;
    }
    if (_times.isEmpty) {
      _toast('Add at least one time');
      return;
    }
    if (_type == ReminderType.specificDays && _days.isEmpty) {
      _toast('Pick at least one weekday');
      return;
    }

    final String timesCsv = formatTimes(
      _times.map((TimeOfDay t) => DoseTime(t.hour, t.minute)).toList(),
    );
    final String? dose =
        _doseController.text.trim().isEmpty ? null : _doseController.text.trim();
    final String daysCsv =
        _type == ReminderType.specificDays ? formatDays(_days) : '';

    final AppDatabase db = ref.read(dbProvider);
    if (_isEdit) {
      await db.updateMedication(
        widget.med!.copyWith(
          name: name,
          dose: Value(dose),
          reminderType: _type,
          daysOfWeekCsv: daysCsv,
          timesCsv: timesCsv,
        ),
      );
    } else {
      await db.insertMedication(
        MedicationsCompanion.insert(
          name: name,
          reminderType: _type,
          timesCsv: timesCsv,
          dose: Value(dose),
          daysOfWeekCsv: Value(daysCsv),
        ),
      );
    }
    await AppSync.resync(db);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final AppDatabase db = ref.read(dbProvider);
    await db.deleteMedication(widget.med!.id);
    await AppSync.resync(db);
    if (mounted) Navigator.of(context).pop();
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}
