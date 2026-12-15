import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import '../utils/artwork_background.dart';

/// Cleaned and trimmed artwork as PNG bytes, the garment colour that was
/// removed, and where the trimmed part was: see [trimMargins].
typedef CleanedArtwork = ({
  Uint8List png,
  Color garmentColor,
  double size,
  double centerX,
  double centerY,
});

/// Lets a designer cut their graphic out of a garment mockup. Returns null when
/// they cancel.
Future<CleanedArtwork?> showArtworkBackgroundDialog(
  BuildContext context,
  Uint8List artwork,
) => showDialog<CleanedArtwork>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _ArtworkBackgroundDialog(artwork: artwork),
);

typedef _Work = ({
  ArtworkRaster source,
  BackgroundRemoval? done,
  List<int> taps,
  int tolerance,
  bool removeLines,
});

/// The removal with [_Work.taps] applied, and a pixel of the shirt if it is
/// still there. Starts over unless given the removal already done.
(BackgroundRemoval, int?) _remove(_Work work) {
  final source = work.source;
  var (:removed, :color) =
      work.done ??
      removeBackground(
        source,
        tolerance: work.tolerance,
        removeLines: work.removeLines,
      );
  for (final tap in work.taps) {
    // A higher tolerance may have cleared this spot already.
    if (removed[tap] != 0) continue;
    final erased = eraseAt(
      source,
      removed,
      tap,
      tolerance: work.tolerance,
      removeLines: work.removeLines,
    );
    removed = erased.removed;
    color = erased.color ?? color;
  }
  return (
    (removed: removed, color: color),
    mockupPixel(source.without(removed)),
  );
}

class _Step {
  const _Step({
    required this.source,
    required this.removal,
    required this.shirt,
    required this.tolerance,
    required this.removeLines,
    required this.taps,
  });

  final ArtworkRaster source;
  final BackgroundRemoval removal;

  /// A pixel of the shirt or background still around the graphic, if any.
  final int? shirt;
  final int tolerance;
  final bool removeLines;

  /// Pixels the designer tapped, applied again when a setting changes.
  final List<int> taps;
}

class _ArtworkBackgroundDialog extends StatefulWidget {
  const _ArtworkBackgroundDialog({required this.artwork});

  final Uint8List artwork;

  @override
  State<_ArtworkBackgroundDialog> createState() =>
      _ArtworkBackgroundDialogState();
}

class _ArtworkBackgroundDialogState extends State<_ArtworkBackgroundDialog> {
  // Each step keeps a mask of up to 4 MB.
  static const _maxSteps = 20;

  /// The last step is the one on screen; Undo drops it.
  final _steps = <_Step>[];
  ui.Image? _preview;
  bool _isEmpty = false;
  bool _busy = true;
  String? _error;
  double _tolerance = 20;

  @override
  void initState() {
    super.initState();
    _run(() async {
      final source = await decodeArtwork(widget.artwork);
      await _clear(source, tolerance: 20, removeLines: true);
    });
  }

