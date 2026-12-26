import 'package:flutter/material.dart';

import 'onyx.dart';

void main() => runApp(const NutriMate());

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
  const NutriMate({super.key});
  @override
  State<NutriMate> createState() => _NutriMateState();
}

class _NutriMateState extends State<NutriMate> {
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
              TabContent(key: ValueKey(page), page: page),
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
  const TabContent({super.key, required this.page});
  final TabPage page;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(Onyx.gutter),
      children: [
        Text(page.label, style: theme.textTheme.headlineLarge),
        const SizedBox(height: 24),
        if (page == TabPage.diary)
          for (final meal in [
            'Breakfast',
            'Brunch',
            'Lunch',
            'Snack',
            'Dinner',
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  minTileHeight: 74,
                  title: Text(meal),
                  trailing: const Text('—'),
                ),
              ),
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
                    TabPage.water => 'No water logged today',
                    TabPage.activity => 'No workouts logged today',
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
