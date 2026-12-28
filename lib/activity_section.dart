import 'package:flutter/material.dart';

import 'data/day_key.dart';
import 'data/body_store.dart';
import 'data/events.dart';
import 'data/workouts.dart';
import 'data/health_sync.dart';
import 'onyx.dart';

class ActivitySection extends StatefulWidget {
  const ActivitySection({
    super.key,
    required this.health,
    required this.day,
    required this.clock,
    required this.kg,
    required this.budgetFor,
    required this.onWorkouts,
  });
  final HealthSync health;
  WorkoutStore get store => health.store;
  final DailyBudget Function(Iterable<Workout>) budgetFor;
  final void Function(DayKey, List<Workout>) onWorkouts;
  final DayKey day;
  final DiaryClock clock;
  final double? kg;
  @override
  State<ActivitySection> createState() => _ActivityState();
}

class _ActivityState extends State<ActivitySection>
    with WidgetsBindingObserver {
  HealthSync get health => widget.health;
  late Future<ActivityDay> sessions = sync();
  int generation = 0;
  Future<ActivityDay> sync() async {
    final revision = ++generation;
    final data = await health.sync(widget.day, widget.kg);
    if (mounted && revision == generation) {
      widget.onWorkouts(
        widget.day,
        data.sessions.map((s) => s.workout).toList(),
      );
    }
    return data;
  }

  bool asking = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !asking) reload();
  }

  @override
  void didUpdateWidget(ActivitySection old) {
    super.didUpdateWidget(old);
    if (old.kg != widget.kg) sessions = sync();
  }

  void reload() => setState(() {
    sessions = sync();
  });
  Future<void> connect() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Health Connect'),
        content: const Text(
          'Read steps, workouts, distance and active energy. Daily totals, hourly steps and supported workouts will be saved in your Firebase diary. You can revoke access in Health Connect.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    asking = true;
    try {
      await health.bridge.request();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Check Health Connect permissions in Android settings.',
            ),
          ),
        );
      }
    } finally {
      asking = false;
      if (mounted) reload();
    }
  }

  Future<void> ignore(Session session) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Ignore imported workout?'),
        content: const Text(
          'This hides the workout from your diary. The original stays in Health Connect.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Ignore'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    try {
      await health.ignore(session.workout);
      if (mounted) reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not hide workout.')),
        );
      }
    }
  }

  Widget steps(ActivityDay data) {
    final peak = data.hours.fold<int>(1, (a, b) => a > b ? a : b);
    final info = switch (data.state) {
      'connected' => 'Health Connect',
      'partial' => 'Missing access · ${data.missing.join(", ")}',
      'denied' => 'Health Connect disconnected',
      'unavailable' => 'Health Connect unavailable',
      _ => 'Could not sync · Saved data only',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${data.steps ?? "—"} steps',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            IconButton(
              tooltip: 'Refresh activity',
              onPressed: reload,
              icon: const Icon(Icons.sync),
            ),
          ],
        ),
        if (data.hours.length == 24) ...[
          SizedBox(
            height: 64,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final n in data.hours)
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      height: 2 + 60 * n / peak,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: n == 0 ? Onyx.unknown : Onyx.lime,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('00'),
              Text('06'),
              Text('12'),
              Text('18'),
              Text('24'),
            ],
          ),
        ],
        Text(info, style: Theme.of(context).textTheme.bodySmall),
        if (data.state == 'partial' || data.state == 'denied')
          TextButton(
            onPressed: connect,
            child: const Text('Connect to Health Connect'),
          ),
        const SizedBox(height: 16),
      ],
    );
  }

  Future<void> edit([Session? old]) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Onyx.surface,
      builder: (_) => _Editor(section: widget, old: old),
    );
    if (mounted && changed == true) reload();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ActivityDay>(
    future: sessions,
    builder: (context, state) {
      if (state.hasError) {
        return TextButton(
          onPressed: reload,
          child: const Text('Could not load workouts · Retry'),
        );
      }
      if (!state.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final data = state.requireData;
      final list = data.sessions;
      final budget = widget.budgetFor(list.map((s) => s.workout));
      final energy = list
          .map((s) => s.workout.activeKcal)
          .whereType<double>()
          .toList();
      final theme = Theme.of(context).textTheme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          steps(data),
          Text(
            energy.isEmpty ? '— kcal' : '${budget.active.round()} kcal',
            style: theme.displaySmall,
          ),
          Text(
            energy.length == list.length
                ? 'Active energy'
                : 'Active energy · ${list.length - energy.length} pending',
            style: theme.bodySmall,
          ),
          if (energy.isNotEmpty) ...[
            const SizedBox(height: 10),
            if (budget.missingBaseline)
              const Text(
                'Adjustment pending · Check profile, weight and calorie target.',
              )
            else
              Text(
                '+${budget.credit.round()} kcal for food · ${budget.percent!.toString().replaceFirst(RegExp(r"\.0$"), "")}% of ${budget.eligible.round()} extra kcal',
                style: const TextStyle(color: Onyx.lime),
              ),
            if (budget.overlap)
              const Text(
                'Overlapping workouts counted once. Review session times.',
              ),
          ],
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => edit(),
            icon: const Icon(Icons.add),
            label: const Text('Add workout'),
          ),
          const SizedBox(height: 24),
          Text('WORKOUTS', style: theme.labelSmall),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text('No workouts logged'),
            ),
          for (final s in list)
            Card(
              child: ListTile(
                title: Text(s.workout.sport.label),
                subtitle: Text(
                  '${s.time} · ${s.minutes} min${s.workout.activeKcal == null ? "\n${s.pending}" : ""}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (s.workout.activeKcal case final kcal?) ...[
                      Text(
                        '${kcal.round()} kcal',
                        style: const TextStyle(fontSize: 18),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Icon(
                      s.workout.source == WorkoutSource.healthConnect
                          ? Icons.sync
                          : Icons.chevron_right,
                      size: 18,
                    ),
                  ],
                ),
                onTap: () => s.workout.source == WorkoutSource.healthConnect
                    ? ignore(s)
                    : edit(s),
              ),
            ),
        ],
      );
    },
  );
}

