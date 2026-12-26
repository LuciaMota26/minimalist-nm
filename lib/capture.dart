import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'data/day_key.dart';
import 'data/events.dart';
import 'onyx.dart';
import 'estimate_panel.dart';
import 'data/estimate.dart';

abstract interface class PhotoSource {
  Future<void> open();
  Widget preview();
  Future<Uint8List?> read({required bool gallery});
  Future<void> release();
}

class AndroidPhotos implements PhotoSource {
  CameraController? _camera;
  @override
  Future<void> open() async {
    final cameras = await availableCameras();
    final lens = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
      orElse: () => cameras.first,
    );
    final controller = CameraController(
      lens,
      ResolutionPreset.high,
      enableAudio: false,
    );
    _camera = controller;
    await controller.initialize();
  }

  @override
  Widget preview() => CameraPreview(_camera!);
  @override
  Future<void> release() async {
    final old = _camera;
    _camera = null;
    await old?.dispose();
  }

  @override
  Future<Uint8List?> read({required bool gallery}) async {
    final file = gallery
        ? await ImagePicker().pickImage(source: ImageSource.gallery)
        : await _camera!.takePicture();
    if (file == null) return null;
    try {
      return await file.readAsBytes();
    } finally {
      // Only erase temporary copies under this app's private cache.
      try {
        final cache = await (await getTemporaryDirectory())
            .resolveSymbolicLinks();
        final temp = File(file.path);
        final path = await temp.resolveSymbolicLinks();
        if (path.startsWith('$cache/')) {
          await temp.delete();
        }
      } on FileSystemException {
        // A platform picker may have already removed its temporary copy.
      }
    }
  }
}

Future<void> openCapture(
  BuildContext context,
  Meal meal,
  DayKey day,
  Future<void> Function(Estimate) save,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Onyx.surface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
  ),
  builder: (_) =>
      CaptureSheet(meal: meal, day: day, source: AndroidPhotos(), save: save),
);

class CaptureSheet extends StatefulWidget {
  const CaptureSheet({
    super.key,
    required this.meal,
    required this.day,
    required this.source,
    this.save,
    this.estimator = const GeminiEstimator(),
  });
  final Meal meal;
  final DayKey day;
  final PhotoSource source;
  final Future<void> Function(Estimate)? save;
  final MealEstimator estimator;
  @override
  State<CaptureSheet> createState() => _CaptureSheetState();
}

class _CaptureSheetState extends State<CaptureSheet>
    with WidgetsBindingObserver {
  late final source = widget.source;
  bool busy = false, ready = false, paused = false;
  String? error;
  Uint8List? bytes;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (!busy) {
      source.release();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    paused = state != AppLifecycleState.resumed;
    if (busy || bytes != null) return;
    if (paused && ready) {
      setState(() => ready = false);
      source.release();
    } else if (!paused && !ready && error == null) {
      _start();
    }
  }

  Future<void> _start() async {
    if (busy) return;
    setState(() {
      busy = true;
      ready = false;
      error = null;
      bytes = null;
    });
    try {
      await source.open();
      ready = true;
    } on CameraException catch (e) {
      error = e.code.startsWith('CameraAccessDenied')
          ? 'Camera access denied. Choose a photo or allow camera access in Settings.'
          : 'Camera unavailable. Try the gallery.';
    } catch (_) {
      error = 'Camera unavailable. Try the gallery.';
    } finally {
      if (!mounted || !ready || paused) {
        await source.release();
        ready = false;
      }
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> _read(bool gallery) async {
    if (busy || (!gallery && !ready)) return;
    final reopen = ready;
    setState(() {
      busy = true;
      if (gallery) ready = false;
    });
    try {
      if (gallery) {
        await source.release();
      }
      bytes = await source.read(gallery: gallery);
      if (bytes != null) {
        error = null;
      }
    } catch (_) {
      error = 'Could not load the photo. Try again.';
    } finally {
      await source.release();
      ready = false;
      if (mounted) {
        setState(() => busy = false);
        if (bytes == null && error == null && reopen && !paused) {
          _start();
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = bytes;
    final side = (MediaQuery.sizeOf(context).height * .51).clamp(170.0, 430.0);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          22,
          12,
          22,
          22 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Onyx.unknown,
                borderRadius: Onyx.corner,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.meal.label,
                        style: const TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        widget.day.toString(),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: 'Close',
                  style: IconButton.styleFrom(
                    backgroundColor: Onyx.input,
                    foregroundColor: Onyx.text,
                  ),
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 18),
            ClipRRect(
              borderRadius: Onyx.corner,
              child: Container(
                color: Colors.black,
                height: image == null ? side : 150,
                width: double.infinity,
                alignment: Alignment.center,
                child: image != null
                    ? Image.memory(
                        image,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) =>
                            const Text('Unsupported photo'),
                      )
                    : busy
                    ? const CircularProgressIndicator()
                    : ready
                    ? Stack(
                        alignment: Alignment.center,
                        children: [
                          Center(child: source.preview()),
                          const Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(painter: _Guides()),
                            ),
                          ),
                        ],
                      )
                    : Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(
                          error ?? 'Camera paused',
                          textAlign: TextAlign.center,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 20),
            if (image != null)
              EstimatePanel(
                photo: image,
                retake: _start,
                estimator: widget.estimator,
                save: widget.save,
              )
            else
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        tooltip: 'Gallery',
                        icon: const Icon(
                          Icons.photo_library_outlined,
                          size: 28,
                        ),
                        onPressed: busy ? null : () => _read(true),
                      ),
                    ),
                  ),
                  if (error != null && !busy)
                    IconButton(
                      tooltip: 'Retry camera',
                      onPressed: _start,
                      icon: const Icon(Icons.refresh, size: 32),
                    )
                  else
                    IconButton(
                      tooltip: 'Take photo',
                      onPressed: busy || !ready ? null : () => _read(false),
                      icon: const Icon(Icons.radio_button_checked, size: 64),
                    ),
                  const Spacer(),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _Guides extends CustomPainter {
  const _Guides();
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = Colors.white70
      ..strokeWidth = 2;
    for (final x in [1, -1]) {
      for (final y in [1, -1]) {
        final corner = Offset(
          x == 1 ? 20 : size.width - 20,
          y == 1 ? 20 : size.height - 20,
        );
        canvas.drawLine(corner, corner + Offset(x * 24, 0), pen);
        canvas.drawLine(corner, corner + Offset(0, y * 24), pen);
      }
    }
  }

  @override
  bool shouldRepaint(_Guides oldDelegate) => false;
}