  @override
  void dispose() {
    _preview?.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      debugPrint('Could not clean the artwork: $error');
      if (mounted) {
        setState(
          () => _error = 'Could not clean this image. Try another file.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clear(
    ArtworkRaster source, {
    required int tolerance,
    required bool removeLines,
    List<int> taps = const [],
    _Step? tapOn,
  }) async {
    final (removal, shirt) = await compute(_remove, (
      source: source,
      done: tapOn?.removal,
      taps: tapOn == null ? taps : [taps.last],
      tolerance: tolerance,
      removeLines: removeLines,
    ));
    _steps.add(
      _Step(
        source: source,
        removal: removal,
        shirt: shirt,
        tolerance: tolerance,
        removeLines: removeLines,
        taps: taps,
      ),
    );
    if (_steps.length > _maxSteps) _steps.removeAt(0);
    await _show();
  }

  Future<void> _show() async {
    final step = _steps.last;
    final image = await step.source.without(step.removal.removed).toImage();
    if (!mounted) {
      image.dispose();
      return;
    }
    setState(() {
      _preview?.dispose();
      _preview = image;
      _isEmpty = !step.removal.removed.contains(0);
      _tolerance = step.tolerance.toDouble();
    });
  }

  void _change({int? tolerance, bool? removeLines}) {
    final step = _steps.last;
    _run(
      () => _clear(
        step.source,
        tolerance: tolerance ?? step.tolerance,
        removeLines: removeLines ?? step.removeLines,
        taps: step.taps,
      ),
    );
  }

  void _eraseAt(int pixel) {
    final step = _steps.last;
    _run(
      () => _clear(
        step.source,
        tolerance: step.tolerance,
        removeLines: step.removeLines,
        taps: [...step.taps, pixel],
        tapOn: step,
      ),
    );
  }

  void _undo() => _run(() async {
    _steps.removeLast();
    await _show();
  });

  void _tapAt(Offset position, Size box) {
    final step = _steps.last;
    final art = step.source;
    final scale = art.width / box.width;
    final pixel = nearestPixel(
      art,
      step.removal.removed,
      (position.dx * scale).floor(),
      (position.dy * scale).floor(),
      reach: math.max(1, (10 * scale).round()),
    );
    if (pixel != null) _eraseAt(pixel);
  }

  /// Only asks: a solid badge can look like a shirt that was left in.
  Future<void> _confirmUse() async {
    final shirt = _steps.last.shirt;
    if (shirt == null) return _use();
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('The shirt is still in this image'),
        content: const Text(
          'It would print on the garment as a solid block. Remove it?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Use anyway'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove it'),
          ),
        ],
      ),
    );
    if (!mounted || remove == null) return;
    remove ? _eraseAt(shirt) : _use();
  }

  void _use() => _run(() async {
    final step = _steps.last;
    final trim = trimMargins(step.source.without(step.removal.removed));
    final png = await trim.art.toPng();
    if (!mounted) return;
    Navigator.of(context).pop((
      png: png,
      garmentColor: Color(0xFF000000 | step.removal.color),
      size: trim.size,
      centerX: trim.centerX,
      centerY: trim.centerY,
    ));
  });

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    final ready = preview != null && !_busy;
    return AlertDialog(
      title: const Text('Remove shirt background'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Only your graphic should remain. Tap the shirt to clear its colour, or tap a leftover piece to erase it.',
                style: TextStyle(color: muted, fontSize: 13, height: 1.45),
              ),
              const SizedBox(height: 12),
              if (_error != null)
                Text(_error!, style: const TextStyle(color: accent))
              else
                _buildPreview(preview, ready),
              const SizedBox(height: 12),
              if (_isEmpty)
                const Text(
                  'Nothing is left. Lower the tolerance or undo.',
                  style: TextStyle(color: accent, fontSize: 13),
                )
              else if (_steps.lastOrNull?.shirt case final shirt?)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: ready ? () => _eraseAt(shirt) : null,
                    icon: const Icon(Icons.layers_clear_outlined),
                    label: const Text('Remove the next layer too'),
                  ),
                ),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Tolerance',
                      style: TextStyle(color: ink, fontSize: 13),
                    ),
                  ),
                  Text(
                    '${_tolerance.round()}',
                    style: const TextStyle(color: muted, fontSize: 13),
                  ),
                ],
              ),
              Slider(
                value: _tolerance,
                min: 4,
                max: 100,
                divisions: 24,
                label: '${_tolerance.round()}',
                semanticFormatterCallback: (value) =>
                    'Tolerance ${value.round()}',
                onChanged: ready
                    ? (value) => setState(() => _tolerance = value)
                    : null,
                onChangeEnd: (value) => _change(tolerance: value.round()),
              ),
              const Text(
                'Raise it if a background grid or shades of the shirt stay. Lower it if your graphic fades.',
                style: TextStyle(color: muted, fontSize: 12, height: 1.4),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Remove drawn seam lines',
                  style: TextStyle(color: ink, fontSize: 13),
                ),
                subtitle: const Text(
                  'Turn off if thin lines in your graphic disappear.',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
                value: _steps.isEmpty || _steps.last.removeLines,
                onChanged: ready
                    ? (value) => _change(removeLines: value)
                    : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: ready && _steps.length > 1 ? _undo : null,
          child: const Text('Undo'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: ready && !_isEmpty ? _confirmUse : null,
          child: const Text('Use graphic'),
        ),
      ],
    );
  }

  Widget _buildPreview(ui.Image? preview, bool ready) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: math.max(160, MediaQuery.sizeOf(context).height * 0.4),
    ),
    child: Center(
      heightFactor: 1,
      child: AspectRatio(
        aspectRatio: preview == null ? 1 : preview.width / preview.height,
        child: LayoutBuilder(
          builder: (context, constraints) => Semantics(
            label: 'Cleaned artwork preview',
            child: GestureDetector(
              key: const ValueKey('artwork_background_preview'),
              onTapUp: ready
                  ? (tap) => _tapAt(tap.localPosition, constraints.biggest)
                  : null,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: CustomPaint(
                  painter: const _CheckerPainter(),
                  foregroundPainter: preview == null
                      ? null
                      : _ImagePainter(preview),
                  child: _busy
                      ? const Center(child: CircularProgressIndicator())
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Mid-grey squares, so black, white and coloured graphics all show.
class _CheckerPainter extends CustomPainter {
  const _CheckerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 12.0;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFB9B7B0),
    );
    final dark = Paint()..color = const Color(0xFF9F9D96);
    for (var y = 0; y * cell < size.height; y++) {
      for (var x = y.isEven ? 0 : 1; x * cell < size.width; x += 2) {
        canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell, cell), dark);
      }
    }
  }

  @override
  bool shouldRepaint(_CheckerPainter oldDelegate) => false;
}

class _ImagePainter extends CustomPainter {
  const _ImagePainter(this.image);

  final ui.Image image;

  @override
  void paint(Canvas canvas, Size size) => paintImage(
    canvas: canvas,
    rect: Offset.zero & size,
    image: image,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.medium,
  );

  @override
  bool shouldRepaint(_ImagePainter oldDelegate) => oldDelegate.image != image;
}
