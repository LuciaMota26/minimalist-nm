import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'data/day_key.dart';
import 'data/events.dart';
import 'onyx.dart';
import 'capture.dart';

typedef Targets = ({double? kcal, double? protein, double? carbs, double? fat});

class DayHeader extends StatelessWidget {
  const DayHeader({
    super.key,
    required this.title,
    required this.day,
    required this.today,
    required this.select,
  });
  final String title;
  final DayKey day, today;
  final ValueChanged<DayKey> select;
  Future<void> pick(BuildContext context) async {
    final choice = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(day.toString()),
      firstDate: DateTime(1),
      lastDate: DateTime.parse(today.toString()),
      currentDate: DateTime.parse(today.toString()),
    );
    if (choice != null && context.mounted) {
      select(DayKey.at(choice));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = day == today;
    final label = current
        ? 'Today'
        : day == today.shift(-1)
        ? 'Yesterday'
        : MaterialLocalizations.of(context)
              .formatShortMonthDay(DateTime.parse(day.toString()));
    return Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(title, style: theme.textTheme.headlineLarge),
          ),
        ),
        IconButton(
          tooltip: 'Previous day',
          onPressed: day == DayKey(1, 1, 1)
              ? null
              : () => select(day.shift(-1)),
          icon: const Icon(Icons.chevron_left),
        ),
        TextButton(
          style: TextButton.styleFrom(
            backgroundColor: Onyx.surface,
            foregroundColor: Onyx.text,
          ),
          onPressed: () => pick(context),
          onLongPress: current ? null : () => select(today),
          child: Text(label),
        ),
        IconButton(
          tooltip: 'Next day',
          onPressed: current ? null : () => select(day.shift(1)),
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}

class Diary extends StatefulWidget {
  const Diary({
    super.key,
    required this.day,
    required this.repository,
    this.targets,
  });
  final DayKey day;
  final EventRepository<Dish> repository;
  final Targets? targets;
  @override
  State<Diary> createState() => _DiaryState();
}

