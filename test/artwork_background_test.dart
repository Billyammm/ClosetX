import 'dart:typed_data';

import 'package:closetx/utils/artwork_background.dart';
import 'package:closetx/widgets/artwork_background_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/shirt_mockup.dart';

bool _kept(ArtworkRaster art, Uint8List removed, int x, int y) =>
    removed[y * art.width + x] == 0;

/// Whether the trimmed [cleaned] image shows this point of the 200 px original.
bool _shows(ArtworkRaster cleaned, CleanedArtwork result, int x, int y) {
  final left = (result.centerX * 200 - cleaned.width / 2).round();
  final top = (result.centerY * 200 - cleaned.height / 2).round();
  return cleaned.isVisible((y - top) * cleaned.width + x - left);
}

void main() {
  group('mockup detection', () {
    test('finds a shirt on a transparent or solid background', () {
      expect(looksLikeMockup(shirtMockup()), isTrue);
      expect(looksLikeMockup(shirtMockup(surround: 0xFFFFFF)), isTrue);
    });

    test('leaves cut-out graphics and full-bleed pictures alone', () {
      final graphic = blankArt()..fill(80, 70, 40, 30, 0xFFFFFF);
      expect(looksLikeMockup(graphic.raster), isFalse);

      final picture = blankArt();
      for (var y = 0; y < 200; y++) {
        for (var x = 0; x < 200; x++) {
          picture.fill(x, y, 1, 1, x << 16 | y << 8 | (x + y) ~/ 2);
        }
      }
      expect(looksLikeMockup(picture.raster), isFalse);
      expect(looksLikeMockup(blankArt().raster), isFalse);
    });
  });

  group('background removal', () {
    test('keeps the graphic and reports the fabric colour', () {
      final art = shirtMockup();
      final result = removeBackground(art, tolerance: 20, removeLines: true);

      expect(result.color, mockupFabric);
      expect(_kept(art, result.removed, 25, 150), isFalse, reason: 'fabric');
      expect(_kept(art, result.removed, 20, 100), isFalse, reason: 'outline');
      expect(_kept(art, result.removed, 100, 170), isFalse, reason: 'seam');
      expect(_kept(art, result.removed, 100, 85), isTrue, reason: 'logo');
      expect(_kept(art, result.removed, 101, 131), isTrue, reason: 'small dot');
      expect(_kept(art, result.removed, 70, 151), isTrue, reason: 'word');

      final cleaned = art.without(result.removed);
      expect(cleaned.isVisible(150 * 200 + 25), isFalse);
      expect(cleaned.isVisible(85 * 200 + 100), isTrue);
      expect(looksLikeMockup(cleaned), isFalse);
    });

    test('keeps thin lines when asked to', () {
      final art = shirtMockup();
      final result = removeBackground(art, tolerance: 20, removeLines: false);
      expect(_kept(art, result.removed, 100, 170), isTrue);
      expect(_kept(art, result.removed, 25, 150), isFalse);
    });

    test('a second pass removes a shirt photographed on white', () {
      final art = shirtMockup(surround: 0xFFFFFF);
      final first = removeBackground(art, tolerance: 20, removeLines: true);
      expect(first.color, 0xFFFFFF);
      expect(_kept(art, first.removed, 5, 5), isFalse);
      expect(_kept(art, first.removed, 100, 85), isTrue);

      final shirt = art.without(first.removed);
      expect(looksLikeMockup(shirt), isTrue);
      final second = removeBackground(shirt, tolerance: 20, removeLines: true);
      expect(second.color, mockupFabric);
      expect(_kept(shirt, second.removed, 100, 85), isTrue);
      expect(_kept(shirt, second.removed, 25, 150), isFalse);
    });

    test('an empty image stays empty', () {
      final art = blankArt().raster;
      final result = removeBackground(art, tolerance: 20, removeLines: true);
      expect(looksLikeMockup(art.without(result.removed)), isFalse);
    });

    test('erases only the tapped piece', () {
      final art = shirtMockup();
      final removed = removeBackground(
        art,
        tolerance: 20,
        removeLines: true,
      ).removed;

      expect(nearestPixel(art, removed, 5, 5), isNull);
      final dot = nearestPixel(art, removed, 104, 131, reach: 4)!;
      final (removed: erased, :color) = eraseAt(
        art,
        removed,
        dot,
        tolerance: 20,
        removeLines: true,
      );
      expect(color, isNull, reason: 'a leftover is not the garment colour');
      expect(_kept(art, erased, 101, 131), isFalse, reason: 'nearest piece');
      expect(_kept(art, erased, 100, 85), isTrue);
      expect(_kept(art, removed, 101, 131), isTrue, reason: 'undo needs this');
    });

    test('tapping a black shirt clears every panel and keeps the logo', () {
      final art = blackShirtOnGrid();
      for (final tolerance in [30, 60, 100]) {
        final first = removeBackground(
          art,
          tolerance: tolerance,
          removeLines: true,
        );
        expect(_kept(art, first.removed, 100, 150), isTrue, reason: 'body');
        final (:removed, :color) = eraseAt(
          art,
          first.removed,
          150 * 200 + 100,
          tolerance: tolerance,
          removeLines: true,
        );
        expect(color, 0x000000);
        // Only the 40 x 30 logo is left: no body, sleeve, seam or grid.
        expect(_kept(art, removed, 100, 85), isTrue);
        expect(removed.where((p) => p == 0).length, 40 * 30);
      }
    });
  });

  group('trimming', () {
    test('keeps the proportions and centres the graphic', () {
      final art = TestArt(ArtworkRaster(200, 100, Uint8List(200 * 100 * 4)))
        ..fill(0, 10, 20, 40, 0xFF0000);
      final trim = trimMargins(art.raster);
      expect((trim.art.width, trim.art.height), (80, 40));
      expect((trim.size, trim.centerX, trim.centerY), (0.4, 0.05, 0.3));
      expect(
        [
          for (final x in [29, 30, 49, 50]) trim.art.isVisible(39 * 80 + x),
        ],
        [false, true, true, false],
      );
    });

    test('leaves an empty image and a full one alone', () {
      expect(trimMargins(blankArt().raster).size, 1);
      final full = blankArt()..fill(0, 0, 200, 200, 0x00FF00);
      final trim = trimMargins(full.raster);
      expect((trim.art.width, trim.size, trim.centerX), (200, 1, 0.5));
      expect(trim.art.rgba, full.raster.rgba);
    });
  });

  testWidgets('Use graphic asks first when the shirt is still there', (
    tester,
  ) async {
    final art = shirtMockup(surround: 0xFFFFFF);
    final png = (await tester.runAsync(art.toPng))!;
    CleanedArtwork? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                result = await showArtworkBackgroundDialog(context, png),
            child: const Text('open'),
          ),
        ),
      ),
    );
    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await settleArtwork(tester);
    }

    final warning = find.text('The shirt is still in this image');
    await tap('open');
    await tap('Use graphic');
    expect(warning, findsOneWidget);
    await tap('Remove it');
    expect(warning, findsNothing);
    expect(result, isNull, reason: 'the designer sees the result first');

    await tap('Use graphic');
    expect(warning, findsNothing);
    expect(result!.garmentColor, const Color(0xFF000000 | mockupFabric));
    var cleaned = (await tester.runAsync(() => decodeArtwork(result!.png)))!;
    expect(_shows(cleaned, result!, 100, 85), isTrue, reason: 'logo');
    expect(_shows(cleaned, result!, 65, 85), isFalse, reason: 'shirt');

    await tap('open');
    await tap('Use graphic');
    await tap('Use anyway');
    cleaned = (await tester.runAsync(() => decodeArtwork(result!.png)))!;
    expect(_shows(cleaned, result!, 25, 150), isTrue, reason: 'shirt kept');
  });

  testWidgets('dialog erases on tap, undoes, and returns the result', (
    tester,
  ) async {
    final png = (await tester.runAsync(shirtMockup().toPng))!;
    CleanedArtwork? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                result = await showArtworkBackgroundDialog(context, png),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settleArtwork(tester);

    bool enabled(String label) => tester
        .widget<ButtonStyleButton>(
          find.ancestor(
            of: find.text(label),
            matching: find.bySubtype<ButtonStyleButton>(),
          ),
        )
        .enabled;
    expect(enabled('Undo'), isFalse);
    expect(enabled('Use graphic'), isTrue);

    // Tap the logo (100, 85 of 200) the dot and the word: nothing is left.
    final preview = find.byKey(const ValueKey('artwork_background_preview'));
    final box = tester.getRect(preview);
    Future<void> tapArt(double x, double y) async {
      await tester.tapAt(
        box.topLeft + Offset(x / 200 * box.width, y / 200 * box.height),
      );
      await settleArtwork(tester);
    }

    await tapArt(100, 85);
    await tapArt(101, 131);
    await tapArt(70, 151);
    expect(find.textContaining('Nothing is left'), findsOneWidget);
    expect(enabled('Use graphic'), isFalse);

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Undo'));
      await settleArtwork(tester);
    }
    expect(enabled('Undo'), isFalse);

    // A tap is applied again when a setting changes.
    await tapArt(101, 131);
    await tester.ensureVisible(find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await settleArtwork(tester);

    await tester.tap(find.text('Use graphic'));
    await settleArtwork(tester);
    expect(result!.garmentColor, const Color(0xFF000000 | mockupFabric));
    final cleaned = (await tester.runAsync(() => decodeArtwork(result!.png)))!;
    expect(cleaned.width, lessThan(200), reason: 'trimmed');
    expect(cleaned.width, cleaned.height, reason: 'proportions kept');
    expect(_shows(cleaned, result!, 100, 85), isTrue);
    expect(_shows(cleaned, result!, 40, 150), isFalse);
    expect(_shows(cleaned, result!, 100, 170), isTrue, reason: 'lines kept');
    expect(_shows(cleaned, result!, 101, 131), isFalse, reason: 'tapped');
  });
}
