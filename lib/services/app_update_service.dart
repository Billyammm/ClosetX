import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class AppUpdateService {
  static const _repository = 'Billyammm/ClosetX';
  static const _latestReleaseApi =
      'https://api.github.com/repos/$_repository/releases/latest';
  static const _notificationId = 1001;
  static const _lastNotifiedTagKey = 'last_update_notification_tag';

  static final _notifications = FlutterLocalNotificationsPlugin();

  static Future<void> initialize() async {
    if (kIsWeb) return;

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    await _notifications.initialize(
      settings: const InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      ),
      onDidReceiveNotificationResponse: (response) async {
        final url = response.payload;
        if (url != null && url.isNotEmpty) {
          await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
        }
      },
    );

    final android = _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.requestNotificationsPermission();
  }

  /// The newest release if it is newer than this app, or null (also on web,
  /// which is always current, and on any network or format problem).
  static Future<({String version, String tag, String downloadUrl})?>
  _newerRelease() async {
    if (kIsWeb) return null;
    try {
      final package = await PackageInfo.fromPlatform();
      final response = await http
          .get(
            Uri.parse(_latestReleaseApi),
            headers: const {
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'ClosetX-App',
            },
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;

      final release = jsonDecode(response.body);
      if (release is! Map<String, dynamic>) return null;
      final tag = release['tag_name'];
      final version = tag is String ? versionFromTag(tag) : null;
      if (version == null || !isNewer(version, package.version)) return null;

      final assets = release['assets'];
      final apkUrl = assets is List
          ? assets
                .whereType<Map<String, dynamic>>()
                .map((asset) => asset['browser_download_url'])
                .whereType<String>()
                .firstWhere(
                  (url) => url.toLowerCase().endsWith('.apk'),
                  orElse: () => '',
                )
          : '';
      final downloadUrl = apkUrl.isNotEmpty
          ? apkUrl
          : release['html_url'] as String?;
      if (downloadUrl == null || downloadUrl.isEmpty) return null;
      return (version: version, tag: tag as String, downloadUrl: downloadUrl);
    } on TimeoutException {
      return null;
    } on http.ClientException {
      return null;
    } on FormatException {
      return null;
    } on StateError {
      return null;
    }
  }

  /// The version of a newer release, for the in-app notifications feed.
  static Future<String?> latestNewerVersion() async =>
      (await _newerRelease())?.version;

  /// Whether a feed `app_update` notice for [version] still applies here.
  /// The feed is per account, not per device: a notice stored by an old
  /// phone must not show on web (always current) or after updating.
  static Future<bool> noticeApplies(String? version) async {
    if (kIsWeb || version == null || versionFromTag(version) == null) {
      return false;
    }
    final installed = await (_installedVersion ??= _readInstalledVersion());
    return installed != null && isNewer(version, installed);
  }

  static Future<String?>? _installedVersion;

  /// Null when the platform cannot say, so a stuck or failed lookup hides
  /// the notice instead of blocking the whole feed.
  static Future<String?> _readInstalledVersion() async {
    try {
      final info = await PackageInfo.fromPlatform().timeout(
        const Duration(seconds: 3),
      );
      return info.version;
    } catch (error) {
      debugPrint('Could not read the installed version: $error');
      _installedVersion = null; // try again on the next load
      return null;
    }
  }

  @visibleForTesting
  static void resetInstalledVersion() => _installedVersion = null;

  /// Opens the newest APK, or the releases page if it cannot be found.
  static Future<void> openUpdate() async {
    final url =
        (await _newerRelease())?.downloadUrl ??
        'https://github.com/$_repository/releases/latest';
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  static Future<void> checkAndNotify() async {
    final release = await _newerRelease();
    if (release == null) return;

    final preferences = await SharedPreferences.getInstance();
    if (preferences.getString(_lastNotifiedTagKey) == release.tag) return;

    const androidDetails = AndroidNotificationDetails(
      'app_updates',
      'App updates',
      channelDescription: 'Notifications about new ClosetX releases',
      importance: Importance.high,
      priority: Priority.high,
    );
    const iosDetails = DarwinNotificationDetails();
    await _notifications.show(
      id: _notificationId,
      title: 'A new ClosetX update is available',
      body: 'Update now for the latest improvements and fixes.',
      notificationDetails: const NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      ),
      payload: release.downloadUrl,
    );
    await preferences.setString(_lastNotifiedTagKey, release.tag);
  }

  @visibleForTesting
  static String? versionFromTag(String tag) {
    final match = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)$').firstMatch(tag);
    return match == null ? null : '${match[1]}.${match[2]}.${match[3]}';
  }

  @visibleForTesting
  static bool isNewer(String latest, String current) {
    final latestParts = latest.split('.').map(int.parse).toList();
    final currentParts = current
        .split('.')
        .map((part) => int.tryParse(part) ?? 0)
        .toList();
    for (var index = 0; index < 3; index++) {
      final latestPart = latestParts[index];
      final currentPart = index < currentParts.length ? currentParts[index] : 0;
      if (latestPart != currentPart) return latestPart > currentPart;
    }
    return false;
  }
}
