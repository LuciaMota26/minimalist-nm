import 'package:flutter/material.dart';

import 'data/body_store.dart';
import 'data/day_key.dart';
import 'data/events.dart';
import 'onyx.dart';
import 'target_settings.dart';
import 'water_section.dart';
import 'reminder_settings.dart';

enum BodyForm { profile, weight, tape }

String _number(double? v) =>
    v == null ? '' : v.toString().replaceFirst(RegExp(r'\.0$'), '');
String _label(Enum e) => e.name[0].toUpperCase() + e.name.substring(1);

class BodySection extends StatelessWidget {
  const BodySection({
    super.key,
    required this.store,
    required this.today,
    required this.settings,
    required this.changed,
  });
  final BodyStore store;
  final DayKey today;
  final bool settings;
  final VoidCallback changed;

  Future<void> _open(
    BuildContext context,
    BodyForm kind, {
    DayKey? date,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Onyx.surface,
      builder: (_) =>
          _Editor(store: store, today: today, kind: kind, date: date),
    );
    changed();
  }

  @override
  Widget build(BuildContext context) {
    final history = store.history;
    final p = history.profileOn(today);
    if (settings) {
      return Column(
        spacing: 10,
        children: [
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.all(16),
              leading: const Icon(Icons.tune, color: Onyx.lime),
              title: const Text('Profile & goals'),
              subtitle: Text(
                p == null
                    ? 'Set up your profile'
                    : '${p.goal.label} · ${_label(p.activity)} activity',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(context, BodyForm.profile),
            ),
          ),
          WaterSetting(store: store.water, changed: changed),
          TargetSettings(store: store, today: today, changed: changed),
          ReminderSettings(store.reminders),
        ],
      );
    }
    return Column(
      children: [
        _History(
          tape: false,
          history: history,
          target: p?.targetKg,
          open: (date) => _open(context, BodyForm.weight, date: date),
        ),
        const SizedBox(height: 16),
        _History(
          tape: true,
          history: history,
          target: p?.targetFat,
          open: (date) => _open(context, BodyForm.tape, date: date),
        ),
      ],
    );
  }
}

String _fat(BodyHistory h, DayKey day) {
  final estimate = h.estimateOn(day);
  return estimate == null ? '—' : '${estimate.percent.toStringAsFixed(1)}%';
}

class _History extends StatefulWidget {
  const _History({
    required this.tape,
    required this.history,
    required this.target,
    required this.open,
  });
  final bool tape;
  final BodyHistory history;
  final double? target;
  final ValueChanged<DayKey?> open;
  @override
  State<_History> createState() => _HistoryState();
}

class _HistoryState extends State<_History> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final tape = widget.tape;
    final h = widget.history;
    final days = (tape ? h.measurements.keys : h.weights.keys).toList()
      ..sort((a, b) => b.compareTo(a));
    final theme = Theme.of(context).textTheme;
    final unit = tape ? '%' : 'kg';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tape ? 'Body measurements' : 'Weight',
                    style: theme.titleMedium,
                  ),
                ),
                IconButton.filledTonal(
                  style: IconButton.styleFrom(
                    backgroundColor: Onyx.input,
                    foregroundColor: Onyx.lime,
                  ),
                  tooltip: tape ? 'Add measurements' : 'Log weight',
                  onPressed: () => widget.open(null),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            if (tape && days.isNotEmpty) ...[
              Text(_fat(h, days.first), style: theme.headlineLarge),
              Text(
                h.estimateOn(days.first) != null
                    ? 'Estimated body fat'
                    : h.forMeasurement(days.first) == null
                    ? 'Set up your profile to estimate body fat'
                    : 'Check your measurements to estimate body fat',
                style: theme.bodySmall,
              ),
            ],
            if (!tape && days.isNotEmpty)
              Text(
                '${_number(h.weights[days.first]!.kg)} kg',
                style: theme.headlineLarge,
              ),
            if (widget.target != null)
              Text(
                '${tape ? "Body fat target" : "Target"} · ${_number(widget.target)} $unit',
                style: theme.bodySmall,
              ),
            if (days.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  tape ? 'No measurements yet' : 'No weight entries yet',
                  style: theme.bodySmall,
                ),
              ),
            for (final day in days.take(expanded ? days.length : 3))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(day.toString(), style: theme.bodyMedium),
                subtitle: tape
                    ? Text(
                        _details(h.measurements[day]!),
                        style: theme.bodySmall,
                      )
                    : null,
                trailing: tape
                    ? Text(_fat(h, day))
                    : Text('${_number(h.weights[day]!.kg)} kg'),
                onTap: () => widget.open(day),
              ),
            if (days.length > 3)
              TextButton(
                onPressed: () => setState(() => expanded = !expanded),
                child: Text(expanded ? 'Show less' : 'View all entries'),
              ),
          ],
        ),
      ),
    );
  }

  String _details(Measurements m) =>
      'Neck ${_number(m.neckCm)} · Waist ${_number(m.waistCm)}${m.hipsCm == null ? "" : " · Hips ${_number(m.hipsCm)}"} cm';
}

