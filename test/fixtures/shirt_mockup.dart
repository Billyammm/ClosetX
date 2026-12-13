import 'dart:typed_data';

import 'package:closetx/utils/artwork_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const mockupFabric = 0x102030;

class TestArt {
  TestArt(this.raster);

  final ArtworkRaster raster;

  void fill(int left, int top, int width, int height, int rgb) {
    for (var y = top; y < top + height; y++) {
      for (var x = left; x < left + width; x++) {
        raster.rgba.setAll((y * raster.width + x) * 4, [
          rgb >> 16 & 255,
          rgb >> 8 & 255,
          rgb & 255,
          255,
        ]);
      }
    }
  }
}

TestArt blankArt() =>
    TestArt(ArtworkRaster(200, 200, Uint8List(200 * 200 * 4)));

/// A 160 px shirt shape with a logo, a small dot, a word whose
/// letters touch, and a drawn hem line.
ArtworkRaster shirtMockup({int? surround}) {
  final art = blankArt();
  if (surround != null) art.fill(0, 0, 200, 200, surround);
  art
    ..fill(20, 20, 160, 160, mockupFabric)
    ..fill(80, 70, 40, 30, 0xFFFFFF)
    ..fill(100, 130, 4, 4, 0xFF8000)
    ..fill(60, 150, 20, 2, 0xFFFFFF)
    ..fill(26, 170, 148, 1, 0x909090);
  return art.raster;
}

/// Image decoding and background work need real time to finish: waits for
/// [until] to appear, or for the spinner to go.
Future<void> settleArtwork(WidgetTester tester, {Finder? until}) async {
  await tester.pump();
  for (var i = 0; i < 100; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    if (until != null
        ? until.evaluate().isNotEmpty
        : i > 2 && find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      return;
    }
  }
}
