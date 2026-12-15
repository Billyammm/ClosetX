import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Decoded artwork, 4 bytes (RGBA) per pixel.
class ArtworkRaster {
  const ArtworkRaster(this.width, this.height, this.rgba);

  final int width;
  final int height;
  final Uint8List rgba;

  bool isVisible(int pixel) => rgba[pixel * 4 + 3] >= 128;

  /// A copy with every pixel marked in [removed] made transparent.
  ArtworkRaster without(Uint8List removed) {
    final result = Uint8List.fromList(rgba);
    for (var pixel = 0; pixel < removed.length; pixel++) {
      if (removed[pixel] != 0) {
        result.fillRange(pixel * 4, pixel * 4 + 4, 0);
      }
    }
    return ArtworkRaster(width, height, result);
  }

  Future<ui.Image> toImage() {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      width,
      height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  Future<Uint8List> toPng() async {
    final image = await toImage();
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }
}

Future<ArtworkRaster> decodeArtwork(Uint8List bytes, {int? maxWidth}) async {
  final codec = await ui.instantiateImageCodec(
    bytes,
    targetWidth: maxWidth,
    allowUpscaling: false,
  );
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      return ArtworkRaster(
        image.width,
        image.height,
        data!.buffer.asUint8List(),
      );
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

typedef _Rgb = (int, int, int);

/// Thickness of the blurry rim around a cut-out shape, in pixels.
int _rimWidth(ArtworkRaster art) =>
    math.max(2, (math.max(art.width, art.height) / 170).round());

void _forEachNeighbour(
  ArtworkRaster art,
  int pixel,
  void Function(int) visit, {
  bool diagonal = false,
}) {
  final x = pixel % art.width, y = pixel ~/ art.width;
  for (var dy = -1; dy <= 1; dy++) {
    for (var dx = -1; dx <= 1; dx++) {
      if (dx == 0 && dy == 0 || !diagonal && dx != 0 && dy != 0) continue;
      final nx = x + dx, ny = y + dy;
      if (nx < 0 || ny < 0 || nx >= art.width || ny >= art.height) continue;
      visit(ny * art.width + nx);
    }
  }
}

/// How far each visible pixel is from the outside (transparent pixels and the
/// image edge), counted up to [limit]. 0 means outside or further than that.
Uint8List _distanceFromOutside(ArtworkRaster art, int limit) {
  final distance = Uint8List(art.width * art.height);
  var ring = <int>[];
  for (var pixel = 0; pixel < distance.length; pixel++) {
    if (!art.isVisible(pixel)) continue;
    final x = pixel % art.width, y = pixel ~/ art.width;
    var outer = x == 0 || y == 0 || x == art.width - 1 || y == art.height - 1;
    if (!outer) {
      _forEachNeighbour(art, pixel, (next) {
        if (!art.isVisible(next)) outer = true;
      });
    }
    if (outer) {
      distance[pixel] = 1;
      ring.add(pixel);
    }
  }
  for (var step = 2; step <= limit; step++) {
    final next = <int>[];
    for (final pixel in ring) {
      _forEachNeighbour(art, pixel, (other) {
        if (distance[other] == 0 && art.isVisible(other)) {
          distance[other] = step;
          next.add(other);
        }
      });
    }
    ring = next;
  }
  return distance;
}

int _difference(ArtworkRaster art, int pixel, _Rgb color) {
  final i = pixel * 4;
  return math.max(
    (art.rgba[i] - color.$1).abs(),
    math.max(
      (art.rgba[i + 1] - color.$2).abs(),
      (art.rgba[i + 2] - color.$3).abs(),
    ),
  );
}

_Rgb _mostCommonColor(ArtworkRaster art, Iterable<int> pixels) {
  final counts = <int, List<int>>{};
  for (final pixel in pixels) {
    final i = pixel * 4;
    final r = art.rgba[i], g = art.rgba[i + 1], b = art.rgba[i + 2];
    final bucket = counts.putIfAbsent(
      (r >> 3) << 10 | (g >> 3) << 5 | b >> 3,
      () => [0, 0, 0, 0],
    );
    bucket[0] += r;
    bucket[1] += g;
    bucket[2] += b;
    bucket[3]++;
  }
  final top = counts.values.reduce((a, b) => b[3] > a[3] ? b : a);
  return (
    (top[0] / top[3]).round(),
    (top[1] / top[3]).round(),
    (top[2] / top[3]).round(),
  );
}

/// The background colour, found just inside the outer edge, and its share of
/// that edge.
(_Rgb, double)? _edgeColor(ArtworkRaster art, Uint8List distance, int rim) {
  final band = [
    for (var pixel = 0; pixel < distance.length; pixel++)
      if (distance[pixel] > rim) pixel,
  ];
  if (band.isEmpty) return null;
  final edge = _mostCommonColor(art, band);
  final share =
      band.where((p) => _difference(art, p, edge) <= 24).length / band.length;
  // The edge is often blurred or shaded: take the exact colour from everywhere.
  final color = _mostCommonColor(
    art,
    Iterable<int>.generate(
      distance.length,
    ).where((p) => art.isVisible(p) && _difference(art, p, edge) <= 24),
  );
  return (color, share);
}

/// Whether the artwork looks like a whole garment or a graphic on a solid
/// background, rather than a cut-out graphic. Only a hint: a solid badge logo
/// can look the same.
bool looksLikeMockup(ArtworkRaster art) => mockupPixel(art) != null;

/// A typical pixel of the garment or background that [looksLikeMockup] found,
/// or null when there is none.
int? mockupPixel(ArtworkRaster art) {
  final rim = _rimWidth(art);
  final edge = _edgeColor(art, _distanceFromOutside(art, rim * 3), rim);
  if (edge == null) return null;
  final (color, edgeShare) = edge;
  var visible = 0, same = 0, border = 0, best = 0, nearest = 256;
  for (var pixel = 0; pixel < art.width * art.height; pixel++) {
    if (!art.isVisible(pixel)) continue;
    visible++;
    final x = pixel % art.width, y = pixel ~/ art.width;
    if (x == 0 || y == 0 || x == art.width - 1 || y == art.height - 1) border++;
    final difference = _difference(art, pixel, color);
    if (difference <= 24) same++;
    if (difference < nearest) {
      nearest = difference;
      best = pixel;
    }
  }
  final found =
      visible >= art.width * art.height * 0.25 &&
      edgeShare >= 0.6 &&
      // A solid background counts even when the shirt on it fills most of it.
      (same >= visible * 0.5 || border >= (art.width + art.height) * 1.6);
  return found ? best : null;
}

/// Pixels to clear (1 = clear) and the background colour they had, as 0xRRGGBB.
typedef BackgroundRemoval = ({Uint8List removed, int color});

/// Clears the background colour inwards from the outer edge of the artwork.
///
/// [tolerance] is how far a colour channel may differ from the background.
/// [removeLines] also clears long thin leftovers: seams and hems drawn on
/// garment mockups. Thin lines in the real graphic can look the same.
/// [from] is a pixel of the background, for when the designer pointed at it.
BackgroundRemoval removeBackground(
  ArtworkRaster art, {
  required int tolerance,
  required bool removeLines,
  int? from,
}) {
  final count = art.width * art.height;
  final removed = Uint8List(count);
  final rim = _rimWidth(art);
  final distance = _distanceFromOutside(art, rim * 3);
  final color = from == null
      ? _edgeColor(art, distance, rim)?.$1
      : _shadeAt(art, from, tolerance);
  if (color == null) return (removed: removed, color: 0);

  final stack = <int>[];
  void clear(int pixel) {
    removed[pixel] = 1;
    stack.add(pixel);
  }

  if (from != null) clear(from);
  for (var pixel = 0; pixel < count; pixel++) {
    // The rim of a cut-out shape is blended with what was behind it, so it
    // never matches the background colour. Start just inside it, or further in
    // for a tapped shirt: a thick outline would hide a sleeve behind its seam.
    if (distance[pixel] > 0 &&
        (from != null || distance[pixel] <= rim + 1) &&
        _difference(art, pixel, color) <= tolerance) {
      clear(pixel);
    }
  }
  while (stack.isNotEmpty) {
    _forEachNeighbour(art, stack.removeLast(), (next) {
      if (removed[next] == 0 &&
          art.isVisible(next) &&
          _difference(art, next, color) <= tolerance) {
        clear(next);
      }
    });
  }
  for (var pixel = 0; pixel < count; pixel++) {
    // The 3D view never draws see-through pixels, so clear those too.
    if (distance[pixel] > 0 && distance[pixel] <= rim ||
        !art.isVisible(pixel)) {
      removed[pixel] = 1;
    }
  }

  final side = math.max(art.width, art.height);
  final seen = Uint8List(count);
  for (var pixel = 0; pixel < count; pixel++) {
    if (seen[pixel] != 0 || removed[pixel] != 0) continue;
    final piece = _pieceAt(art, removed, pixel, seen);
    // Fabric noise and faint grid dots that the fill stepped around.
    final isSpeck =
        piece.length < rim * rim * 4 &&
        piece.every((p) => _difference(art, p, color) <= tolerance * 2);
    // Bits of the shirt's drawn outline, left once the shirt itself is gone.
    final isOutline = from != null && piece.every((p) => distance[p] > 0);
    if (isSpeck ||
        isOutline ||
        removeLines && _isLongThin(art, piece, side, rim)) {
      for (final p in piece) {
        removed[p] = 1;
      }
    }
  }
  return (removed: removed, color: color.$1 << 16 | color.$2 << 8 | color.$3);
}

/// Cuts off the empty margins. The result keeps the proportions of [art] and has
/// the graphic in its middle, because the garment stretches any image to its
/// print box. [size] is its share of the old size, and the centre is where it
/// was, both from 0 to 1.
({ArtworkRaster art, double size, double centerX, double centerY}) trimMargins(
  ArtworkRaster art,
) {
  var left = art.width, right = -1, top = art.height, bottom = -1;
  for (var pixel = 0; pixel < art.width * art.height; pixel++) {
    if (!art.isVisible(pixel)) continue;
    final x = pixel % art.width, y = pixel ~/ art.width;
    left = math.min(left, x);
    right = math.max(right, x);
    top = math.min(top, y);
    bottom = y;
  }
  if (right < 0) return (art: art, size: 1, centerX: 0.5, centerY: 0.5);
  final size = math.max(
    (right - left + 1) / art.width,
    (bottom - top + 1) / art.height,
  );
  final width = (art.width * size).ceil(), height = (art.height * size).ceil();
  final startX = (left + right + 1 - width) ~/ 2;
  final startY = (top + bottom + 1 - height) ~/ 2;
  final result = Uint8List(width * height * 4);
  for (var y = top; y <= bottom; y++) {
    final from = (y * art.width + left) * 4;
    result.setRange(
      ((y - startY) * width + left - startX) * 4,
      ((y - startY) * width + right + 1 - startX) * 4,
      art.rgba,
      from,
    );
  }
  return (
    art: ArtworkRaster(width, height, result),
    size: size,
    centerX: (startX + width / 2) / art.width,
    centerY: (startY + height / 2) / art.height,
  );
}

/// The most common shade near [pixel], so one noisy pixel does not decide it.
_Rgb _shadeAt(ArtworkRaster art, int pixel, int tolerance) {
  final i = pixel * 4;
  final tapped = (art.rgba[i], art.rgba[i + 1], art.rgba[i + 2]);
  return _mostCommonColor(
    art,
    Iterable<int>.generate(art.width * art.height).where(
      (p) => art.isVisible(p) && _difference(art, p, tapped) <= tolerance,
    ),
  );
}

bool _isLongThin(ArtworkRaster art, List<int> piece, int side, int rim) {
  var left = art.width, right = 0, top = art.height, bottom = 0;
  for (final pixel in piece) {
    final x = pixel % art.width, y = pixel ~/ art.width;
    left = math.min(left, x);
    right = math.max(right, x);
    top = math.min(top, y);
    bottom = math.max(bottom, y);
  }
  final width = right - left + 1, height = bottom - top + 1;
  final length = math.sqrt(width * width + height * height);
  final thickness = piece.length / length;
  // Drawn seams span at least 16% of real mockups. Shorter pieces are often
  // small words whose letters touch.
  return length > side * 0.14 && thickness < math.max(rim * 1.6, length * 0.04);
}

/// Every remaining pixel connected to [start].
List<int> _pieceAt(
  ArtworkRaster art,
  Uint8List removed,
  int start,
  Uint8List seen,
) {
  final piece = [start];
  seen[start] = 1;
  for (var i = 0; i < piece.length; i++) {
    _forEachNeighbour(art, piece[i], diagonal: true, (next) {
      if (seen[next] == 0 && removed[next] == 0 && art.isVisible(next)) {
        seen[next] = 1;
        piece.add(next);
      }
    });
  }
  return piece;
}

/// The remaining pixel nearest to ([x], [y]) within [reach] pixels, if any.
int? nearestPixel(
  ArtworkRaster art,
  Uint8List removed,
  int x,
  int y, {
  int reach = 0,
}) {
  int? start;
  var nearest = reach * reach + 1;
  for (
    var ny = math.max(0, y - reach);
    ny <= math.min(art.height - 1, y + reach);
    ny++
  ) {
    for (
      var nx = math.max(0, x - reach);
      nx <= math.min(art.width - 1, x + reach);
      nx++
    ) {
      final pixel = ny * art.width + nx;
      final away = (nx - x) * (nx - x) + (ny - y) * (ny - y);
      if (away < nearest && removed[pixel] == 0 && art.isVisible(pixel)) {
        nearest = away;
        start = pixel;
      }
    }
  }
  return start;
}

/// Erases what the designer tapped, at [start]. A small leftover goes whole. On
/// anything bigger, such as the shirt, only the tapped colour goes, so a logo
/// on it stays. Returns the new mask, and the colour when it was the second.
({Uint8List removed, int? color}) eraseAt(
  ArtworkRaster art,
  Uint8List removed,
  int start, {
  required int tolerance,
  required bool removeLines,
}) {
  final piece = _pieceAt(art, removed, start, Uint8List(removed.length));
  final result = Uint8List.fromList(removed);
  if (piece.length < removed.length * 0.03) {
    for (final pixel in piece) {
      result[pixel] = 1;
    }
    return (removed: result, color: null);
  }
  final others = Uint8List(removed.length)..fillRange(0, removed.length, 1);
  for (final pixel in piece) {
    others[pixel] = 0;
  }
  final removal = removeBackground(
    art.without(others),
    tolerance: tolerance,
    removeLines: removeLines,
    from: start,
  );
  for (final pixel in piece) {
    result[pixel] = removal.removed[pixel];
  }
  return (removed: result, color: removal.color);
}
