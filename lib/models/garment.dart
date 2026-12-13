import 'package:flutter/material.dart';

class PrintFitAdjustment {
  const PrintFitAdjustment({
    this.scale = 1,
    this.offsetX = 0,
    this.offsetY = 0,
  });

  final double scale;
  final double offsetX;
  final double offsetY;

  /// The same placement, held to what [model] allows.
  PrintFitAdjustment limitedTo(GarmentModelOption model) => PrintFitAdjustment(
    scale: scale.clamp(model.minPrintScale, maxPrintScale),
    offsetX: offsetX.clamp(-model.maxPrintOffset, model.maxPrintOffset),
    offsetY: offsetY.clamp(-model.maxPrintOffset, model.maxPrintOffset),
  );
}

class GarmentSizeSpec {
  const GarmentSizeSpec({
    this.chest,
    this.waist,
    this.hips,
    this.length,
    this.sleeve,
  });

  factory GarmentSizeSpec.fromJson(Map<String, dynamic> json) =>
      GarmentSizeSpec(
        chest: _sizeNumber(json['chest']),
        waist: _sizeNumber(json['waist']),
        hips: _sizeNumber(json['hips']),
        length: _sizeNumber(json['length']),
        sleeve: _sizeNumber(json['sleeve']),
      );

  final double? chest;
  final double? waist;
  final double? hips;
  final double? length;
  final double? sleeve;

  Map<String, double?> toJson() => {
    'chest': chest,
    'waist': waist,
    'hips': hips,
    'length': length,
    'sleeve': sleeve,
  };
}

class Garment {
  const Garment({
    required this.id,
    required this.name,
    required this.designer,
    required this.price,
    required this.category,
    required this.imageUrl,
    required this.color,
    required this.impact,
    required this.description,
    this.saveCount = 0,
    this.ratingAverage = 0,
    this.backImageUrl,
    this.shirtColorHex,
    this.designerLogoUrl,
    this.designerId,
    this.brandId,
    this.genderTarget = 'unisex',
    this.garmentTemplate = 'tshirt',
    this.patternMode = 'chest_graphic',
    this.fitCut = 'Regular',
    this.impactTag,
    this.isMadeToOrder = false,
    this.sizeChart = const {},
    this.instagramUrl,
    this.facebookUrl,
    this.externalShopUrl,
    this.frontImageUrl,
    this.frontPrintAdjustment = const PrintFitAdjustment(),
    this.backPrintAdjustment = const PrintFitAdjustment(),
  });

  final String id;
  final String name;
  final String designer;
  final int price;
  final String category;

  /// Product photo shown in lists and on the detail page.
  final String imageUrl;
  final Color color;
  final String impact;
  final String description;
  final int saveCount;
  final double ratingAverage;
  final String? backImageUrl;

  /// Fabric colour of the 3D shirt, as `#RRGGBB`.
  final String? shirtColorHex;

  /// The brand's logo, shown next to [designer].
  final String? designerLogoUrl;

  /// Supabase profile ID of the designer who uploaded this design.
  final String? designerId;
  final String? brandId;
  final String genderTarget;
  final String garmentTemplate;
  final String patternMode;
  final String fitCut;
  final String? impactTag;
  final bool isMadeToOrder;
  final Map<String, GarmentSizeSpec> sizeChart;
  final String? instagramUrl;
  final String? facebookUrl;
  final String? externalShopUrl;

  /// Front artwork printed on the 3D shirt. Falls back to [imageUrl] for
  /// garments without separate artwork.
  final String? frontImageUrl;

  final PrintFitAdjustment frontPrintAdjustment;
  final PrintFitAdjustment backPrintAdjustment;

  String get frontArtworkUrl => frontImageUrl ?? imageUrl;

  /// Resolves the 3D `.glb` file name for a design. Crop tops are women only;
  /// keep in step with `admin-dashboard/js/dashboard.js`.
  static String modelFileNameFor(String garmentTemplate) =>
      switch (garmentTemplate) {
        'crop_top' => 'crop_top_women.glb',
        'polo' => 'polo.glb',
        'button_down_polo' => 'button_down_polo.glb',
        'blouse' => 'blouse.glb',
        'dress' => 'dress.glb',
        'skirt' => 'skirt.glb',
        'hoodie' => 'hoodie.glb',
        _ => 'shirt.glb',
      };

  String get modelFileName => modelFileNameFor(garmentTemplate);

  bool get hasDesignerLinks =>
      (instagramUrl?.isNotEmpty ?? false) ||
      (facebookUrl?.isNotEmpty ?? false) ||
      (externalShopUrl?.isNotEmpty ?? false);

  String get formattedPrice => formatPeso(price);
}

class DesignReview {
  const DesignReview({
    required this.rating,
    required this.comment,
    required this.authorName,
    required this.createdAt,
    this.isMine = false,
  });

  final int rating;
  final String comment;
  final String authorName;
  final DateTime createdAt;
  final bool isMine;
}

String formatPeso(int amount) {
  return '₱${amount.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (match) => '${match[1]},')}';
}

double? _sizeNumber(Object? value) =>
    value is num ? value.toDouble() : double.tryParse('$value');

const maxPrintScale = 2.0;

/// A 3D garment model option available in the designer studio.
class GarmentModelOption {
  const GarmentModelOption({
    required this.template,
    required this.label,
    required this.description,
    required this.defaultCategory,
    this.womenOnly = false,
    this.smallLogos = false,
  });

  final String template;
  final String label;
  final String description;
  final String defaultCategory;
  final bool womenOnly;

  /// Allows prints small and far enough to the side for a chest logo.
  final bool smallLogos;

  // The widest limits are also database checks on `designs`.
  double get minPrintScale => smallLogos ? 0.2 : 0.5;
  double get maxPrintOffset => smallLogos ? 1 : 0.5;
}

/// Bundled 3D garment models designers can choose from when creating designs.
const availableGarmentModels = <GarmentModelOption>[
  GarmentModelOption(
    template: 'tshirt',
    label: 'T-Shirt',
    description: 'Classic short-sleeve crew-neck tee',
    defaultCategory: 'T-Shirts',
  ),
  GarmentModelOption(
    template: 'polo',
    label: 'Polo Shirt',
    description: 'Fold-down collar with a three-button placket',
    defaultCategory: 'Polo Shirts',
    smallLogos: true,
  ),
  GarmentModelOption(
    template: 'button_down_polo',
    label: 'Button-Down Polo',
    description: 'Buttons to the hem; front art sits beside them',
    defaultCategory: 'Polo Shirts',
    smallLogos: true,
  ),
  GarmentModelOption(
    template: 'hoodie',
    label: 'Hoodie',
    description: 'Pullover with a hood and front pocket',
    defaultCategory: 'Hoodies',
    smallLogos: true,
  ),
  GarmentModelOption(
    template: 'crop_top',
    label: 'Crop Top',
    description: 'Women’s cropped fit above the waist',
    defaultCategory: 'Crop Tops',
    womenOnly: true,
  ),
];

GarmentModelOption garmentModelForTemplate(String template) {
  for (final option in availableGarmentModels) {
    if (option.template == template) return option;
  }
  return availableGarmentModels.first;
}
