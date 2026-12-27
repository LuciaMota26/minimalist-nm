import 'package:flutter/material.dart';

import 'data/body_store.dart';
import 'data/day_key.dart';
import 'data/day_result.dart';
import 'onyx.dart';

class DaySummary extends StatefulWidget {
  const DaySummary({super.key, required this.day, required this.source});
  final DayKey day;
  final ClosedDays source;
  @override
  State<DaySummary> createState() => _DaySummaryState();
}

class _DaySummaryState extends State<DaySummary> {
  late Future<DayResult> result = widget.source.read(widget.day);
  @override
  void didUpdateWidget(DaySummary old) {
    super.didUpdateWidget(old);
    if (old.day != widget.day || old.source != widget.source) {
      result = widget.source.read(widget.day);
    }
  }

  Widget status(Outcome outcome) => Text(
    outcome.label,
    style: TextStyle(
      color: switch (outcome) {
        Outcome.met => Onyx.met,
        Outcome.missed => Onyx.missed,
        Outcome.unknown => Onyx.muted,
      },
    ),
  );
  @override
  Widget build(BuildContext context) => FutureBuilder<DayResult>(
    future: result,
    builder: (context, state) {
      if (state.hasError) {
        return TextButton(
          onPressed: () => setState(() {
            result = widget.source.read(widget.day);
          }),
          child: const Text('Could not load daily goals · Retry'),
        );
      }
      if (state.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator();
      }
      final data = state.requireData;
      return Card(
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
    },
  );
}
