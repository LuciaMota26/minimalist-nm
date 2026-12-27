import 'package:flutter/material.dart';

import 'data/body_store.dart';
import 'data/day_key.dart';

class TargetSettings extends StatelessWidget {
  const TargetSettings({
    super.key,
    required this.store,
    required this.today,
    required this.changed,
  });
  final BodyStore store;
  final DayKey today;
  final VoidCallback changed;

  Future<void> edit(
    BuildContext context,
    Metric? metric, {
    bool exercise = false,
  }) async {
    final base = store.targetsOn(today);
    final current = exercise
        ? base.exercisePercent
        : metric == null
        ? base.share
        : base.manual[metric];
    final field = GlobalKey<FormState>();
    var input = current?.toString() ?? '';
    var saving = false, failed = false;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) {
          Future<void> save(bool reset) async {
            if (saving || (!reset && !field.currentState!.validate())) return;
            update(() => saving = true);
            final value = reset
                ? null
                : double.parse(input.replaceAll(',', '.'));
            final manual = Map.of(base.manual);
            if (metric != null) {
              if (value == null) {
                manual.remove(metric);
              } else {
                manual[metric] = value;
              }
            }
            try {
              if (exercise) {
                await store.saveExercisePercent(today, value);
              } else {
                await store.saveTargets(
                  today,
                  manual,
                  metric == null ? value : base.share,
                );
              }
              if (dialog.mounted) Navigator.pop(dialog, true);
            } catch (_) {
              if (context.mounted) {
                update(() {
                  saving = false;
                  failed = true;
                });
              }
            }
          }

          return PopScope(
            canPop: !saving,
            child: AlertDialog(
              scrollable: true,
              title: Text(
                exercise
                    ? 'Exercise adjustment'
                    : metric?.label ?? 'Plain water share',
              ),
              content: Form(
                key: field,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (exercise)
                      const Text(
                        'Set the share of extra active calories added to your daily budget. Automatic estimates use 25% for weight loss, 40% for maintenance and 50% for muscle gain. Enter 0 to disable the adjustment.',
                      )
                    else if (metric == null)
                      const Text(
                        'The adult reference includes food and other drinks. Enter the percentage you want to cover with plain water. A manual water goal takes priority.',
                      ),
                    TextFormField(
                      initialValue: input,
                      autofocus: true,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: metric?.unit ?? 'Share (%)',
                      ),
                      onChanged: (v) => input = v.trim(),
                      validator: (v) {
                        final n = double.tryParse(input.replaceAll(',', '.'));
                        if (exercise) {
                          return n != null && n.isFinite && n >= 0 && n <= 100
                              ? null
                              : 'Enter 0 to 100%';
                        }
                        if (n == null || !n.isFinite || n <= 0 || n >= 1e9) {
                          return 'Enter a positive amount';
                        }
                        if (metric == null && n > 100) return 'Maximum 100%';
                        return null;
                      },
                    ),
                    if (failed) const Text('Could not save. Try again.'),
                    if (current != null)
                      TextButton(
                        onPressed: saving ? null : () => save(true),
                        child: Text(
                          !exercise && metric == null
                              ? 'Clear share'
                              : 'Reset to automatic',
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(dialog),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: saving ? null : () => save(false),
                  child: const Text('Save'),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (saved == true) changed();
  }

  @override
  Widget build(BuildContext context) {
    final base = store.targetsOn(today);
    final rate = store.budgetOn(today, const []).percent;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            const ListTile(
              title: Text('Daily targets'),
              subtitle: Text('Base estimates exclude logged workouts.'),
            ),
            for (final m in Metric.values)
              ListTile(
                title: Text(m.label),
                subtitle: Text(
                  base.manual.containsKey(m)
                      ? 'Manual'
                      : base.values[m] != null
                      ? 'Automatic'
                      : 'Not set',
                ),
                trailing: Text(
                  base.values[m] == null
                      ? '—'
                      : '${base.values[m]!.round()} ${m.unit}',
                ),
                onTap: () => edit(context, m),
              ),
            if (base.conflict)
              const ListTile(
                subtitle: Text(
                  'Calories from macros differ from your calorie target. Your choices are unchanged.',
                ),
              ),
            if (!base.values.containsKey(Metric.kcal))
              const ListTile(
                subtitle: Text(
                  'Automatic calories need an adult profile and a weight entry in Progress.',
                ),
              ),
            ListTile(
              title: const Text('Exercise adjustment'),
              subtitle: Text(
                base.exercisePercent == null ? 'Automatic' : 'Manual',
              ),
              trailing: Text(
                rate == null
                    ? '—'
                    : '${rate.toString().replaceFirst(RegExp(r"\.0$"), "")}%',
              ),
              onTap: () => edit(context, null, exercise: true),
            ),
            ListTile(
              title: const Text('Plain water share'),
              subtitle: const Text('For automatic water targets'),
              trailing: Text(
                base.share == null ? 'Set share' : '${base.share}%',
              ),
              onTap: () => edit(context, null),
            ),
          ],
        ),
      ),
    );
  }
}
