import 'package:flutter/material.dart';

import '../data/closetx_repository.dart';
import '../models/garment.dart';
import '../theme.dart';
import '../widgets/tryon_view.dart';

class TryOnScreen extends StatefulWidget {
  const TryOnScreen({
    required this.garment,
    this.initialMode = TryOnMode.viewer3d,
    this.initialSize = 'M',
    this.frontArtwork,
    this.backArtwork,
    super.key,
  });

  final Garment garment;
  final TryOnMode initialMode;

  /// Try-on has S to XL only, so XS opens as S and XXL as XL.
  final String initialSize;

  /// Artwork that is not uploaded yet. The Android view serves it to the page.
  final DesignImage? frontArtwork;
  final DesignImage? backArtwork;

  @override
  State<TryOnScreen> createState() => _TryOnScreenState();
}

class _TryOnScreenState extends State<TryOnScreen> {
  late TryOnMode _mode = widget.initialMode;
  late String _selectedSize = switch (widget.initialSize) {
    'XS' => 'S',
    'XXL' => 'XL',
    final size => size,
  };

  @override
  Widget build(BuildContext context) {
    final isCamera = _mode == TryOnMode.camera;
    final background = isCamera ? const Color(0xFF24231F) : paper;
    final foreground = isCamera ? Colors.white : ink;

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        foregroundColor: foreground,
        titleTextStyle: TextStyle(
          color: foreground,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
        title: Text(
          widget.garment.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: SegmentedButton<TryOnMode>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                foregroundColor: foreground,
                selectedForegroundColor: ink,
                selectedBackgroundColor: sage,
                side: BorderSide(color: isCamera ? Colors.white38 : line),
              ),
              segments: const [
                ButtonSegment(
                  value: TryOnMode.viewer3d,
                  icon: Icon(Icons.view_in_ar_outlined),
                  label: Text('3D view'),
                ),
                ButtonSegment(
                  value: TryOnMode.camera,
                  icon: Icon(Icons.camera_alt_outlined),
                  label: Text('Try on'),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (selection) =>
                  setState(() => _mode = selection.first),
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: TryOnView(
                    src: tryOnPageUrlFor(widget.garment, _mode),
                    shirtColorHex: widget.garment.shirtColorHex,
                    frontAdjustment: widget.garment.frontPrintAdjustment,
                    backAdjustment: widget.garment.backPrintAdjustment,
                    frontArtworkBytes: widget.frontArtwork?.bytes,
                    frontArtworkMimeType: widget.frontArtwork?.mimeType,
                    backArtworkBytes: widget.backArtwork?.bytes,
                    backArtworkMimeType: widget.backArtwork?.mimeType,
                    size: _selectedSize,
                  ),
                ),
                Positioned(
                  bottom: 20,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Material(
                      color: Colors.white,
                      elevation: 5,
                      borderRadius: BorderRadius.circular(28),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: SegmentedButton<String>(
                          showSelectedIcon: false,
                          style: SegmentedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            foregroundColor: ink,
                            selectedForegroundColor: Colors.white,
                            selectedBackgroundColor: ink,
                            side: BorderSide.none,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                          ),
                          segments: const [
                            ButtonSegment(value: 'S', label: Text('S')),
                            ButtonSegment(value: 'M', label: Text('M')),
                            ButtonSegment(value: 'L', label: Text('L')),
                            ButtonSegment(value: 'XL', label: Text('XL')),
                          ],
                          selected: {_selectedSize},
                          onSelectionChanged: (selection) =>
                              setState(() => _selectedSize = selection.first),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
