import 'dart:io';
import 'dart:math' as math;

import 'package:closetx/models/garment.dart';
import 'package:closetx/screens/account_screens.dart';
import 'package:closetx/screens/tryon_screen.dart';
import 'package:closetx/widgets/tryon_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/shirt_mockup.dart';

void main() {
  test('availableGarmentModels lists every garment', () {
    expect(availableGarmentModels.map((model) => model.template), <String>[
      'tshirt',
      'polo',
      'button_down_polo',
      'hoodie',
      'crop_top',
      'dress',
      'dress_sleeveless',
      'gown_slim',
      'gown_flared',
    ]);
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

  testWidgets('crop tops are locked to women in the upload form', (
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

    DropdownButtonFormField<String> gender() => tester.widget(
      find.ancestor(
        of: find.text('Gender target'),
        matching: find.byType(DropdownButtonFormField<String>),
      ),
    );
    Future<void> pickGarment(String name) async {
      await tester.tap(find.byKey(const ValueKey('garment_model_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }

    await pickGender('Women', 'Men');
    expect(previewModel(), 'shirt.glb');

    await pickGarment('Crop Top');
    expect(previewModel(), 'crop_top_women.glb');
    expect(find.text('Crop Top is women only.'), findsOneWidget);
    expect(gender().initialValue, 'women');
    expect(gender().onChanged, isNull);

    // Back on a T-shirt, the designer's earlier pick is still there.
    await pickGarment('T-Shirt');
    expect(previewModel(), 'shirt.glb');
    expect(gender().initialValue, 'men');
    expect(gender().onChanged, isNotNull);
  });

  test('the database accepts what the upload form can send', () {
    final sql = File(
      'supabase/migrations/20261231000000_polo_styles_and_chest_logos.sql',
    ).readAsStringSync();
    // The newest migration that sets the garment check is the one in force.
    final migrations =
        Directory('supabase/migrations').listSync().whereType<File>().toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    final garments = migrations
        .map((file) => file.readAsStringSync())
        .lastWhere(
          (text) => text.contains(
            'add constraint designs_garment_template_check check',
          ),
        );
    for (final model in availableGarmentModels) {
      expect(garments, contains("'${model.savedTemplate}'"));
    }
    final limits = RegExp(
      r'check \((?:front|back)_print_(\w+) between (\S+) and (\S+)\)',
    ).allMatches(sql).toList();
    expect(limits, hasLength(6));
    for (final limit in limits) {
      final low = double.parse(limit[2]!);
      final high = double.parse(limit[3]!);
      final isScale = limit[1] == 'scale';
      final min = isScale ? minPrintScale : -maxPrintOffset;
      final max = isScale ? maxPrintScale : maxPrintOffset;
      expect(min, greaterThanOrEqualTo(low), reason: limit[0]);
      expect(max, lessThanOrEqualTo(high), reason: limit[0]);
    }
  });

  test('a trimmed graphic stays where it was, within the limits', () {
    /// Where a point of the image lands, in print box widths and heights.
    (double, double) at(
      PrintFitAdjustment fit,
      double x,
      double y, {
      required bool front,
      double gap = 0,
    }) {
      var middle = fit.offsetX;
      if (front && gap > 0) {
        middle = math.max(middle.abs(), gap + fit.scale / 2);
        if (fit.offsetX < 0) middle = -middle;
      }
      return (
        middle + fit.scale * (front ? x - 0.5 : 0.5 - x),
        fit.offsetY + fit.scale * (0.5 - y),
      );
    }

    // `beside` in the 3D page, over the width of that print box.
    final page = File('web/tryon/index.html').readAsStringSync();
    final box = RegExp(
      r'x0: -(\S+), x1: \S+, y0: \S+, y1: \S+, beside: (\S+) \}',
    ).allMatches(page).single;
    final gap = garmentModelForTemplate('button_down_polo').frontPrintGap;
    expect(
      gap,
      closeTo(double.parse(box[2]!) / (2 * double.parse(box[1]!)), 1e-9),
    );

    for (final front in [true, false]) {
      for (final gap in [0.0, gap]) {
        for (final side in [0.1, -0.1]) {
          final before = PrintFitAdjustment(offsetX: side, offsetY: 0.2);
          final after = before.trimmed(
            size: 0.3,
            centerX: 0.65,
            centerY: 0.3,
            front: front,
            gap: gap,
          );
          expect(after.scale, closeTo(0.3, 1e-9));
          final was = at(before, 0.65, 0.3, front: front, gap: gap);
          final now = at(after, 0.5, 0.5, front: front, gap: gap);
          expect(now.$1, closeTo(was.$1, 1e-9));
          expect(now.$2, closeTo(was.$2, 1e-9));
        }
      }
    }

    // Tiny graphics in a corner stay inside what the sliders accept.
    for (final corner in [0.0, 1.0]) {
      final fit = const PrintFitAdjustment(
        scale: 2,
        offsetX: 1,
        offsetY: -1,
      ).trimmed(size: 0.001, centerX: corner, centerY: corner, front: true);
      expect(fit.scale, minPrintScale);
      expect(fit.offsetX, inInclusiveRange(-maxPrintOffset, maxPrintOffset));
      expect(fit.offsetY, inInclusiveRange(-maxPrintOffset, maxPrintOffset));
    }
  });

  testWidgets('every garment allows chest logos, and switching keeps them', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: UploadDesignScreen()));
    await tester.pumpAndSettle();

    TryOnView preview() => tester.widget<TryOnView>(find.byType(TryOnView));
    Future<void> pickGarment(String name) async {
      await tester.tap(find.byKey(const ValueKey('garment_model_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }

    for (final (name, model, category) in [
      ('Polo Shirt', 'polo.glb', 'Polo Shirts'),
      ('Button-Down Polo', 'button_down_polo.glb', 'Polo Shirts'),
      ('Hoodie', 'hoodie.glb', 'Hoodies'),
    ]) {
      await pickGarment(name);
      expect(Uri.parse(preview().src).queryParameters['model'], model);
      expect(find.text('$name artwork'), findsOneWidget);
      expect(find.text(category), findsOneWidget);
    }

    final sliders = tester.widgetList<Slider>(find.byType(Slider)).toList();
    expect((sliders[0].min, sliders[0].max), (0.2, 2));
    expect((sliders[1].min, sliders[1].max), (-1, 1));
    sliders[0].onChanged!(0.2);
    sliders[1].onChanged!(1);
    sliders[2].onChanged!(-1);
    await tester.pumpAndSettle();
    expect(preview().frontAdjustment.scale, 0.2);

    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    await pickGarment('T-Shirt');
    final held = preview().frontAdjustment;
    expect((held.scale, held.offsetX, held.offsetY), (0.2, 1, -1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a dress takes one fabric swatch, or front and back graphics', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final folder = Directory.systemTemp.createTempSync('closetx-fabric');
    addTearDown(() => folder.deleteSync(recursive: true));
    final swatch = blankArt()..fill(0, 0, 40, 40, 0xA03050);
    await tester.runAsync(
      () async => File(
        '${folder.path}/swatch.png',
      ).writeAsBytesSync(await swatch.raster.toPng()),
    );
    const channel = MethodChannel('plugins.flutter.io/image_picker');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => '${folder.path}/swatch.png',
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const MaterialApp(home: UploadDesignScreen()));
    await tester.pumpAndSettle();
    TryOnView preview() => tester.widget<TryOnView>(find.byType(TryOnView));
    String? query(String name) =>
        Uri.parse(preview().src).queryParameters[name];
    Future<void> tapSwatch(String hex) async {
      await tester.tap(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label == 'Garment colour $hex',
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> pickGarment(String name) async {
      await tester.tap(find.byKey(const ValueKey('garment_model_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }

    expect(find.text('Fabric pattern'), findsNothing);
    await tapSwatch('#2F4A6D');
    await pickGarment('Dress');
    expect(query('model'), 'dress.glb');
    expect(query('patternMode'), 'all_over_pattern');
    expect(find.text('Dresses'), findsOneWidget);
    expect(find.text('Dress is women only.'), findsOneWidget);
    expect(find.text('Add Front'), findsNothing);
    expect(find.text('Pattern mode'), findsNothing);
    // The T-shirt's colour does not dye the fabric.
    expect(preview().shirtColorHex, '#FEFEFE');

    // The other dress keeps the same form.
    await pickGarment('Sleeveless Dress');
    expect(query('model'), 'dress_sleeveless.glb');
    expect(query('patternMode'), 'all_over_pattern');
    expect(find.text('Dresses'), findsOneWidget);
    expect(find.text('Sleeveless Dress is women only.'), findsOneWidget);
    expect(preview().shirtColorHex, '#FEFEFE');

    await tester.tap(find.text('Add Fabric'));
    await settleArtwork(tester, until: find.text('Fabric · tap to replace'));
    final bytes = preview().frontArtworkBytes;
    expect(bytes, isNotNull);
    expect(preview().backArtworkBytes, isNull);
    expect(preview().shirtColorHex, '#FEFEFE');

    final size = tester.widget<Slider>(find.byType(Slider));
    expect((size.min, size.max, size.divisions), (0.2, 2, 36));
    expect(find.text('20 cm'), findsOneWidget);
    size.onChanged!(0.2);
    await tester.pumpAndSettle();
    expect(find.text('4 cm'), findsOneWidget);
    expect(preview().frontAdjustment.scale, 0.2);
    await tapSwatch('#A33A3A');

    // Each mode keeps its own colour, image and placement.
    await tester.tap(find.text('Front and back graphics'));
    await tester.pumpAndSettle();
    expect(query('patternMode'), 'chest_graphic');
    expect(preview().shirtColorHex, '#2F4A6D');
    expect(preview().frontArtworkBytes, isNull);
    expect(preview().frontAdjustment.scale, 1);
    expect(find.text('Add Front'), findsOneWidget);
    expect(find.byType(Slider), findsNWidgets(3));

    await tester.tap(find.text('Fabric pattern'));
    await tester.pumpAndSettle();
    expect(preview().shirtColorHex, '#A33A3A');
    expect(preview().frontArtworkBytes, same(bytes));
    expect(preview().frontAdjustment.scale, 0.2);

    await tester.tap(find.text('Reset all'));
    await tester.pumpAndSettle();
    expect(preview().frontAdjustment.scale, 1);

    await pickGarment('T-Shirt');
    expect(query('patternMode'), 'chest_graphic');
    expect(preview().shirtColorHex, '#2F4A6D');
    expect(find.text('Pattern mode'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the sleeveless dress never keeps a sleeve measurement', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: UploadDesignScreen()));
    await tester.pumpAndSettle();
    Future<void> pick(Finder menu, String name) async {
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }

    final garment = find.byKey(const ValueKey('garment_model_menu'));
    final preset = find.ancestor(
      of: find.text('Load PH Size Preset'),
      matching: find.byType(DropdownButton<String>),
    );
    Finder measure(String label) =>
        find.widgetWithText(TextField, '$label · M (cm)');
    String value(String label) =>
        tester.widget<TextField>(measure(label)).controller!.text;

    await pick(preset, 'Tops & Tees');
    expect(value('Sleeve'), '18.0');
    await pick(garment, 'Sleeveless Dress');
    expect(measure('Sleeve'), findsNothing);
    expect(value('Chest'), '96.0', reason: 'other measurements stay');
    await pick(preset, 'Tops & Tees');
    expect(measure('Sleeve'), findsNothing);
    await pick(garment, 'T-Shirt');
    expect(value('Sleeve'), isEmpty, reason: 'nothing stale comes back');
    expect(value('Chest'), '96.0');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a gown opens its model and locks its category', (tester) async {
    tester.view.physicalSize = const Size(800, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: UploadDesignScreen()));
    await tester.pumpAndSettle();
    String? query(String name) => Uri.parse(
      tester.widget<TryOnView>(find.byType(TryOnView)).src,
    ).queryParameters[name];
    DropdownButtonFormField<String> category() => tester.widget(
      find.ancestor(
        of: find.text('Category'),
        matching: find.byType(DropdownButtonFormField<String>),
      ),
    );
    Future<void> pick(Finder menu, String name) async {
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }

    final garment = find.byKey(const ValueKey('garment_model_menu'));
    final tip = find.textContaining('not a photo of a person or mannequin');
    expect(tip, findsNothing);

    // The designer's own category comes back after a gown.
    await pick(find.text('T-Shirts'), 'Skirts');
    for (final (name, model, saved) in [
      ('Slim Gown', 'gown_slim.glb', 'Slim Gowns'),
      ('Flared Gown', 'gown_flared.glb', 'Flared Gowns'),
    ]) {
      await pick(garment, name);
      expect(query('model'), model);
      expect(query('patternMode'), 'all_over_pattern');
      expect(category().initialValue, saved);
      expect(category().onChanged, isNull);
      expect(find.text('$name is women only.'), findsOneWidget);
      expect(tip, findsOneWidget);
      await tester.tap(find.text('Front and back graphics'));
      await tester.pumpAndSettle();
      expect(query('patternMode'), 'chest_graphic');
      expect(find.text('Add Front'), findsOneWidget);
      await tester.tap(find.text('Fabric pattern'));
      await tester.pumpAndSettle();
    }

    await pick(
      find.ancestor(
        of: find.text('Load PH Size Preset'),
        matching: find.byType(DropdownButton<String>),
      ),
      'Gowns',
    );
    final length = find.widgetWithText(TextField, 'Length · M (cm)');
    expect(tester.widget<TextField>(length).controller!.text, '149.0');
    expect(find.widgetWithText(TextField, 'Sleeve · M (cm)'), findsNothing);

    for (final name in ['Dress', 'Sleeveless Dress']) {
      await pick(garment, name);
      expect(tip, findsOneWidget);
      expect(category().initialValue, 'Skirts');
      expect(category().onChanged, isNotNull);
    }
    await pick(garment, 'T-Shirt');
    expect(tip, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a default category follows the garment in and out of a gown', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: UploadDesignScreen()));
    await tester.pumpAndSettle();
    for (final (name, category) in [
      ('Sleeveless Dress', 'Dresses'),
      ('Slim Gown', 'Slim Gowns'),
      ('Flared Gown', 'Flared Gowns'),
      ('Dress', 'Dresses'),
      ('T-Shirt', 'T-Shirts'),
    ]) {
      await tester.tap(find.byKey(const ValueKey('garment_model_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
      expect(find.text(category), findsOneWidget, reason: name);
    }
  });

  testWidgets('submit scrolls back to an off-screen field that is missing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final folder = Directory.systemTemp.createTempSync('closetx-submit');
    addTearDown(() => folder.deleteSync(recursive: true));
    final swatch = blankArt()..fill(0, 0, 40, 40, 0xA03050);
    await tester.runAsync(
      () async => File(
        '${folder.path}/swatch.png',
      ).writeAsBytesSync(await swatch.raster.toPng()),
    );
    const channel = MethodChannel('plugins.flutter.io/image_picker');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => '${folder.path}/swatch.png',
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const MaterialApp(home: UploadDesignScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('garment_model_menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dress').last);
    await tester.pumpAndSettle();
    for (final label in ['Photo', 'Fabric']) {
      await tester.ensureVisible(find.text('Add $label'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add $label'));
      await settleArtwork(tester, until: find.text('$label · tap to replace'));
    }

    final list = tester.state<ScrollableState>(find.byType(Scrollable).first);
    Future<void> submit() async {
      // The lazy parts above only report their real height once built.
      for (var i = 0; i < 5; i++) {
        list.position.jumpTo(list.position.maxScrollExtent);
        await tester.pumpAndSettle();
      }
      expect(find.text('Design name').hitTestable(), findsNothing);
      await tester.tap(find.text('Submit for review'));
      await tester.pumpAndSettle();
    }

    Finder field(String label) => find.widgetWithText(TextFormField, label);

    await submit();
    expect(
      find.text('Use at least 2 characters.').hitTestable(),
      findsOneWidget,
    );
    expect(field('Design name').hitTestable(), findsOneWidget);

    await tester.enterText(field('Design name'), 'Batik dress');
    await submit();
    expect(find.text('Use at least 2 characters.'), findsNothing);
    expect(
      find.text('Enter a price in whole pesos.').hitTestable(),
      findsOneWidget,
    );
    expect(
      tester.getRect(field('Price')).top,
      greaterThan(tester.getRect(find.byType(CustomScrollView)).top + 8),
      reason: 'the top border and label are not cut off',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the preview stays above the fit sliders, which reset', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: UploadDesignScreen()));
    await tester.pumpAndSettle();

    final slider = find.byType(Slider);
    await tester.dragUntilVisible(
      find.text('Garment colour'),
      find.byType(CustomScrollView),
      const Offset(0, -60),
    );
    // That leaves the colours at the top: back up to the last slider.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 320));
    await tester.pumpAndSettle();
    final preview = find.byType(TryOnView);
    expect(tester.getRect(preview).top, greaterThan(kToolbarHeight));
    for (final label in ['Size', 'Vertical position']) {
      expect(
        tester.getRect(find.text(label)).top,
        greaterThan(tester.getRect(preview).bottom),
      );
      expect(tester.getRect(find.text(label)).bottom, lessThan(800));
    }

    void set(int index, double value) =>
        tester.widget<Slider>(slider.at(index)).onChanged!(value);
    PrintFitAdjustment fit() =>
        tester.widget<TryOnView>(preview).frontAdjustment;
    set(0, 1.5);
    set(2, 0.4);
    await tester.pumpAndSettle();
    expect(find.text('40% up'), findsOneWidget);
    await tester.tap(find.byTooltip('Reset vertical position'));
    await tester.pumpAndSettle();
    expect((fit().scale, fit().offsetY), (1.5, 0));

    set(2, -0.4);
    await tester.pumpAndSettle();
    expect(find.text('40% down'), findsOneWidget);
    await tester.tap(find.text('Reset all'));
    await tester.pumpAndSettle();
    expect((fit().scale, fit().offsetX, fit().offsetY), (1, 0, 0));

    // Typing a colour: the preview moves out of the way.
    final colour = find.widgetWithText(TextField, 'Custom colour');
    await tester.dragUntilVisible(
      colour,
      find.byType(CustomScrollView),
      const Offset(0, -60),
    );
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    addTearDown(tester.view.resetViewInsets);
    await tester.showKeyboard(colour);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(colour).top,
      greaterThanOrEqualTo(
        // Still there, so scrolling back does not load the 3D page again.
        tester.getRect(find.byType(TryOnView, skipOffstage: false)).bottom,
      ),
    );
    expect(tester.getRect(colour).bottom, lessThanOrEqualTo(480));
    expect(tester.takeException(), isNull);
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
    // Trimmed to the logo, the dot and the word, which stay where they were.
    var fit = preview().frontAdjustment;
    expect(fit.scale, closeTo(82 / 200, 1e-6));
    expect(fit.offsetX, closeTo(-0.05, 1e-6));
    expect(fit.offsetY, closeTo(-0.055, 1e-6));
    final sliders = tester.widgetList<Slider>(find.byType(Slider)).toList();
    expect(sliders.first.value, closeTo(82 / 200, 1e-6));

    // A white graphic on the back must not turn the garment white.
    picked = 'graphic';
    await tester.tap(find.text('Add Back'));
    await settleArtwork(tester, until: find.text('Back · tap to replace'));
    await settleArtwork(tester);
    expect(warning, findsNothing);
    expect(preview().shirtColorHex, '#102030');

    // The 3D page swaps #F2F2F2 for the artwork's colour, so it is never sent.
    Future<void> tapSwatch(String hex) async {
      await tester.tap(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label == 'Garment colour $hex',
        ),
      );
      await tester.pumpAndSettle();
    }

    await tapSwatch('#E8D9C0');
    await tapSwatch('#FEFEFE');
    expect(preview().shirtColorHex, '#FEFEFE');
    await tester.enterText(
      find.widgetWithText(TextField, 'Custom colour'),
      '#f2f2f2',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(preview().shirtColorHex, '#F3F3F3');
  });

  group('Preview in Camera', () {
    final camera = find.widgetWithText(TextButton, 'Camera');
    final inCamera = find.descendant(
      of: find.byType(TryOnScreen),
      matching: find.byType(TryOnView),
    );
    late String picked;

    Future<void> open(WidgetTester tester, {double width = 800}) async {
      tester.view.physicalSize = Size(width, 3400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final folder = Directory.systemTemp.createTempSync('closetx-camera');
      addTearDown(() => folder.deleteSync(recursive: true));
      await tester.runAsync(() async {
        for (final (name, color) in [('front', 0xA03050), ('back', 0x3050A0)]) {
          final art = blankArt()..fill(80, 70, 40, 30, color);
          File(
            '${folder.path}/$name.png',
          ).writeAsBytesSync(await art.raster.toPng());
        }
      });
      picked = 'front';
      const channel = MethodChannel('plugins.flutter.io/image_picker');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => '${folder.path}/$picked.png',
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(const MaterialApp(home: UploadDesignScreen()));
      await tester.pumpAndSettle();
    }

    bool enabled(WidgetTester tester) =>
        tester.widget<TextButton>(camera).onPressed != null;

    Map<String, String> query(TryOnView view) =>
        Uri.parse(view.src).queryParameters;

    testWidgets('stays off until there is artwork', (tester) async {
      await open(tester, width: 360);
      expect(find.bySemanticsLabel('Preview in Camera'), findsOne);
      expect(enabled(tester), isFalse);

      // Back artwork alone is enough.
      picked = 'back';
      await tester.tap(find.text('Add Back'));
      await settleArtwork(tester, until: find.text('Back · tap to replace'));
      await settleArtwork(tester);
      expect(enabled(tester), isTrue);
      await tester.tap(camera);
      await tester.pumpAndSettle();
      final view = tester.widget<TryOnView>(inCamera);
      expect(view.frontArtworkBytes, isNull);
      expect(query(view)['front'], isEmpty);
      expect(view.backArtworkBytes, isNotNull);
      expect(query(view)['back'], '/tryon/preview/back.png');
      expect(find.text('Your design'), findsOne);
      expect(tester.takeException(), isNull);
    });

    testWidgets('waits for the colour match', (tester) async {
      await open(tester);
      await tester.tap(find.text('Add Front'));
      await settleArtwork(tester, until: find.text('Front · tap to replace'));
      await settleArtwork(tester);
      expect(enabled(tester), isTrue);

      // Adding artwork runs this same match. Image decoding only finishes in
      // real time, so it is still running after a plain pump.
      final match = find.text('Match colour to artwork');
      await tester.enterText(
        find.widgetWithText(TextField, '#A03050'),
        '#FFFFFF',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.tap(match);
      await tester.tap(match);
      await tester.pump();
      expect(enabled(tester), isFalse);

      await settleArtwork(tester);
      expect(enabled(tester), isTrue);
      await tester.tap(camera);
      await tester.pumpAndSettle();
      expect(tester.widget<TryOnView>(inCamera).shirtColorHex, '#A03050');
    });

    testWidgets('opens with the unsaved graphics and keeps the form', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('garment_model_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hoodie').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Front'));
      await settleArtwork(tester, until: find.text('Front · tap to replace'));
      picked = 'back';
      await tester.tap(find.text('Add Back'));
      await settleArtwork(tester, until: find.text('Back · tap to replace'));
      await settleArtwork(tester);
      final title = find.widgetWithText(TextFormField, 'Design name');
      await tester.enterText(title, 'Sunset hoodie');

      void slide(int index, double value) => tester
          .widget<Slider>(find.byType(Slider).at(index))
          .onChanged!(value);
      slide(0, 0.5);
      slide(2, 0.25);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Back').last);
      await tester.pumpAndSettle();
      slide(0, 1.5);
      slide(1, -0.1);
      await tester.pumpAndSettle();
      final form = tester.widget<TryOnView>(find.byType(TryOnView));

      await tester.tap(camera);
      await tester.pumpAndSettle();
      final view = tester.widget<TryOnView>(inCamera);
      expect(query(view)['mode'], 'camera');
      expect(query(view)['model'], 'hoodie.glb');
      expect(query(view)['patternMode'], 'chest_graphic');
      expect(query(view)['front'], '/tryon/preview/front.png');
      expect(query(view)['back'], '/tryon/preview/back.png');
      expect(view.frontArtworkBytes, same(form.frontArtworkBytes));
      expect(view.backArtworkBytes, same(form.backArtworkBytes));
      expect(view.frontArtworkMimeType, 'image/png');
      expect(view.backArtworkMimeType, 'image/png');
      expect(view.shirtColorHex, form.shirtColorHex);
      expect(view.frontAdjustment.scale, 0.5);
      expect(view.frontAdjustment.offsetY, 0.25);
      expect(view.backAdjustment.scale, 1.5);
      expect(view.backAdjustment.offsetX, -0.1);
      expect(find.text('Sunset hoodie'), findsOne);

      // Opens at M, and the other sizes work.
      expect(view.size, 'M');
      for (final size in ['S', 'L', 'XL']) {
        await tester.tap(find.text(size));
        await tester.pumpAndSettle();
        expect(tester.widget<TryOnView>(inCamera).size, size);
      }

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(TryOnScreen), findsNothing);
      final after = tester.widget<TryOnView>(find.byType(TryOnView));
      expect(after.src, form.src);
      expect(after.frontArtworkBytes, same(form.frontArtworkBytes));
      expect(after.backArtworkBytes, same(form.backArtworkBytes));
      expect(after.shirtColorHex, form.shirtColorHex);
      expect(after.frontAdjustment, form.frontAdjustment);
      expect(after.backAdjustment, form.backAdjustment);
      expect(find.text('Sunset hoodie'), findsOne);
      expect(find.text('Hoodie artwork'), findsOne);
      expect(tester.widget<Slider>(find.byType(Slider).first).value, 1.5);
    });

    testWidgets('opens with the unsaved fabric', (tester) async {
      await open(tester);
      await tester.tap(find.text('Add Front'));
      await settleArtwork(tester, until: find.text('Front · tap to replace'));
      await settleArtwork(tester);
      await tester.tap(find.byKey(const ValueKey('garment_model_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dress').last);
      await tester.pumpAndSettle();
      // The graphic belongs to the other mode.
      expect(enabled(tester), isFalse);

      picked = 'back';
      await tester.tap(find.text('Add Fabric'));
      await settleArtwork(tester, until: find.text('Fabric · tap to replace'));
      tester.widget<Slider>(find.byType(Slider)).onChanged!(0.5);
      await tester.pumpAndSettle();
      final form = tester.widget<TryOnView>(find.byType(TryOnView));

      await tester.tap(camera);
      await tester.pumpAndSettle();
      final view = tester.widget<TryOnView>(inCamera);
      expect(query(view)['mode'], 'camera');
      expect(query(view)['model'], 'dress.glb');
      expect(query(view)['patternMode'], 'all_over_pattern');
      expect(view.frontArtworkBytes, same(form.frontArtworkBytes));
      expect(view.backArtworkBytes, isNull);
      expect(view.frontAdjustment.scale, 0.5);
      expect(view.shirtColorHex, form.shirtColorHex);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Fabric · tap to replace'), findsOne);
      expect(tester.widget<Slider>(find.byType(Slider)).value, 0.5);
    });

    testWidgets('is hidden on iOS', (tester) async {
      await open(tester);
      expect(camera, findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });
}
