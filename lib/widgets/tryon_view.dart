import 'dart:convert';

import '../models/garment.dart';

export 'tryon_view_stub.dart'
    if (dart.library.js_interop) 'tryon_view_web.dart';

/// Whether the try-on page shows the 3D viewer or the live camera.
enum TryOnMode { viewer3d, camera }

/// Returns JavaScript that sends a design change to the open try-on page.
///
/// Values left `null` are taken from the query string of [source], the page's
/// current URL. The page swaps the garment only if the model changed.
String tryOnDesignMessage({
  required Uri source,
  String? shirtColorHex,
  required PrintFitAdjustment frontAdjustment,
  required PrintFitAdjustment backAdjustment,
  String? modelFileName,
  String? patternMode,
  String? size,
}) {
  return '''
window.postMessage(${jsonEncode({
    'type': 'closetx:design',
    'front': source.queryParameters['front'],
    'back': source.queryParameters['back'],
    'color': shirtColorHex ?? source.queryParameters['color'],
    'model': modelFileName ?? source.queryParameters['model'] ?? 'shirt.glb',
    'patternMode': patternMode ?? source.queryParameters['patternMode'] ?? 'chest_graphic',
    'size': size ?? source.queryParameters['size'] ?? 'M',
    'frontAdjustment': {'scale': frontAdjustment.scale, 'offsetX': frontAdjustment.offsetX, 'offsetY': frontAdjustment.offsetY},
    'backAdjustment': {'scale': backAdjustment.scale, 'offsetX': backAdjustment.offsetX, 'offsetY': backAdjustment.offsetY},
  })}, window.location.origin);
''';
}

/// Returns the URL of the bundled three.js / MediaPipe page in `web/tryon/`.
///
/// [modelFileName] comes from [Garment.modelFileNameFor]; the page opens
/// `shirt.glb` for a name it does not know or cannot load. [shirtColorHex] is
/// `#RRGGBB`, and [size] is `S`, `M`, `L` or `XL`.
///
/// The artwork URLs must be readable without signing in, because the page sends
/// no session. Storage bucket `design-images` is public for this reason.
String tryOnPageUrl({
  required TryOnMode mode,
  String? frontImageUrl,
  String? backImageUrl,
  String? shirtColorHex,
  PrintFitAdjustment frontAdjustment = const PrintFitAdjustment(),
  PrintFitAdjustment backAdjustment = const PrintFitAdjustment(),
  String modelFileName = 'shirt.glb',
  String patternMode = 'chest_graphic',
  String size = 'M',
  bool autoRotate = true,
}) {
  return Uri(
    path: 'tryon/index.html',
    queryParameters: {
      'mode': mode == TryOnMode.camera ? 'camera' : '3d',
      'autoRotate': '$autoRotate',
      'model': modelFileName,
      'patternMode': patternMode,
      'size': size,
      'front': ?frontImageUrl,
      'back': ?backImageUrl,
      'color': ?shirtColorHex,
      'frontScale': '${frontAdjustment.scale}',
      'frontOffsetX': '${frontAdjustment.offsetX}',
      'frontOffsetY': '${frontAdjustment.offsetY}',
      'backScale': '${backAdjustment.scale}',
      'backOffsetX': '${backAdjustment.offsetX}',
      'backOffsetY': '${backAdjustment.offsetY}',
    },
  ).toString();
}

/// Returns the try-on page URL for a saved [garment], at size M.
String tryOnPageUrlFor(Garment garment, TryOnMode mode) => tryOnPageUrl(
  mode: mode,
  frontImageUrl: garment.frontArtworkUrl,
  backImageUrl: garment.backImageUrl,
  shirtColorHex: garment.shirtColorHex,
  frontAdjustment: garment.frontPrintAdjustment,
  backAdjustment: garment.backPrintAdjustment,
  modelFileName: garment.modelFileName,
  patternMode: garment.patternMode,
);