class _Editor extends StatefulWidget {
  const _Editor({required this.section, this.old});
  final ActivitySection section;
  final Session? old;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final section = widget.section;
  late final old = widget.old;
  late final id = old?.workout.id ?? section.store.newId(section.day);
  late Sport sport = old?.workout.sport ?? Sport.walking;
  late Effort effort = old?.effort ?? Effort.moderate;
  late String duration = old?.minutes.toString() ?? '30';
  late String distance = old?.km?.toString() ?? '';
  late TimeOfDay start;
  String? error;
  bool saving = false;
  @override
  void initState() {
    super.initState();
    final now = section.clock.now();
    final wall = now.toUtc().add(
      section.clock.offset ?? now.toLocal().timeZoneOffset,
    );
    final minute = (wall.hour * 60 + wall.minute - 30).clamp(0, 1439);
    start = old == null
        ? TimeOfDay(hour: minute ~/ 60, minute: minute % 60)
        : TimeOfDay(hour: old!.wall.hour, minute: old!.wall.minute);
  }

  Future<void> submit({bool remove = false}) async {
    if (saving) return;
    if (remove) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Delete workout?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (yes != true || !mounted) return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      if (remove) {
        await section.store.remove(old!.workout);
      } else {
        final minutes = int.tryParse(duration);
        if (minutes == null || minutes <= 0 || minutes > 1440) {
          throw const FormatException('Enter 1–1440 minutes.');
        }
        if (start.hour * 60 + start.minute + minutes > 1440) {
          throw const FormatException('Split overnight workouts at midnight.');
        }
        final km = sport.distanceBased && distance.isNotEmpty
            ? double.tryParse(distance.replaceAll(',', '.'))
            : null;
        if (sport.distanceBased &&
            distance.isNotEmpty &&
            (km == null || !km.isFinite || km <= 0 || km >= 1e9)) {
          throw const FormatException(
            'Enter a positive distance or leave it blank.',
          );
        }
        final wall = DateTime.parse('${section.day}T00:00:00Z')
            .add(Duration(hours: start.hour, minutes: start.minute));
        final offset =
            old?.workout.offset ??
            section.clock.offset ??
            DateTime(
              wall.year,
              wall.month,
              wall.day,
              wall.hour,
              wall.minute,
            ).timeZoneOffset;
        final utc = wall.subtract(offset);
        final kcal = sport.energy(
          minutes: minutes,
          kg: section.kg,
          effort: effort,
          km: km,
        );
        final workout = Workout(
          id,
          sport: sport,
          source: WorkoutSource.manual,
          start: utc,
          end: utc.add(Duration(minutes: minutes)),
          offset: offset,
          activeKcal: kcal,
        );
        await section.store.save(Session(workout, effort, km));
      }
      if (mounted) Navigator.pop(context, true);
    } on FormatException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Could not save changes. Try again.';
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              old == null ? 'New workout' : 'Edit workout',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text(section.day.toString()),
            DropdownButtonFormField<Sport>(
              initialValue: sport,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Sport'),
              items: [
                for (final s in Sport.values)
                  DropdownMenuItem(value: s, child: Text(s.label)),
              ],
              onChanged: (v) => setState(() {
                sport = v!;
                distance = '';
                error = null;
              }),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Start time'),
              trailing: Text(start.format(context)),
              onTap: () async {
                final t = await showTimePicker(
                  context: context,
                  initialTime: start,
                );
                if (mounted && t != null) setState(() => start = t);
              },
            ),
            TextFormField(
              initialValue: duration,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Duration (min)'),
              onChanged: (v) => duration = v.trim(),
            ),
            if (sport.local)
              DropdownButtonFormField<Effort>(
                initialValue: effort,
                decoration: const InputDecoration(labelText: 'Intensity'),
                items: [
                  for (final e in Effort.values)
                    DropdownMenuItem(
                      value: e,
                      child: Text(
                        e.name[0].toUpperCase() + e.name.substring(1),
                      ),
                    ),
                ],
                onChanged: (v) => effort = v!,
              ),
            if (sport.distanceBased)
              TextFormField(
                key: ValueKey(sport),
                initialValue: distance,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Distance (km, optional)',
                ),
                onChanged: (v) => distance = v.trim(),
              ),
            const SizedBox(height: 16),
            if (!sport.local)
              const Text('Active energy pending Health Connect.')
            else if (section.kg == null)
              const Text(
                'Log weight in Progress, then save this workout again to calculate active energy.',
              ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            FilledButton(
              onPressed: saving ? null : () => submit(),
              child: Text(saving ? 'Saving…' : 'Save'),
            ),
            if (old != null)
              TextButton(
                onPressed: saving ? null : () => submit(remove: true),
                child: const Text('Delete workout'),
              ),
          ],
        ),
      ),
    ),
  );
}
