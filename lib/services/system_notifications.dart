import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_update_service.dart';

/// Adds a signed-in shopper's system notices to their feed: an app update
/// once per version, and a nudge when they come back after
/// [inactivityWindow] or more. The server deduplicates too
/// (`add_system_notification`); the local keys only save calls.
class SystemNotifications {
  static const inactivityWindow = Duration(days: 3);

  static String lastActiveKey(String userId) => 'closetx.last_active.$userId';
  static String updateNotifiedKey(String userId) =>
      'closetx.update_notified.$userId';

  static Future<void> sync({
    required String userId,
    required Future<bool> Function(String type, {String? version}) add,
    Future<String?> Function() latestVersion =
        AppUpdateService.latestNewerVersion,
    DateTime? now,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final time = now ?? DateTime.now();

    final last = preferences.getInt(lastActiveKey(userId));
    final away =
        last != null &&
        time.difference(DateTime.fromMillisecondsSinceEpoch(last)) >=
            inactivityWindow;
    try {
      if (away) await add('inactivity_nudge');
      // Only after the nudge is stored, so a failed call tries again next time.
      await preferences.setInt(
        lastActiveKey(userId),
        time.millisecondsSinceEpoch,
      );
    } catch (error) {
      debugPrint('Could not add the inactivity notice: $error');
    }

    final version = await latestVersion();
    if (version == null ||
        preferences.getString(updateNotifiedKey(userId)) == version) {
      return;
    }
    try {
      await add('app_update', version: version);
      await preferences.setString(updateNotifiedKey(userId), version);
    } catch (error) {
      debugPrint('Could not add the update notice: $error');
    }
  }
}
