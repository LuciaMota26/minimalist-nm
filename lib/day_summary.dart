import 'package:flutter/material.dart';

import 'data/body_store.dart';
import 'data/day_result.dart';
import 'onyx.dart';

extension OutcomeStyle on Outcome {
  Color get color => switch (this) {
    Outcome.met => Onyx.met,
    Outcome.missed => Onyx.missed,
    Outcome.unknown => Onyx.unknown,
  };
}

class DaySummary extends StatelessWidget {
  const DaySummary({super.key, required this.data});
  final DayResult data;
  Widget status(Outcome outcome) => Text(
    outcome.label,
    style: TextStyle(
      color: outcome == Outcome.unknown ? Onyx.muted : outcome.color,
    ),
  );
  @override
  Widget build(BuildContext context) => Card(
    child: ExpansionTile(
      title: const Text('Daily goals'),
      subtitle: Text(data.day.toString()),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [status(data.overall), const Icon(Icons.expand_more)],
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        for (final m in Metric.values)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [Text(m.label), status(data.metrics[m]!)],
            ),
          ),
      ],
    ),
  );
}
