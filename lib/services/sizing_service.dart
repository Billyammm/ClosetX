import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/account.dart';
import '../models/garment.dart';
import '../supabase/supabase_config.dart';
import '../utils/network.dart';

class SizeRecommendation {
  const SizeRecommendation({required this.size, required this.fitMatchPercent});

  final String size;
  final int fitMatchPercent;
}

class SizingService {
  static const _guestProfileKey = 'closetx.fit_profile';

  Future<FitProfile?> loadFitProfile({String? userId}) async {
    if (userId != null) {
      final client = supabaseClient;
      if (client == null) {
        throw StateError('Supabase has not been configured.');
      }
      final row = await retryTransient(
        () => client
            .from('profiles')
            .select('fit_profile')
            .eq('id', userId)
            .maybeSingle(),
      );
      final value = row?['fit_profile'];
      if (value == null) return null;
      if (value is! Map) {
        throw const FormatException('Stored fit profile must be an object.');
      }
      return FitProfile.fromJson(Map<String, dynamic>.from(value));
    }

    final preferences = await SharedPreferences.getInstance();
    final value = preferences.getString(_guestProfileKey);
    if (value == null) return null;
    final decoded = jsonDecode(value);
    if (decoded is! Map) {
      throw const FormatException('Stored fit profile must be an object.');
    }
    return FitProfile.fromJson(Map<String, dynamic>.from(decoded));
  }

  Future<void> saveFitProfile(FitProfile profile, {String? userId}) async {
    if (userId != null) {
      final client = supabaseClient;
      if (client == null) {
        throw StateError('Supabase has not been configured.');
      }
      await client
          .from('profiles')
          .update({'fit_profile': profile.toJson()})
          .eq('id', userId);
      return;
    }

    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_guestProfileKey, jsonEncode(profile.toJson()));
  }

  SizeRecommendation? recommendSize({
    required FitProfile? profile,
    required Map<String, GarmentSizeSpec> sizeChart,
  }) {
    if (profile == null || !profile.hasMeasurements || sizeChart.isEmpty) {
      return null;
    }

    final ease = switch (profile.preferredFit) {
      'slim' => 1.04,
      'relaxed' => 1.14,
      _ => 1.08,
    };
    SizeRecommendation? best;
    for (final entry in sizeChart.entries) {
      final differences = <double>[];
      _addDifference(differences, profile.chestCm, entry.value.chest, ease);
      _addDifference(differences, profile.waistCm, entry.value.waist, ease);
      _addDifference(differences, profile.hipsCm, entry.value.hips, ease);
      if (differences.isEmpty) continue;

      final averageDifference =
          differences.reduce((left, right) => left + right) /
          differences.length;
      final recommendation = SizeRecommendation(
        size: entry.key,
        fitMatchPercent: (100 * (1 - averageDifference)).round().clamp(0, 100),
      );
      if (best == null ||
          recommendation.fitMatchPercent > best.fitMatchPercent) {
        best = recommendation;
      }
    }
    return best;
  }

  void _addDifference(
    List<double> differences,
    double? bodyMeasurement,
    double? garmentMeasurement,
    double ease,
  ) {
    if (bodyMeasurement == null ||
        garmentMeasurement == null ||
        bodyMeasurement <= 0 ||
        garmentMeasurement <= 0) {
      return;
    }
    final target = bodyMeasurement * ease;
    differences.add((garmentMeasurement - target).abs() / target);
  }
}
