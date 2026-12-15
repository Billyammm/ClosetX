import 'dart:typed_data';

import 'package:closetx/utils/artwork_background.dart';
import 'package:closetx/widgets/artwork_background_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/shirt_mockup.dart';

bool _kept(ArtworkRaster art, Uint8List removed, int x, int y) =>
    removed[y * art.width + x] == 0;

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
    expect(cleaned.isVisible(85 * 200 + 100), isTrue, reason: 'logo');
    expect(cleaned.isVisible(150 * 200 + 25), isFalse, reason: 'shirt');

    await tap('open');
    await tap('Use graphic');
    await tap('Use anyway');
    cleaned = (await tester.runAsync(() => decodeArtwork(result!.png)))!;
    expect(cleaned.isVisible(150 * 200 + 25), isTrue, reason: 'shirt kept');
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
    expect((cleaned.width, cleaned.height), (200, 200), reason: 'not cropped');
    expect(cleaned.isVisible(85 * 200 + 100), isTrue);
    expect(cleaned.isVisible(150 * 200 + 25), isFalse);
    expect(cleaned.isVisible(170 * 200 + 100), isTrue, reason: 'lines kept');
    expect(cleaned.isVisible(131 * 200 + 101), isFalse, reason: 'tapped');
  });
}
