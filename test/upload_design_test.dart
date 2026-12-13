import 'dart:io';

import 'package:closetx/models/garment.dart';
import 'package:closetx/screens/account_screens.dart';
import 'package:closetx/widgets/tryon_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/shirt_mockup.dart';

void main() {
  test('availableGarmentModels includes T-Shirt and Crop Top', () {
    expect(
      availableGarmentModels.map((model) => model.template),
      containsAll(<String>['tshirt', 'crop_top']),
    );
  });

  testWidgets('designer can switch 3D garment model from the upload menu', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: UploadDesignScreen()));
    await tester.pumpAndSettle();

    expect(find.text('3D garment model'), findsOneWidget);
    expect(find.text('T-Shirt artwork'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('garment_model_menu')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Crop Top').last);
    await tester.pumpAndSettle();

    expect(find.text('Crop Top artwork'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Crop Tops'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Crop Tops'), findsOneWidget);
  });

  testWidgets('upload preview follows the garment and gender target', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: UploadDesignScreen()));
    await tester.pumpAndSettle();

    String? previewModel() => Uri.parse(
      tester.widget<TryOnView>(find.byType(TryOnView)).src,
    ).queryParameters['model'];
    Future<void> pickGender(String from, String to) async {
      await tester.tap(find.text(from));
      await tester.pumpAndSettle();
      await tester.tap(find.text(to).last);
      await tester.pumpAndSettle();
    }

    expect(previewModel(), 'shirt.glb');

    await tester.tap(find.byKey(const ValueKey('garment_model_menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crop Top').last);
    await tester.pumpAndSettle();
    expect(previewModel(), 'crop_top_women.glb');

    await pickGender('Women', 'Men');
    expect(previewModel(), 'crop_top.glb');
    await pickGender('Men', 'Unisex');
    expect(previewModel(), 'crop_top.glb');
    await pickGender('Unisex', 'Women');
    expect(previewModel(), 'crop_top_women.glb');
  });

  testWidgets('a shirt mockup is flagged, cleaned, and colours the garment', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final folder = Directory.systemTemp.createTempSync('closetx-upload');
    addTearDown(() => folder.deleteSync(recursive: true));
    final graphic = blankArt()..fill(80, 70, 40, 30, 0xFFFFFF);
    await tester.runAsync(() async {
      for (final (name, art) in [
        ('mockup', shirtMockup()),
        ('graphic', graphic.raster),
      ]) {
        File('${folder.path}/$name.png').writeAsBytesSync(await art.toPng());
      }
    });
    var picked = 'mockup';
    const channel = MethodChannel('plugins.flutter.io/image_picker');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) async => '${folder.path}/$picked.png',
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );

    await tester.pumpWidget(const MaterialApp(home: UploadDesignScreen()));
    await tester.pumpAndSettle();
    TryOnView preview() => tester.widget<TryOnView>(find.byType(TryOnView));
    final warning = find.textContaining('looks like a whole shirt');
    expect(find.textContaining('not a T-shirt mockup'), findsOneWidget);

    await tester.tap(find.text('Add Front'));
    await settleArtwork(tester, until: warning);
    expect(warning, findsOneWidget);
    final original = preview().frontArtworkBytes;

    await tester.tap(find.text('Remove shirt background (front)'));
    await settleArtwork(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(preview().frontArtworkBytes, same(original));
    expect(warning, findsOneWidget);

    await tester.tap(find.text('Remove shirt background (front)'));
    await settleArtwork(tester);
    await tester.tap(find.text('Use graphic'));
    await settleArtwork(tester);
    await tester.pumpAndSettle();
    expect(warning, findsNothing);
    expect(preview().frontArtworkBytes, isNot(same(original)));
    expect(preview().frontArtworkMimeType, 'image/png');
    expect(preview().shirtColorHex, '#102030');

    // A white graphic on the back must not turn the garment white.
    picked = 'graphic';
    await tester.tap(find.text('Add Back'));
    await settleArtwork(tester, until: find.text('Back · tap to replace'));
    await settleArtwork(tester);
    expect(warning, findsNothing);
    expect(preview().shirtColorHex, '#102030');
  });
}
