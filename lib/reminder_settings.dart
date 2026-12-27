import 'package:flutter/material.dart';

import 'data/reminders.dart';

class ReminderSettings extends StatelessWidget {
  const ReminderSettings(this.reminders, {super.key});
  final Reminders reminders;

  Future<void> pick(BuildContext context, LogSlot slot) async {
    final minutes = reminders.times[slot]!;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
      helpText: slot.label,
    );
    if (time != null) {
      await reminders.configure(slot, minute: time.hour * 60 + time.minute);
    }
  }

  Future<void> editWater(BuildContext context) async {
    var draft = reminders.water;
    final saved = await showDialog<WaterSchedule>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Water reminders'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Every two hours, even after reaching your water goal.',
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('First reminder'),
                trailing: Text(label(draft.start)),
                onTap: () async {
                  final time = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(
                      hour: draft.start ~/ 60,
                      minute: draft.start % 60,
                    ),
                    helpText: 'First reminder',
                  );
                  if (context.mounted && time != null) {
                    update(
                      () => draft = draft.startingAt(
                        time.hour * 60 + time.minute,
                      ),
                    );
                  }
                },
              ),
              DropdownButtonFormField<int>(
                key: ValueKey((draft.start, draft.end)),
                initialValue: draft.end,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Last reminder'),
                items: [
                  for (var m = draft.start; m < 1440; m += 120)
                    DropdownMenuItem(value: m, child: Text(label(m))),
                ],
                onChanged: (m) {
                  if (m != null) {
                    update(
                      () => draft = WaterSchedule(
                        start: draft.start,
                        end: m,
                        enabled: draft.enabled,
                      ),
                    );
                  }
                },
              ),
              const SizedBox(height: 12),
              Text('${draft.times.length} per day'),
              TextButton(
                onPressed: () =>
                    update(() => draft = WaterSchedule(enabled: draft.enabled)),
                child: const Text('Reset to 06:00 – 22:00'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, draft),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved != null) await reminders.configureWater(saved);
  }

  String label(int m) =>
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: reminders,
    builder: (context, _) {
      if (reminders.failed) {
        return Card(
          child: ListTile(
            title: const Text('Reminders unavailable · Retry'),
            onTap: reminders.refresh,
          ),
        );
      }
      if (reminders.times.isEmpty) return const SizedBox.shrink();
      return Card(
        child: Column(
          children: [
            const ListTile(
              title: Text('Daily reminders'),
              subtitle: Text('Weight and meal reminders skip logged entries.'),
            ),
            if (!reminders.started || !reminders.allowed)
              TextButton(
                onPressed: reminders.activate,
                child: Text(
                  reminders.started
                      ? 'Open notification settings'
                      : 'Enable reminders',
                ),
              ),
            for (final slot in LogSlot.values)
              ListTile(
                title: Text(slot.label),
                subtitle: Text(label(reminders.times[slot]!)),
                onTap: () => pick(context, slot),
                trailing: Switch(
                  value: reminders.enabled[slot]!,
                  onChanged: (v) => reminders.configure(slot, active: v),
                ),
              ),
            const Divider(),
            ListTile(
              title: const Text('Water'),
              subtitle: Text(
                '${label(reminders.water.start)} – ${label(reminders.water.end)} · Every 2 hours',
              ),
              onTap: () => editWater(context),
              trailing: Switch(
                value: reminders.water.enabled,
                onChanged: (enabled) => reminders.configureWater(
                  WaterSchedule(
                    start: reminders.water.start,
                    end: reminders.water.end,
                    enabled: enabled,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
