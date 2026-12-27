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
              subtitle: Text(
                'Skip a reminder when its entry is already logged.',
              ),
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
          ],
        ),
      );
    },
  );
}