class _DiaryState extends State<Diary> {
  late Future<List<Dish>> data = widget.repository.read(widget.day);
  @override
  void didUpdateWidget(Diary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.day != widget.day ||
        oldWidget.repository != widget.repository) {
      data = widget.repository.read(widget.day);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Dish>>(
    future: data,
    builder: (context, state) {
      if (state.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (state.hasError) {
        return TextButton(
          onPressed: () => setState(() {
            data = widget.repository.read(widget.day);
          }),
          child: const Text('Could not load diary · Retry'),
        );
      }
      final dishes = state.requireData;
      final t = widget.targets;
      final kcal = _sum(dishes, (d) => d.kcal);
      final goal = t?.kcal;
      final remaining = goal == null ? null : (goal - kcal).round();
      return Column(
        children: [
          Row(
            children: [
              Expanded(
                flex: 45,
                child: AspectRatio(
                  aspectRatio: 1,
                  child: CustomPaint(
                    painter: _Dial(_ratio(kcal, t?.kcal)),
                    child: FractionallySizedBox(
                      widthFactor: .71,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          FittedBox(
                            child: Text(
                              MaterialLocalizations.of(context)
                                  .formatDecimal(kcal.round()),
                              style: const TextStyle(
                                fontSize: 35,
                                fontWeight: FontWeight.w500,
                                letterSpacing: -1.5,
                              ),
                            ),
                          ),
                          FittedBox(
                            child: Text(
                              goal == null ? 'kcal' : 'of ${goal.round()} kcal',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                flex: 49,
                child: Column(
                  children: [
                    _macro(
                      'Protein',
                      _sum(dishes, (d) => d.proteinG),
                      t?.protein,
                    ),
                    const SizedBox(height: 14),
                    _macro('Carbs', _sum(dishes, (d) => d.carbsG), t?.carbs),
                    const SizedBox(height: 14),
                    _macro('Fat', _sum(dishes, (d) => d.fatG), t?.fat),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          DefaultTextStyle(
            style: Theme.of(context).textTheme.bodySmall!,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'MEALS',
                  style: TextStyle(letterSpacing: 1.6, fontSize: 11),
                ),
                Text(
                  remaining == null
                      ? 'No target set'
                      : '${remaining.abs()} kcal ${remaining < 0 ? "over" : "left"}',
                ),
              ],
            ),
          ),
          for (final meal in Meal.values)
            _card(meal, dishes.where((d) => d.meal == meal)),
        ],
      );
    },
  );
  Widget _macro(String name, double grams, double? target) => Column(
    children: [
      Row(
        children: [
          Text(name, style: const TextStyle(fontSize: 13)),
          const SizedBox(width: 4),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                target == null
                    ? '${grams.round()} g'
                    : '${grams.round()} / ${target.round()} g',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 7),
      LinearProgressIndicator(
        value: _ratio(grams, target),
        color: Onyx.text,
        backgroundColor: Onyx.unknown,
        borderRadius: BorderRadius.circular(5),
      ),
    ],
  );
  void _refresh(DayKey day) {
    if (mounted && widget.day == day) {
      setState(() {
        data = widget.repository.read(day);
      });
    }
  }

  Future<void> _capture(Meal meal) async {
    final day = widget.day;
    final repo = widget.repository;
    final random = math.Random.secure();
    final id =
        '${DateTime.now().microsecondsSinceEpoch}-${base64Url.encode(List.generate(12, (_) => random.nextInt(256)))}';
    await openCapture(context, meal, day, (draft) async {
      await repo.put(
        Dish(
          id,
          day,
          meal: meal,
          title: draft.title,
          kcal: draft.kcal,
          proteinG: draft.proteinG,
          carbsG: draft.carbsG,
          fatG: draft.fatG,
        ),
      );
      _refresh(day);
    });
  }

  final _pending = <String>{};
  Future<void> _change(Dish dish, {required bool remove}) async {
    if (!_pending.add(dish.id)) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (remove) {
        await widget.repository.remove(dish.day, dish.id);
      } else {
        await widget.repository.put(dish);
      }
      _refresh(dish.day);
      if (remove && mounted) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: Text('${dish.title} removed'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () => _change(dish, remove: false),
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              remove ? 'Could not remove dish' : 'Could not restore dish',
            ),
            action: SnackBarAction(
              label: 'Retry',
              onPressed: () => _change(dish, remove: remove),
            ),
          ),
        );
      }
    } finally {
      _pending.remove(dish.id);
    }
  }

  Widget _entry(Dish dish) => Dismissible(
    key: ValueKey('${dish.day}/${dish.id}'),
    direction: DismissDirection.endToStart,
    background: const ColoredBox(
      color: Onyx.missed,
      child: Align(
        alignment: Alignment.centerRight,
        child: Icon(Icons.delete_outline, color: Colors.black),
      ),
    ),
    confirmDismiss: (_) async {
      await _change(dish, remove: true);
      // The repository refresh removes the row after acknowledgement.
      return false;
    },
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Text(dish.title, style: Theme.of(context).textTheme.bodySmall),
    ),
  );
  Widget _card(Meal meal, Iterable<Dish> entries) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _capture(meal),
        child: Container(
          constraints: const BoxConstraints(minHeight: 74),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              Icon(
                switch (meal) {
                  Meal.breakfast => Icons.coffee_outlined,
                  Meal.brunch => Icons.wb_twilight_outlined,
                  Meal.lunch => Icons.ramen_dining_outlined,
                  Meal.snack => Icons.apple_outlined,
                  Meal.dinner => Icons.dark_mode_outlined,
                },
                size: 22,
                color: entries.isEmpty ? Onyx.muted : Onyx.text,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      meal.label,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    for (final dish in entries) _entry(dish),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                entries.isEmpty
                    ? '—'
                    : '${_sum(entries, (d) => d.kcal).round()} kcal',
                style: TextStyle(
                  color: entries.isEmpty ? Onyx.muted : Onyx.text,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

double _sum(Iterable<Dish> dishes, double Function(Dish) metric) =>
    dishes.fold<double>(0, (total, dish) => total + metric(dish));
double _ratio(double amount, double? target) => target == null || target <= 0
    ? 0
    : (amount / target).clamp(0, 1).toDouble();

class _Dial extends CustomPainter {
  const _Dial(this.progress);
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * .47;
    final pen = Paint()
      ..strokeWidth = radius * .037
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 80; i++) {
      final direction = Offset.fromDirection(math.pi * (i / 40 - .5));
      pen.color = i < (progress * 80).round() ? Onyx.lime : Onyx.unknown;
      canvas.drawLine(
        center + direction * radius,
        center + direction * (radius * (i % 5 == 0 ? 0.84 : 0.9)),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(_Dial oldDelegate) => oldDelegate.progress != progress;
}