class _Editor extends StatefulWidget {
  const _Editor({
    required this.store,
    required this.today,
    required this.kind,
    this.date,
  });
  final BodyStore store;
  final DayKey today;
  final DayKey? date;
  final BodyForm kind;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  final form = GlobalKey<FormState>();
  final inputs = <String, TextEditingController>{};
  late final h = widget.store.history;
  late final profile = h.profileOn(widget.today);
  late DayKey day = widget.date ?? widget.today;
  late DayKey? birth = profile?.birth;
  late Sex? sex = profile?.sex;
  late ActivityLevel? activity = profile?.activity;
  late Goal? goal = profile?.goal;
  bool saving = false;
  String? error;
  bool get isProfile => widget.kind == BodyForm.profile;
  bool get isWeight => widget.kind == BodyForm.weight;
  @override
  void dispose() {
    for (final c in inputs.values) {
      c.dispose();
    }
    super.dispose();
  }

  double? read(String key) =>
      double.tryParse(inputs[key]!.text.trim().replaceAll(',', '.'));
  Widget number(
    String label,
    double? initial, {
    bool optional = false,
    bool percent = false,
  }) {
    final controller = inputs.putIfAbsent(
      label,
      () => TextEditingController(text: _number(initial)),
    );
    return TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        hintText: optional ? 'Optional' : null,
        border: const OutlineInputBorder(),
      ),
      validator: (s) {
        if (optional && s!.trim().isEmpty) return null;
        final value = read(label);
        if (value == null ||
            !value.isFinite ||
            value <= 0 ||
            value >= 1000000000 ||
            !RegExp(r'^\d+([.,]\d+)?$').hasMatch(s!.trim())) {
          return 'Enter a positive number';
        }
        if (percent && value >= 100) return 'Enter a percentage below 100';
        return null;
      },
    );
  }

  Widget dropdown<T extends Enum>(
    String title,
    T? current,
    List<T> choices,
    ValueChanged<T?> update,
  ) => DropdownButtonFormField<T>(
    initialValue: current,
    decoration: InputDecoration(
      labelText: title,
      border: const OutlineInputBorder(),
    ),
    items: [
      for (final v in choices)
        DropdownMenuItem(
          value: v,
          child: Text(v is Goal ? v.label : _label(v)),
        ),
    ],
    onChanged: update,
    validator: (v) => v == null ? 'Choose an option' : null,
  );
  Future<void> pick() async {
    final last = isProfile ? widget.today.shift(-1) : widget.today;
    final chosen = await showDatePicker(
      context: context,
      initialDate: DateTime.parse((isProfile ? birth ?? last : day).toString()),
      firstDate: DateTime(1900),
      lastDate: DateTime.parse(last.toString()),
      initialDatePickerMode: isProfile
          ? DatePickerMode.year
          : DatePickerMode.day,
    );
    if (!mounted || chosen == null) return;
    setState(() {
      if (isProfile) {
        birth = DayKey.at(chosen);
      } else {
        day = DayKey.at(chosen);
        final original = h.measurements[day];
        if (isWeight) {
          inputs['Weight (kg)']?.text = _number(h.weights[day]?.kg);
        } else {
          inputs['Neck (cm)']?.text = _number(original?.neckCm);
          inputs['Waist (cm)']?.text = _number(original?.waistCm);
          inputs['Hips (cm)']?.text = _number(original?.hipsCm);
          inputs['Height (cm)']?.text = _number(
            original?.heightCm ??
                h.profileOn(day)?.heightCm ??
                profile?.heightCm,
          );
        }
      }
      error = null;
    });
  }

  Future<bool> confirm() => showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Replace entry?'),
      content: Text(
        'A record already exists for $day. Replace it with these values?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Replace'),
        ),
      ],
    ),
  ).then((v) => v ?? false);

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    if (isProfile && birth == null) {
      setState(() => error = 'Select your date of birth');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      if (isProfile) {
        await widget.store.saveProfile(
          widget.today,
          Profile(
            birth: birth!,
            heightCm: read('Height (cm)')!,
            sex: sex!,
            goal: goal!,
            activity: activity!,
            targetKg: read('Target weight (kg)'),
            targetFat: read('Target body fat (%)'),
          ),
        );
      } else {
        final entry = isWeight
            ? Weight(day, read('Weight (kg)')!)
            : Measurements(
                day,
                neckCm: read('Neck (cm)')!,
                waistCm: read('Waist (cm)')!,
                heightCm: read('Height (cm)')!,
                hipsCm: read('Hips (cm)'),
              );
        try {
          await widget.store.saveEntry(entry, today: widget.today);
        } on DuplicateEntry {
          if (!mounted || !await confirm()) return;
          await widget.store.saveEntry(
            entry,
            today: widget.today,
            replace: true,
          );
        }
      }
      if (mounted) Navigator.pop(context);
    } on ArgumentError {
      if (mounted) {
        setState(
          () => error = 'Check your measurements and units. These values cannot produce a valid estimate.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Could not save. Check your connection and retry.',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = h.measurements[day];
    final date = isProfile ? birth : day;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          22,
          0,
          22,
          22 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: AbsorbPointer(
          absorbing: saving,
          child: Form(
            key: form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        isProfile
                            ? 'Profile & goals'
                            : isWeight
                            ? 'Log weight'
                            : 'Measurements',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  onTap: pick,
                  title: Text(isProfile ? 'Date of birth' : 'Date'),
                  subtitle: Text(date?.toString() ?? 'Select date'),
                  trailing: const Icon(Icons.calendar_today_outlined),
                ),
                if (isProfile) ...[
                  number('Height (cm)', profile?.heightCm),
                  dropdown('Sex', sex, Sex.values, (v) => sex = v),
                  dropdown(
                    'Activity level',
                    activity,
                    ActivityLevel.values,
                    (v) => activity = v,
                  ),
                  dropdown('Fitness goal', goal, Goal.values, (v) => goal = v),
                  number(
                    'Target weight (kg)',
                    profile?.targetKg,
                    optional: true,
                  ),
                  number(
                    'Target body fat (%)',
                    profile?.targetFat,
                    optional: true,
                    percent: true,
                  ),
                ] else if (isWeight)
                  number('Weight (kg)', h.weights[day]?.kg)
                else ...[
                  number(
                    'Height (cm)',
                    m?.heightCm ??
                        h.profileOn(day)?.heightCm ??
                        profile?.heightCm,
                  ),
                  Text(
                    'Measure just above the Adam’s apple, just below the last rib and around the widest part of the hips (female equation only).',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  number('Neck (cm)', m?.neckCm),
                  number('Waist (cm)', m?.waistCm),
                  number(
                    'Hips (cm)',
                    m?.hipsCm,
                    optional: (h.profileOn(day) ?? profile)?.sex != Sex.female,
                  ),
                ],
                if (error != null)
                  Text(error!, style: const TextStyle(color: Onyx.missed)),
                FilledButton(
                  onPressed: save,
                  child: Text(saving ? 'Saving…' : 'Save'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
