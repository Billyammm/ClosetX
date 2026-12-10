import 'package:closetx/models/garment.dart';
import 'package:closetx/screens/account_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('availableGarmentModels includes T-Shirt and Crop Top', () {
    expect(
      availableGarmentModels.map((model) => model.template),
      containsAll(<String>['tshirt', 'crop_top']),
    );
    expect(garmentModelForTemplate('tshirt').fileName, 'shirt.glb');
    expect(garmentModelForTemplate('crop_top').fileName, 'crop_top.glb');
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
}
