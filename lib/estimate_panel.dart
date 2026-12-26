import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'data/estimate.dart';
import 'onyx.dart';

class EstimatePanel extends StatefulWidget {
  const EstimatePanel({
    super.key,
    required this.photo,
    required this.retake,
    this.estimator = const GeminiEstimator(),
  });
  final Uint8List photo;
  final VoidCallback retake;
  final MealEstimator estimator;
  @override
  State<EstimatePanel> createState() => _EstimatePanelState();
}

class _EstimatePanelState extends State<EstimatePanel> {
  final input = TextEditingController();
  final history = <String>[];
  Estimate? draft;
  bool loading = false;
  String? error;
  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    if (loading) return;
    final note = input.text.trim();
    if (draft != null && note.isEmpty) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.estimator
          .analyze(widget.photo, draft, [...history, if (note.isNotEmpty) note])
          .timeout(const Duration(seconds: 45));
      if (!mounted) return;
      setState(() {
        draft = result;
        if (note.isNotEmpty) history.add(note);
        input.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(
        () => error = e is NotFood
            ? 'No meal detected. Try a clearer photo.'
            : 'Could not update the estimate. Please try again.',
      );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = draft;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (d != null) ...[
          Text(d.title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            '${d.kcal.round()} kcal',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final m in {
                'Protein': d.proteinG,
                'Carbs': d.carbsG,
                'Fat': d.fatG,
              }.entries)
                Column(
                  children: [
                    Text(m.key, style: Theme.of(context).textTheme.bodySmall),
                    Text('${m.value.toStringAsFixed(1)} g'),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 18),
          TextField(
            controller: input,
            enabled: !loading,
            minLines: 2,
            maxLines: 4,
            maxLength: 500,
            decoration: const InputDecoration(
              labelText: 'Optional correction',
              hintText: 'Solo comí la mitad',
              border: OutlineInputBorder(),
            ),
          ),
        ],
        if (loading) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 10),
          Text(d == null ? 'Estimating meal…' : 'Updating estimate…'),
        ],
        if (error != null)
          Text(error!, style: const TextStyle(color: Onyx.missed)),
        if (!loading && (error != null || d != null))
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: input,
            builder: (context, value, child) => FilledButton(
              onPressed: d == null || value.text.trim().isNotEmpty
                  ? _run
                  : null,
              child: Text(error == null ? 'Update estimate' : 'Retry'),
            ),
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(onPressed: widget.retake, child: const Text('Retake')),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close preview'),
            ),
          ],
        ),
      ],
    );
  }
}
