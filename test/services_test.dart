import 'package:closetx/models/account.dart';
import 'package:closetx/models/garment.dart';
import 'package:closetx/services/app_update_service.dart';
import 'package:closetx/services/sizing_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('SizingService.recommendSize', () {
    final service = SizingService();
    const chart = {
      'S': GarmentSizeSpec(chest: 92, waist: 80),
      'M': GarmentSizeSpec(chest: 102, waist: 90),
      'L': GarmentSizeSpec(chest: 112, waist: 100),
    };

    test('picks the closest size after regular ease', () {
      // 94 cm chest * 1.08 = 101.5 -> M.
      final result = service.recommendSize(
        profile: const FitProfile(chestCm: 94),
        sizeChart: chart,
      );
      expect(result?.size, 'M');
      expect(result!.fitMatchPercent, inInclusiveRange(95, 100));
    });

    test('preferred fit changes the pick', () {
      String? pick(double chest, String fit) => service
          .recommendSize(
            profile: FitProfile(chestCm: chest, preferredFit: fit),
            sizeChart: chart,
          )
          ?.size;
      // 92 cm: slim 95.7 -> S, regular 99.4 -> M.
      expect(pick(92, 'slim'), 'S');
      expect(pick(92, 'regular'), 'M');
      // 96 cm: regular 103.7 -> M, relaxed 109.4 -> L.
      expect(pick(96, 'regular'), 'M');
      expect(pick(96, 'relaxed'), 'L');
    });

    test('no recommendation without measurements or a chart', () {
      expect(service.recommendSize(profile: null, sizeChart: chart), isNull);
      expect(
        service.recommendSize(
          profile: const FitProfile(heightCm: 170),
          sizeChart: chart,
        ),
        isNull,
      );
      expect(
        service.recommendSize(
          profile: const FitProfile(chestCm: 94),
          sizeChart: const {},
        ),
        isNull,
      );
    });

    test('sizes with no comparable measurement are skipped', () {
      final result = service.recommendSize(
        profile: const FitProfile(hipsCm: 100),
        sizeChart: chart,
      );
      expect(result, isNull);
    });

    test('a very poor fit clamps to 0 %', () {
      final result = service.recommendSize(
        profile: const FitProfile(chestCm: 10),
        sizeChart: chart,
      );
      expect(result?.fitMatchPercent, 0);
    });
  });

  test('a guest fit profile round-trips through local storage', () async {
    SharedPreferences.setMockInitialValues({});
    final service = SizingService();
    expect(await service.loadFitProfile(), isNull);

    await service.saveFitProfile(
      const FitProfile(chestCm: 96, waistCm: 82, preferredFit: 'slim'),
    );
    final loaded = await service.loadFitProfile();
    expect(loaded?.chestCm, 96);
    expect(loaded?.waistCm, 82);
    expect(loaded?.preferredFit, 'slim');
  });

  test('a corrupt guest fit profile is reported, not ignored', () async {
    SharedPreferences.setMockInitialValues({'closetx.fit_profile': '[1]'});
    await expectLater(SizingService().loadFitProfile(), throwsFormatException);
  });

  group('AppUpdateService versions', () {
    test('reads release tags', () {
      expect(AppUpdateService.versionFromTag('v1.1.8'), '1.1.8');
      expect(AppUpdateService.versionFromTag('1.2.0'), '1.2.0');
      expect(AppUpdateService.versionFromTag('admin-dashboard-v1.2.4'), isNull);
      expect(AppUpdateService.versionFromTag('v1.2'), isNull);
      expect(AppUpdateService.versionFromTag('v1.2.0-beta'), isNull);
    });

    test('compares numerically, part by part', () {
      expect(AppUpdateService.isNewer('1.1.9', '1.1.8'), isTrue);
      expect(AppUpdateService.isNewer('1.1.10', '1.1.9'), isTrue);
      expect(AppUpdateService.isNewer('1.2.0', '1.1.99'), isTrue);
      expect(AppUpdateService.isNewer('2.0.0', '1.9.9'), isTrue);
      expect(AppUpdateService.isNewer('1.1.8', '1.1.8'), isFalse);
      expect(AppUpdateService.isNewer('1.1.7', '1.1.8'), isFalse);
      // A short or odd installed version counts missing parts as 0.
      expect(AppUpdateService.isNewer('1.1.0', '1.1'), isFalse);
      expect(AppUpdateService.isNewer('1.1.1', '1.1'), isTrue);
    });

    test('an update notice only applies to an older install', () async {
      AppUpdateService.resetInstalledVersion();
      PackageInfo.setMockInitialValues(
        appName: 'ClosetX',
        packageName: 'com.example.closetx',
        version: '1.3.3',
        buildNumber: '32',
        buildSignature: '',
      );
      expect(await AppUpdateService.noticeApplies('1.3.4'), isTrue);
      expect(await AppUpdateService.noticeApplies('1.3.3'), isFalse);
      expect(await AppUpdateService.noticeApplies('1.3.2'), isFalse);
      expect(await AppUpdateService.noticeApplies(null), isFalse);
      expect(await AppUpdateService.noticeApplies('junk'), isFalse);
    });
  });
}
