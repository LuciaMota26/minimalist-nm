import 'package:flutter/material.dart';

import 'data/body_store.dart';
import 'data/day_key.dart';
import 'data/day_result.dart';
import 'day_summary.dart';
import 'onyx.dart';

enum GoalRange { weekly, monthly }

/// Monday through Sunday, or a rolling 30-day window ending at the anchor.
List<DayKey> goalDays(DayKey anchor, GoalRange range) {
  final date = DateTime.parse('${anchor}T00:00:00Z');
  final back = range == GoalRange.weekly ? date.weekday - 1 : 29;
  final length = range == GoalRange.weekly ? 7 : 30;
  final start = date.difference(DateTime.utc(1)).inDays;
  final last = DateTime.utc(9999, 12, 31).difference(date.toUtc()).inDays;
  return [
    for (var i = -back; i < length - back; i++)
      if (i >= -start && i <= last) anchor.shift(i),
  ];
}

class GoalCharts extends StatefulWidget {
  const GoalCharts({super.key, required this.day, required this.source});
  final DayKey day;
  final ClosedDays source;
  @override
  State<GoalCharts> createState() => _GoalChartsState();
}

class _GoalChartsState extends State<GoalCharts> {
  final cache = <DayKey, Future<DayResult>>{};
  GoalRange range = GoalRange.weekly;
  late DayKey selected = widget.day;
  late List<DayKey> days = goalDays(selected, range);
  late Future<List<DayResult>> results = load();
  bool get weekly => range == GoalRange.weekly;

  Future<List<DayResult>> load() async {
    final window = days;
    final values = <DayResult>[];
    // Bound Firebase fan-out and reuse the same result for the chart and detail.
    for (var start = 0; start < window.length; start += 5) {
      if (!mounted || window != days) return [];
      values.addAll(
        await Future.wait([
          for (final day in window.skip(start).take(5))
            cache.putIfAbsent(day, () => widget.source.read(day)),
        ]),
      );
    }
    return values;
  }

  void show(DayKey day, GoalRange mode) {
    selected = day;
    range = mode;
    days = goalDays(day, mode);
    results = load();
  }

  @override
  void didUpdateWidget(GoalCharts old) {
    super.didUpdateWidget(old);
    if (old.day != widget.day || old.source != widget.source) {
      cache.clear();
      show(widget.day, range);
    }
  }

  void move(int direction) {
    final end = widget.source.clock.today.shift(-1);
    final anchor = direction < 0 ? days.first.shift(-1) : days.last.shift(1);
    final next = direction < 0 || weekly
        ? anchor
        : goalDays(end, range).first.compareTo(anchor) <= 0
        ? end
        : anchor.shift(29);
    setState(() => show(next, range));
  }

  String rangeTitle(BuildContext context) {
    final local = MaterialLocalizations.of(context);
    String format(DayKey key) =>
        local.formatShortMonthDay(DateTime.parse(key.toString()));
    final year = days.last.toString().substring(0, 4);
    final firstYear = days.first.toString().substring(0, 4);
    return '${format(days.first)}${firstYear == year ? "" : " $firstYear"} – ${format(days.last)} $year';
  }

  @override
  Widget build(BuildContext context) {
    final yesterday = widget.source.clock.today.shift(-1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<GoalRange>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            selectedBackgroundColor: Onyx.text,
            selectedForegroundColor: Onyx.canvas,
            side: const BorderSide(color: Onyx.unknown),
          ),
          segments: const [
            ButtonSegment(value: GoalRange.weekly, label: Text('Weekly')),
            ButtonSegment(value: GoalRange.monthly, label: Text('Monthly')),
          ],
          selected: {range},
          onSelectionChanged: (v) => setState(() => show(selected, v.single)),
        ),
        Row(
          children: [
            IconButton(
              tooltip: 'Previous period',
              onPressed: days.first == DayKey(1, 1, 1) ? null : () => move(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(rangeTitle(context)),
              ),
            ),
            IconButton(
              tooltip: 'Next period',
              onPressed: days.last.compareTo(yesterday) >= 0
                  ? null
                  : () => move(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        FutureBuilder<List<DayResult>>(
          future: results,
          builder: (context, state) {
            if (state.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            if (state.hasError) {
              return TextButton(
                onPressed: () => setState(() {
                  cache.clear();
                  results = load();
                }),
                child: const Text('Could not load daily goals · Retry'),
              );
            }
            final data = state.requireData;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: GoalMatrix(
                      data: data,
                      weekly: weekly,
                      selected: selected,
                      onSelect: (day) {
                        if (day.compareTo(yesterday) <= 0 && day != selected) {
                          setState(() => selected = day);
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 14,
                  runSpacing: 4,
                  children: [
                    for (final outcome in Outcome.values)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: outcome.color,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            outcome.label,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                DaySummary(data: data[days.indexOf(selected)]),
              ],
            );
          },
        ),
      ],
    );
  }
}

class GoalMatrix extends StatelessWidget {
  const GoalMatrix({
    super.key,
    required this.data,
    required this.weekly,
    required this.selected,
    required this.onSelect,
  });
  final List<DayResult> data;
  final bool weekly;
  final DayKey selected;
  final ValueChanged<DayKey> onSelect;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    final labels = <String>['Overall', for (final m in Metric.values) m.label];
    final height = weekly ? 28.0 : 36.0;
    return Row(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 24),
            for (final label in labels)
              SizedBox(
                height: height,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      color: label == 'Overall' ? Onyx.text : Onyx.muted,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: 8),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              void pick(Offset offset) {
                final i = (offset.dx * data.length / box.maxWidth)
                    .floor()
                    .clamp(0, data.length - 1);
                onSelect(data[i].day);
              }

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (event) => pick(event.localPosition),
                onHorizontalDragUpdate: (event) => pick(event.localPosition),
                child: Column(
                  children: [
                    if (!weekly)
                      SizedBox(
                        height: 24,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (final index in {
                              0,
                              data.length ~/ 2,
                              data.length - 1,
                            })
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    data[index].day.toString().substring(8),
                                    style: style?.copyWith(fontSize: 11),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    Row(
                      children: [
                        for (final d in data)
                          Expanded(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: d.day == selected
                                    ? Onyx.input
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                children: [
                                  if (weekly)
                                    SizedBox(
                                      height: 24,
                                      child: Center(
                                        child: Text(
                                          'MTWTFSS'[DateTime.parse(
                                                d.day.toString(),
                                              ).weekday -
                                              1],
                                          style: style?.copyWith(
                                            color: d.day == selected
                                                ? Onyx.lime
                                                : Onyx.muted,
                                          ),
                                        ),
                                      ),
                                    ),
                                  for (final metric in <Metric?>[
                                    null,
                                    ...Metric.values,
                                  ])
                                    SizedBox(
                                      height: height,
                                      child: Center(
                                        child: Container(
                                          key: ValueKey(
                                            '${d.day}/${metric?.name ?? "overall"}',
                                          ),
                                          width: weekly
                                              ? 12
                                              : (box.maxWidth /
                                                        data.length *
                                                        .63)
                                                    .clamp(2.0, 8.0)
                                                    .toDouble(),
                                          height: weekly ? 12 : 19,
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              20,
                                            ),
                                            color:
                                                (metric == null
                                                        ? d.overall
                                                        : d.metrics[metric]!)
                                                    .color,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
