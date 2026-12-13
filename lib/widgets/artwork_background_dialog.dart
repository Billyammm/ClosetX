import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import '../utils/artwork_background.dart';

/// Cleaned artwork as PNG bytes, plus the garment colour that was removed.
typedef CleanedArtwork = ({Uint8List png, Color garmentColor});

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

/// The removal, and whether another background is left underneath.
(BackgroundRemoval, bool) _remove((ArtworkRaster, int, bool) input) {
  final (source, tolerance, removeLines) = input;
  final removal = removeBackground(
    source,
    tolerance: tolerance,
    removeLines: removeLines,
  );
  return (removal, looksLikeMockup(source.without(removal.removed)));
}

class _Step {
  const _Step({
    required this.source,
    required this.removal,
    required this.hasMoreBackground,
    required this.tolerance,
    required this.removeLines,
  });

  final ArtworkRaster source;
  final BackgroundRemoval removal;
  final bool hasMoreBackground;
  final int tolerance;
  final bool removeLines;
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
  }) async {
    final (removal, hasMore) = await compute(_remove, (
      source,
      tolerance,
      removeLines,
    ));
    await _add(
      _Step(
        source: source,
        removal: removal,
        hasMoreBackground: hasMore,
        tolerance: tolerance,
        removeLines: removeLines,
      ),
    );
  }

  Future<void> _add(_Step step) async {
    _steps.add(step);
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
      ),
    );
  }

  /// For a shirt photo on a solid background: the first pass takes the
  /// background, the next one takes the shirt.
  void _removeNextLayer() {
    final step = _steps.last;
    _run(
      () => _clear(
        step.source.without(step.removal.removed),
        tolerance: step.tolerance,
        removeLines: step.removeLines,
      ),
    );
  }

  void _undo() => _run(() async {
    _steps.removeLast();
    await _show();
  });

  void _eraseAt(Offset position, Size box) {
    final step = _steps.last;
    final art = step.source;
    final scale = art.width / box.width;
    final removed = erasePiece(
      art,
      step.removal.removed,
      (position.dx * scale).floor(),
      (position.dy * scale).floor(),
      reach: math.max(1, (10 * scale).round()),
    );
    if (removed == null) return;
    _run(
      () => _add(
        _Step(
          source: art,
          removal: (removed: removed, color: step.removal.color),
          hasMoreBackground: step.hasMoreBackground,
          tolerance: step.tolerance,
          removeLines: step.removeLines,
        ),
      ),
    );
  }

  void _use() => _run(() async {
    final step = _steps.last;
    final png = await step.source.without(step.removal.removed).toPng();
    if (!mounted) return;
    Navigator.of(
      context,
    ).pop((png: png, garmentColor: Color(0xFF000000 | step.removal.color)));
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
                'Only your graphic should remain. Tap any leftover piece to erase it.',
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
              else if (_steps.isNotEmpty && _steps.last.hasMoreBackground)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: ready ? _removeNextLayer : null,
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
                'Higher clears more shades of the shirt colour. Changing it brings erased pieces back.',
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
          onPressed: ready && !_isEmpty ? _use : null,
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
                  ? (tap) => _eraseAt(tap.localPosition, constraints.biggest)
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
