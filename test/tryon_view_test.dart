import 'dart:io';

import 'package:closetx/models/garment.dart';
import 'package:closetx/screens/tryon_screen.dart';
import 'package:closetx/widgets/tryon_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const garment = Garment(
    id: 'supabase:design-id',
    name: 'Studio shirt',
    designer: 'ClosetX Designer',
    price: 500,
    category: 'T-Shirts',
    imageUrl: 'https://example.com/thumbnail.png',
    frontImageUrl: 'https://example.com/front.png',
    backImageUrl: 'https://example.com/back.png',
    shirtColorHex: '#F2F2F2',
    color: Colors.white,
    impact: 'Ready for 3D try-on',
    description: 'A designer shirt.',
  );

  test('designer 3D preview uses the design artwork', () {
    final uri = Uri.parse(tryOnPageUrlFor(garment, TryOnMode.viewer3d));

    expect(uri.path, 'tryon/index.html');
    expect(uri.queryParameters['mode'], '3d');
    expect(uri.queryParameters['front'], 'https://example.com/front.png');
    expect(uri.queryParameters['back'], 'https://example.com/back.png');
    expect(uri.queryParameters['color'], '#F2F2F2');
  });

  test('designer camera try-on opens camera mode for the design', () {
    final uri = Uri.parse(tryOnPageUrlFor(garment, TryOnMode.camera));

    expect(uri.queryParameters['mode'], 'camera');
    expect(uri.queryParameters['front'], 'https://example.com/front.png');
    expect(uri.queryParameters['back'], 'https://example.com/back.png');
  });

  test('missing saved shirt color is left for the viewer artwork sampler', () {
    final uri = Uri.parse(
      tryOnPageUrl(
        mode: TryOnMode.viewer3d,
        frontImageUrl: 'https://example.com/front.png',
        backImageUrl: 'https://example.com/back.png',
      ),
    );

    expect(uri.queryParameters.containsKey('color'), isFalse);
  });

  test('upload preview can hold the front view for fit adjustments', () {
    final uri = Uri.parse(
      tryOnPageUrl(mode: TryOnMode.viewer3d, autoRotate: false),
    );

    expect(uri.queryParameters['autoRotate'], 'false');
  });

  test('saved artwork fit adjustments are included in the try-on URL', () {
    const adjustedGarment = Garment(
      id: 'supabase:adjusted-design-id',
      name: 'Adjusted shirt',
      designer: 'ClosetX Designer',
      price: 500,
      category: 'T-Shirts',
      imageUrl: 'https://example.com/thumbnail.png',
      frontImageUrl: 'https://example.com/front.png',
      backImageUrl: 'https://example.com/back.png',
      shirtColorHex: '#F2F2F2',
      color: Colors.white,
      impact: 'Ready for 3D try-on',
      description: 'A designer shirt.',
      frontPrintAdjustment: PrintFitAdjustment(
        scale: 1.4,
        offsetX: 0.1,
        offsetY: -0.2,
      ),
      backPrintAdjustment: PrintFitAdjustment(
        scale: 0.8,
        offsetX: -0.1,
        offsetY: 0.15,
      ),
    );
    final uri = Uri.parse(tryOnPageUrlFor(adjustedGarment, TryOnMode.viewer3d));

    expect(uri.queryParameters['frontScale'], '1.4');
    expect(uri.queryParameters['frontOffsetX'], '0.1');
    expect(uri.queryParameters['frontOffsetY'], '-0.2');
    expect(uri.queryParameters['backScale'], '0.8');
    expect(uri.queryParameters['backOffsetX'], '-0.1');
    expect(uri.queryParameters['backOffsetY'], '0.15');
  });

  testWidgets('try-on screen forwards saved artwork placement to the viewer', (
    tester,
  ) async {
    const adjustedGarment = Garment(
      id: 'supabase:adjusted-screen-design-id',
      name: 'Adjusted shirt',
      designer: 'ClosetX Designer',
      price: 500,
      category: 'T-Shirts',
      imageUrl: 'https://example.com/thumbnail.png',
      frontImageUrl: 'https://example.com/front.png',
      backImageUrl: 'https://example.com/back.png',
      color: Colors.white,
      impact: 'Ready for 3D try-on',
      description: 'A designer shirt.',
      frontPrintAdjustment: PrintFitAdjustment(
        scale: 1.4,
        offsetX: 0.1,
        offsetY: -0.2,
      ),
      backPrintAdjustment: PrintFitAdjustment(
        scale: 0.8,
        offsetX: -0.1,
        offsetY: 0.15,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(home: TryOnScreen(garment: adjustedGarment)),
    );

    final viewer = tester.widget<TryOnView>(find.byType(TryOnView));
    expect(viewer.frontAdjustment, adjustedGarment.frontPrintAdjustment);
    expect(viewer.backAdjustment, adjustedGarment.backPrintAdjustment);
  });

  testWidgets('try-on opens at the given size, within S to XL', (tester) async {
    for (final mode in TryOnMode.values) {
      for (final (given, opened) in [
        ('XS', 'S'),
        ('S', 'S'),
        ('M', 'M'),
        ('L', 'L'),
        ('XL', 'XL'),
        ('XXL', 'XL'),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            home: TryOnScreen(
              key: UniqueKey(),
              garment: garment,
              initialMode: mode,
              initialSize: given,
            ),
          ),
        );
        final viewer = tester.widget<TryOnView>(find.byType(TryOnView));
        expect(viewer.size, opened, reason: '$given $mode');
      }
    }
  });

  test('live preview update serializes fit and shirt colour changes', () {
    final script = tryOnDesignMessage(
      source: Uri.parse(
        tryOnPageUrl(
          mode: TryOnMode.viewer3d,
          frontImageUrl: 'https://example.com/front.png',
          backImageUrl: 'https://example.com/back.png',
        ),
      ),
      shirtColorHex: '#123ABC',
      frontAdjustment: const PrintFitAdjustment(
        scale: 1.5,
        offsetX: 0.2,
        offsetY: -0.1,
      ),
      backAdjustment: const PrintFitAdjustment(),
    );

    expect(script, contains('"type":"closetx:design"'));
    expect(script, contains('"color":"#123ABC"'));
    expect(script, contains('"front":"https://example.com/front.png"'));
    expect(script, contains('"scale":1.5'));
    expect(script, contains('"offsetY":-0.1'));
    expect(script, contains('window.location.origin'));
  });

  test(
    'live preview keeps a saved URL color when no widget color is supplied',
    () {
      final source = Uri.parse(
        tryOnPageUrl(
          mode: TryOnMode.camera,
          frontImageUrl: 'https://example.com/front.png',
          shirtColorHex: '#123ABC',
        ),
      );
      final script = tryOnDesignMessage(
        source: source,
        frontAdjustment: const PrintFitAdjustment(),
        backAdjustment: const PrintFitAdjustment(),
      );

      expect(script, contains('"color":"#123ABC"'));
    },
  );

  test('every garment opens its model, in 3D and on camera', () {
    Garment design(String template, String gender) => Garment(
      id: 'supabase:crop-top-id',
      name: 'Studio crop top',
      designer: 'ClosetX Designer',
      price: 500,
      category: 'Crop Tops',
      imageUrl: 'https://example.com/thumbnail.png',
      color: Colors.white,
      impact: 'Ready for 3D try-on',
      description: 'A designer crop top.',
      garmentTemplate: template,
      genderTarget: gender,
    );

    for (final mode in TryOnMode.values) {
      for (final (template, gender, model) in [
        ('crop_top', 'women', 'crop_top_women.glb'),
        // Only older app versions can still create these two.
        ('crop_top', 'men', 'crop_top_women.glb'),
        ('crop_top', 'unisex', 'crop_top_women.glb'),
        ('tshirt', 'women', 'shirt.glb'),
        ('polo', 'men', 'polo.glb'),
        ('button_down_polo', 'unisex', 'button_down_polo.glb'),
        ('hoodie', 'women', 'hoodie.glb'),
        ('dress', 'women', 'dress.glb'),
        ('dress_sleeveless', 'women', 'dress_sleeveless.glb'),
      ]) {
        final uri = Uri.parse(tryOnPageUrlFor(design(template, gender), mode));
        expect(
          uri.queryParameters['model'],
          model,
          reason: '$template $gender',
        );
      }
    }
  });

  test('gowns are sleeveless dresses told apart by their category', () {
    for (final (template, category, model) in [
      ('dress_sleeveless', 'Slim Gowns', 'gown_slim.glb'),
      ('dress_sleeveless', 'Flared Gowns', 'gown_flared.glb'),
      ('dress_sleeveless', 'Dresses', 'dress_sleeveless.glb'),
      ('dress_sleeveless', 'Skirts', 'dress_sleeveless.glb'),
      ('dress', 'Slim Gowns', 'dress.glb'),
      ('tshirt', 'Flared Gowns', 'shirt.glb'),
    ]) {
      expect(
        Garment.modelFileNameFor(template, category),
        model,
        reason: '$template $category',
      );
    }
    for (final option in availableGarmentModels) {
      expect(
        Garment.modelFileNameFor(option.savedTemplate, option.defaultCategory),
        switch (option.template) {
          'tshirt' => 'shirt.glb',
          'crop_top' => 'crop_top_women.glb',
          final template => '$template.glb',
        },
      );
    }
  });

  test('the form and the page agree on the fabric repeat', () {
    final page = File('web/tryon/index.html').readAsStringSync();
    expect(page, contains('const FABRIC_TILE = ${fabricTileCm / 100};'));
  });

  test('every model the app can open is bundled and known to the page', () {
    final page = File('web/tryon/index.html').readAsStringSync();
    for (final option in availableGarmentModels) {
      final model = Garment.modelFileNameFor(
        option.savedTemplate,
        option.defaultCategory,
      );
      expect(File('web/tryon/$model').existsSync(), isTrue, reason: model);
      expect(page, contains("'$model': {"), reason: model);
    }
  });
}
