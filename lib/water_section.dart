import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/day_key.dart';
import 'data/events.dart';
import 'data/water_store.dart';
import 'onyx.dart';

class WaterSetting extends StatelessWidget {
  const WaterSetting({super.key, required this.store, required this.changed});
  final WaterStore store;
  final VoidCallback changed;
  static Future<void> edit(
    BuildContext context,
    WaterStore store,
    VoidCallback changed,
  ) async {
    var input = store.quick.toString();
    var busy = false;
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) {
          Future<void> save(int? ml) async {
            if (busy) return;
            if (ml == null || ml <= 0) {
              update(() => error = 'Enter a positive volume');
              return;
            }
            update(() => busy = true);
            try {
              await store.configure(ml);
              if (dialog.mounted) Navigator.pop(dialog, true);
            } catch (_) {
              if (context.mounted) {
                update(() {
                  busy = false;
                  error = 'Could not save. Try again.';
                });
              }
            }
          }

          return PopScope(
            canPop: !busy,
            child: AlertDialog(
              scrollable: true,
              title: const Text('Quick add volume'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    initialValue: input,
                    autofocus: true,
                    enabled: !busy,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    decoration: InputDecoration(
                      labelText: 'Volume (ml)',
                      hintText: store.quick.toString(),
                      errorText: error,
                    ),
                    onChanged: (v) => input = v,
                  ),
                  if (store.quick != WaterStore.standard)
                    TextButton(
                      onPressed: busy ? null : () => save(WaterStore.standard),
                      child: const Text('Reset to 250 ml'),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(dialog),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: busy ? null : () => save(int.tryParse(input)),
                  child: const Text('Save'),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (saved == true) changed();
  }

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const Icon(Icons.water_drop_outlined, color: Onyx.ice),
      title: const Text('Quick add volume'),
      subtitle: Text('${store.quick} ml'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => edit(context, store, changed),
    ),
  );
}

class WaterSection extends StatefulWidget {
  const WaterSection({
    super.key,
    required this.store,
    required this.day,
    required this.clock,
    required this.target,
    required this.changed,
  });
  final WaterStore store;
  final DiaryClock clock;
  final DayKey day;
  final double? target;
  final VoidCallback changed;
  @override
  State<WaterSection> createState() => _WaterSectionState();
}

class _WaterSectionState extends State<WaterSection> {
  late Future<List<Water>> entries = widget.store.read(widget.day);
  bool busy = false;
  Water? pending;
  Future<void> add() async {
    if (busy) return;
    final store = widget.store;
    final entry = pending ?? store.draft(widget.day, widget.clock);
    setState(() => busy = true);
    try {
      await store.put(entry);
      if (mounted) {
        setState(() {
          pending = null;
          entries = store.read(widget.day);
        });
      }
    } catch (_) {
      if (mounted) setState(() => pending = entry);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> remove(Water entry) async {
    if (busy) return false;
    setState(() => busy = true);
    try {
      await widget.store.remove(entry.day, entry.id);
      if (mounted) setState(() => entries = widget.store.read(entry.day));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not remove water. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
    // Only the refreshed history removes the row after acknowledgement.
    return false;
  }

  String time(Water entry) {
    final local = entry.recordedUtc.add(entry.offset);
    String two(int v) => v.toString().padLeft(2, '0');
    final date = DayKey.at(entry.recordedUtc, offset: entry.offset);
    final prefix = date == entry.day ? '' : 'Logged $date · ';
    return '$prefix${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Water>>(
    future: entries,
    builder: (context, state) {
      if (state.hasError) {
        return TextButton(
          onPressed: () => setState(() {
            entries = widget.store.read(widget.day);
          }),
          child: const Text('Could not load water · Retry'),
        );
      }
      if (!state.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final list = state.requireData;
      final ml = list.fold<int>(0, (n, e) => n + e.ml);
      final target = widget.target;
      final theme = Theme.of(context).textTheme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          Text(
            '$ml ml',
            textAlign: TextAlign.center,
            style: theme.displaySmall,
          ),
          Text(
            target == null ? 'No water target' : 'of ${target.round()} ml',
            textAlign: TextAlign.center,
            style: theme.bodySmall,
          ),
          const SizedBox(height: 16),
          CustomPaint(
            size: const Size(double.infinity, 108),
            painter: _Wave(
              target == null ? null : (ml / target).clamp(0, 1).toDouble(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : add,
            style: FilledButton.styleFrom(
              backgroundColor: Onyx.ice,
              foregroundColor: Colors.black,
              minimumSize: const Size.fromHeight(56),
            ),
            child: Text(
              busy
                  ? 'Saving…'
                  : pending == null
                  ? '+ ${widget.store.quick} ml'
                  : 'Retry + ${pending!.ml} ml',
            ),
          ),
          if (pending != null)
            const Text(
              'Could not confirm this entry.',
              textAlign: TextAlign.center,
            ),
          TextButton(
            onPressed: busy
                ? null
                : () =>
                      WaterSetting.edit(context, widget.store, widget.changed),
            child: const Text('Edit volume'),
          ),
          const SizedBox(height: 16),
          Text('HISTORY', style: theme.labelSmall),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text('No water logged'),
            ),
          for (final e in list)
            ClipRect(
              key: ValueKey(e.id),
              child: Dismissible(
                key: ValueKey(e.id),
                direction: DismissDirection.endToStart,
                background: Onyx.deleteBackground,
                confirmDismiss: (_) => remove(e),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.water_drop_outlined,
                    color: Onyx.ice,
                  ),
                  title: Text(time(e)),
                  trailing: Text('${e.ml} ml'),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _Wave extends CustomPainter {
  const _Wave(this.level);
  final double? level;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (double x = 4; x < size.width; x += 8) {
      final crest =
          14 +
          (size.height - 28) * (1 - (level ?? .5)) +
          9 * math.sin(2 * math.pi * x / size.width);
      for (double y = 4; y < size.height; y += 8) {
        final filled = level != null && level! > 0 && y >= crest;
        final edge = (y - crest).abs() < 4;
        paint.color = edge
            ? Onyx.ice
            : filled
            ? Onyx.ice.withValues(alpha: .5)
            : Onyx.unknown;
        canvas.drawCircle(Offset(x, y), edge ? 2.3 : 1.35, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Wave old) => old.level != level;
}
