import 'package:flutter/material.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'data/firestore_dishes.dart';
import 'data/events.dart';
import 'data/reminders.dart';
import 'data/firebase_gate.dart';
import 'onyx.dart';
import 'body_section.dart';
import 'water_section.dart';
import 'activity_section.dart';
import 'data/body_store.dart';
import 'diary.dart';
import 'data/day_key.dart';
import 'data/day_result.dart';
import 'day_summary.dart';

void main() => runApp(
  FirebaseGate(
    child: Builder(
      builder: (_) {
        final uid = FirebaseAuth.instance.currentUser!.uid;
        final owner = FirebaseFirestore.instance.collection('users').doc(uid);
        return NutriMate(
          body: BodyStore.firestore(owner),
          dishes: FirestoreDishes(owner),
        );
      },
    ),
  ),
);

enum TabPage {
  diary('Diary', Icons.menu_book_outlined),
  water('Water', Icons.water_drop_outlined),
  activity('Activity', Icons.monitor_heart_outlined),
  progress('Progress', Icons.bar_chart_rounded),
  settings('Settings', Icons.tune);

  const TabPage(this.label, this.icon);
  final String label;
  final IconData icon;
}

class NutriMate extends StatefulWidget {
  const NutriMate({
    super.key,
    this.clock = const DiaryClock(),
    this.dishes,
    this.body,
    this.targets,
  });
  final DiaryClock clock;
  final BodyStore? body;
  final EventRepository<Dish>? dishes;
  final Targets? Function(DayKey)? targets;
  @override
  State<NutriMate> createState() => _NutriMateState();
}

class _NutriMateState extends State<NutriMate> with WidgetsBindingObserver {
  late final repository = ReminderDiary(
    widget.dishes ?? MemoryRepository<Dish>(),
    body.reminders,
  );
  late final closedDays = ClosedDays(body, repository.source, widget.clock);
  late DayKey current;
  @override
  void initState() {
    super.initState();
    current = widget.clock.today;
    WidgetsBinding.instance.addObserver(this);
    body.reminders.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final today = widget.clock.today;
    body.reminders.refresh();
    if (today != current) {
      setState(() {
        current = today;
        loaded = body.load(today);
      });
    } else {
      if (body.history.weights.containsKey(today)) {
        body.reminders.weight(today, true);
      }
    }
    repository.read(today).ignore();
  }

  late final body = widget.body ?? BodyStore.memory();
  late Future<void> loaded = body.load(widget.clock.today);
  DayKey? chosen;
  final workouts = <DayKey, List<Workout>>{};
  TabPage selected = TabPage.diary;
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'NutriMate Minimalist',
    theme: Onyx.theme(selected == TabPage.water ? Onyx.ice : Onyx.lime),
    home: Scaffold(
      body: SafeArea(
        child: IndexedStack(
          index: selected.index,
          children: [
            for (final page in TabPage.values)
              TabContent(
                key: ValueKey(page),
                page: page,
                closedDays: page == TabPage.progress && selected == page
                    ? closedDays
                    : null,
                clock: widget.clock,
                day: chosen ?? widget.clock.today,
                today: widget.clock.today,
                select: (d) =>
                    setState(() => chosen = d == widget.clock.today ? null : d),
                repository: repository,
                workouts: workouts[chosen ?? widget.clock.today] ?? const [],
                onWorkouts: (day, list) {
                  if (mounted) {
                    setState(() {
                      workouts[day] = list;
                    });
                  }
                },
                body: body,
                loaded: loaded,
                refresh: () {
                  if (mounted) setState(() {});
                },
                retry: () {
                  setState(() {
                    loaded = body.load(widget.clock.today);
                  });
                },
                targets: widget.targets?.call(chosen ?? widget.clock.today),
              ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selected.index,
        onDestinationSelected: (i) =>
            setState(() => selected = TabPage.values[i]),
        destinations: [
          for (final page in TabPage.values)
            NavigationDestination(icon: Icon(page.icon), label: page.label),
        ],
      ),
    ),
  );
}

class TabContent extends StatelessWidget {
  const TabContent({
    super.key,
    required this.page,
    this.closedDays,
    required this.clock,
    required this.day,
    required this.today,
    required this.select,
    required this.repository,
    required this.workouts,
    required this.onWorkouts,
    required this.body,
    required this.loaded,
    required this.refresh,
    required this.retry,
    this.targets,
  });
  final DayKey day, today;
  final ValueChanged<DayKey> select;
  final EventRepository<Dish> repository;
  final List<Workout> workouts;
  final void Function(DayKey, List<Workout>) onWorkouts;
  final Targets? targets;
  final TabPage page;
  final ClosedDays? closedDays;
  final DiaryClock clock;
  final BodyStore body;
  final Future<void> loaded;
  final VoidCallback refresh, retry;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(Onyx.gutter),
      children: [
        if (page.index < 3)
          DayHeader(title: page.label, day: day, today: today, select: select)
        else
          Text(page.label, style: theme.textTheme.headlineLarge),
        const SizedBox(height: 24),
        if (page == TabPage.diary)
          FutureBuilder<void>(
            future: loaded,
            builder: (context, state) {
              final v = body.budgetOn(day, workouts).values;
              final kcal = v[Metric.kcal];
              return Diary(
                day: day,
                repository: repository,
                targets:
                    targets ??
                    (v.isEmpty
                        ? null
                        : (
                            kcal: kcal,
                            protein: v[Metric.protein],
                            carbs: v[Metric.carbs],
                            fat: v[Metric.fat],
                          )),
              );
            },
          )
        else if (page == TabPage.activity ||
            page == TabPage.water ||
            page == TabPage.progress ||
            page == TabPage.settings)
          FutureBuilder<void>(
            future: loaded,
            builder: (context, state) {
              if (state.hasError) {
                return TextButton(
                  onPressed: retry,
                  child: const Text('Could not load profile · Retry'),
                );
              }
              if (state.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (page == TabPage.activity) {
                final days =
                    body.history.weights.keys
                        .where((d) => d.compareTo(day) <= 0)
                        .toList()
                      ..sort();
                return ActivitySection(
                  key: ValueKey(day),
                  day: day,
                  clock: clock,
                  health: body.health,
                  budgetFor: (entries) => body.budgetOn(day, entries),
                  onWorkouts: onWorkouts,
                  kg: body.history.weights[days.lastOrNull]?.kg,
                );
              }
              if (page == TabPage.water) {
                return WaterSection(
                  key: ValueKey(day),
                  day: day,
                  clock: clock,
                  store: body.water,
                  target: body.targetsOn(day).values[Metric.water],
                  changed: refresh,
                );
              }
              final section = BodySection(
                store: body,
                today: today,
                settings: page == TabPage.settings,
                changed: refresh,
              );
              final source = closedDays;
              if (source == null || today == DayKey(1, 1, 1)) return section;
              return Column(
                children: [
                  DaySummary(
                    day: day.compareTo(today) < 0 ? day : today.shift(-1),
                    source: source,
                  ),
                  const SizedBox(height: 16),
                  section,
                ],
              );
            },
          )
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                children: [
                  Icon(page.icon, size: 32, color: theme.colorScheme.primary),
                  const SizedBox(height: 12),
                  Text(switch (page) {
                    TabPage.water => 'No water logged',
                    TabPage.activity => 'No workouts logged',
                    TabPage.progress => 'No measurements yet',
                    TabPage.settings => 'Profile not configured',
                    TabPage.diary => '',
                  }, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
