import 'package:flutter/material.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'data/firestore_dishes.dart';
import 'data/events.dart';
import 'data/firebase_gate.dart';
import 'onyx.dart';
import 'diary.dart';
import 'data/day_key.dart';

void main() => runApp(
  FirebaseGate(
    child: Builder(
      builder: (_) {
        final uid = FirebaseAuth.instance.currentUser!.uid;
        return NutriMate(
          dishes: FirestoreDishes(
            FirebaseFirestore.instance.collection('users').doc(uid),
          ),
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
    this.targets,
  });
  final DiaryClock clock;
  final EventRepository<Dish>? dishes;
  final Targets? Function(DayKey)? targets;
  @override
  State<NutriMate> createState() => _NutriMateState();
}

class _NutriMateState extends State<NutriMate> {
  late final repository = widget.dishes ?? MemoryRepository<Dish>();
  DayKey? chosen;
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
                day: chosen ?? widget.clock.today,
                today: widget.clock.today,
                select: (d) =>
                    setState(() => chosen = d == widget.clock.today ? null : d),
                repository: repository,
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
    required this.day,
    required this.today,
    required this.select,
    required this.repository,
    this.targets,
  });
  final DayKey day, today;
  final ValueChanged<DayKey> select;
  final EventRepository<Dish> repository;
  final Targets? targets;
  final TabPage page;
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
          Diary(day: day, repository: repository, targets: targets)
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
