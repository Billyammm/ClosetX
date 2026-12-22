import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/account.dart';
import '../models/garment.dart';
import '../services/app_update_service.dart';
import '../supabase/supabase_config.dart';
import '../utils/network.dart';

/// Picked artwork ready to upload.
class DesignImage {
  const DesignImage({
    required this.bytes,
    required this.fileName,
    required this.mimeType,
  });

  final Uint8List bytes;
  final String fileName;
  final String mimeType;

  String get extension => switch (mimeType) {
    'image/png' => 'png',
    'image/webp' => 'webp',
    _ => 'jpg',
  };
}

class NewDesign {
  const NewDesign({
    required this.title,
    required this.description,
    required this.price,
    required this.category,
    required this.shirtColorHex,
    required this.thumbnail,
    required this.front,
    required this.back,
    this.frontPrintAdjustment = const PrintFitAdjustment(),
    this.backPrintAdjustment = const PrintFitAdjustment(),
    this.genderTarget = 'unisex',
    this.garmentTemplate = 'tshirt',
    this.patternMode = 'chest_graphic',
    this.fitCut = 'Regular',
    this.impactTag = 'Local small-batch piece',
    this.isMadeToOrder = false,
    this.sizeChart = const {},
  });

  final String title;
  final String description;
  final int price;
  final String category;
  final String shirtColorHex;

  /// Product photo shoppers see in the featured list.
  final DesignImage thumbnail;
  final DesignImage front;
  final DesignImage back;
  final PrintFitAdjustment frontPrintAdjustment;
  final PrintFitAdjustment backPrintAdjustment;
  final String genderTarget;
  final String garmentTemplate;
  final String patternMode;
  final String fitCut;
  final String impactTag;
  final bool isMadeToOrder;
  final Map<String, GarmentSizeSpec> sizeChart;
}

class ClosetXRepository {
  static const _designColumns =
      'id, designer_id, brand_id, title, description, price, category, shirt_color, '
      'thumbnail_url, thumbnail_path, front_image_url, back_image_url, '
      'front_image_path, back_image_path, is_published, review_status, '
      'rejection_reason, front_print_scale, front_print_offset_x, '
      'front_print_offset_y, back_print_scale, back_print_offset_x, '
      'back_print_offset_y, gender_target, garment_template, pattern_mode, '
      'fit_cut, impact_tag, is_made_to_order, size_chart, '
      'brands(name, logo_url, instagram_url, facebook_url, external_shop_url)';
  static const _brandColumns =
      'id, owner_id, name, bio, location, logo_url, logo_path, instagram_url, '
      'facebook_url, external_shop_url';

  SupabaseClient get _client {
    final client = supabaseClient;
    if (client == null) {
      throw StateError('Supabase has not been configured.');
    }
    return client;
  }

  // ---------------------------------------------------------------------------
  // Catalog
  // ---------------------------------------------------------------------------

  /// Loads the public catalog, newest first, or one brand's part of it.
  ///
  /// Reads `designs` and the `get_published_design_stats` RPC. Open to guests
  /// and every signed-in role. RLS would also return a designer's own hidden
  /// designs, and every design to an admin, so the query keeps only published
  /// ones.
  ///
  /// Save counts and ratings are optional: if that RPC fails they stay at `0`.
  /// Throws a [FormatException] if a row has no title, front image or valid
  /// price.
  Future<List<Garment>> loadPublishedDesigns({String? brandId}) async {
    final rows = await _allPages(() {
      var query = _client
          .from('designs')
          .select(_designColumns)
          .eq('is_published', true);
      if (brandId != null) query = query.eq('brand_id', brandId);
      // id breaks ties so pages never overlap or skip a row.
      return query.order('created_at', ascending: false).order('id');
    });
    // Popularity is decoration: without it the catalog still shows.
    final stats = await _optional(
      () => _allPages(
        () => _client
            .rpc('get_published_design_stats', params: {'p_brand_id': ?brandId})
            .order('design_id'),
      ),
    );
    final statsByDesign = {
      for (final row in stats ?? const <Map<String, dynamic>>[])
        row['design_id'] as String: row,
    };
    return rows
        .map((row) {
          final stat = statsByDesign[row['id'] as String];
          return _garmentFromRow(
            row,
            saveCount: (stat?['save_count'] as num?)?.toInt() ?? 0,
            ratingAverage: (stat?['rating_average'] as num?)?.toDouble() ?? 0,
          );
        })
        .toList(growable: false);
  }

  Future<T?> _optional<T>(Future<T> Function() read) async {
    try {
      return await retryTransient(read);
    } catch (error) {
      debugPrint('Optional catalog data unavailable: $error');
      return null;
    }
  }

  static const _pageSize = 1000;

  /// Reads every row, [_pageSize] at a time: Supabase returns at most 1000
  /// rows per request by default, and silently drops the rest. [query] must
  /// have a stable order.
  // shortcut: a short page ends the read, so a server max-rows setting below
  // 1000 would still truncate; lower _pageSize if that setting is changed.
  Future<List<Map<String, dynamic>>> _allPages(
    PostgrestTransformBuilder<dynamic> Function() query,
  ) async {
    final all = <Map<String, dynamic>>[];
    while (true) {
      final page = await retryTransient(
        () => query().range(all.length, all.length + _pageSize - 1),
      );
      all.addAll((page as List).cast<Map<String, dynamic>>());
      if (page.length < _pageSize) return all;
    }
  }

  /// Calls [onChange] when a row in `designs` or `brands` changes.
  ///
  /// Open to guests and every signed-in role. RLS limits which rows send
  /// events. The caller owns the channel and closes it with
  /// [removeDesignChangesSubscription].
  RealtimeChannel subscribeToDesignChanges({
    required VoidCallback onChange,
    required void Function(RealtimeSubscribeStatus status, Object? error)
    onStatus,
  }) {
    return _client
        .channel('public-design-catalog')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'designs',
          callback: (_) => onChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'brands',
          callback: (_) => onChange(),
        )
        .subscribe(onStatus);
  }

  /// Closes a [channel] opened by [subscribeToDesignChanges].
  Future<void> removeDesignChangesSubscription(RealtimeChannel channel) async {
    await _client.removeChannel(channel);
  }

  /// Loads every design of the designer [userId], newest first, including
  /// pending, rejected and hidden ones.
  ///
  /// Reads `designs`. RLS shows unpublished rows only to their designer and to
  /// admins, so another user's id returns just their published designs. Save
  /// counts stay at `0` if [loadDesignSaveCounts] fails.
  Future<List<DesignerDesign>> loadMyDesigns(String userId) async {
    final saveCounts = await _optional(loadDesignSaveCounts);
    final saveCountsByDesign = {
      for (final row in saveCounts ?? const <Map<String, dynamic>>[])
        row['design_id'] as String: (row['save_count'] as num).toInt(),
    };
    final rows = await retryTransient(
      () => _client
          .from('designs')
          .select(_designColumns)
          .eq('designer_id', userId)
          .order('created_at', ascending: false),
    );
    return rows
        .map(
          (row) => DesignerDesign(
            id: row['id'] as String,
            garment: _garmentFromRow(row),
            isPublished: row['is_published'] == true,
            reviewStatus: (row['review_status'] as String?) ?? 'approved',
            rejectionReason: row['rejection_reason'] as String?,
            saveCount: saveCountsByDesign[row['id'] as String] ?? 0,
            imagePaths: [
              row['thumbnail_path'] as String?,
              row['front_image_path'] as String?,
              row['back_image_path'] as String?,
            ].nonNulls.toList(),
          ),
        )
        .toList(growable: false);
  }

  /// Loads `design_id` and `save_count` rows from `get_design_save_counts`.
  ///
  /// Approved designers get their own designs; admins get all of them. Throws a
  /// [PostgrestException] for guests, shoppers and unapproved designers.
  Future<List<Map<String, dynamic>>> loadDesignSaveCounts() async {
    final rows = await _client.rpc('get_design_save_counts');
    return (rows as List).cast<Map<String, dynamic>>();
  }

  /// Loads the ids of the designs that [shopperId] saved.
  ///
  /// Reads `saved_designs`. RLS returns a user's own rows only (all rows to
  /// admins), so another shopper's id gives an empty set.
  Future<Set<String>> loadSavedDesignIds(String shopperId) async {
    final rows = await retryTransient(
      () => _client
          .from('saved_designs')
          .select('design_id')
          .eq('shopper_id', shopperId),
    );
    return rows.map((row) => row['design_id'] as String).toSet();
  }

  /// Saves or unsaves a design for [shopperId], the signed-in user.
  ///
  /// Writes `saved_designs`. RLS allows saving only from a shopper account, and
  /// only a design that is published and approved; otherwise this throws a
  /// [PostgrestException]. Saving twice, or unsaving a design that is not saved,
  /// does nothing.
  Future<void> setDesignSaved({
    required String shopperId,
    required String designId,
    required bool isSaved,
  }) async {
    if (isSaved) {
      try {
        await _client.from('saved_designs').insert({
          'shopper_id': shopperId,
          'design_id': designId,
        });
      } on PostgrestException catch (error) {
        if (error.code != '23505') rethrow;
      }
    } else {
      await _client
          .from('saved_designs')
          .delete()
          .eq('shopper_id', shopperId)
          .eq('design_id', designId);
    }
  }

  Garment _garmentFromRow(
    Map<String, dynamic> row, {
    int saveCount = 0,
    double ratingAverage = 0,
  }) {
    final rawPrice = row['price'];
    final price = rawPrice is num
        ? rawPrice.round()
        : int.tryParse('$rawPrice');
    if (price == null || price < 0) {
      throw FormatException('Design ${row['id']} has an invalid price.');
    }
    final brand = row['brands'];
    final brandName = brand is Map ? _optionalString(brand['name']) : null;
    final brandLogoUrl = brand is Map
        ? _optionalString(brand['logo_url'])
        : null;
    final sizeChartRaw = row['size_chart'];
    final sizeChart = <String, GarmentSizeSpec>{};
    if (sizeChartRaw is Map) {
      for (final entry in sizeChartRaw.entries) {
        if (entry.value is Map) {
          sizeChart[entry.key.toString()] = GarmentSizeSpec.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
    }
    final frontImageUrl = _requiredString(row, 'front_image_url');
    final shirtColorHex = _optionalString(row['shirt_color']);

    return Garment(
      id: 'supabase:${row['id']}',
      name: _requiredString(row, 'title'),
      designer: brandName ?? 'ClosetX Designer',
      designerLogoUrl: brandLogoUrl,
      price: price,
      category: _optionalString(row['category']) ?? 'T-Shirts',
      imageUrl: _optionalString(row['thumbnail_url']) ?? frontImageUrl,
      frontImageUrl: frontImageUrl,
      backImageUrl: _optionalString(row['back_image_url']),
      frontPrintAdjustment: PrintFitAdjustment(
        scale: _doubleValue(row['front_print_scale'], fallback: 1),
        offsetX: _doubleValue(row['front_print_offset_x'], fallback: 0),
        offsetY: _doubleValue(row['front_print_offset_y'], fallback: 0),
      ),
      backPrintAdjustment: PrintFitAdjustment(
        scale: _doubleValue(row['back_print_scale'], fallback: 1),
        offsetX: _doubleValue(row['back_print_offset_x'], fallback: 0),
        offsetY: _doubleValue(row['back_print_offset_y'], fallback: 0),
      ),
      color: _colorFromHex(shirtColorHex ?? '#F2F2F2'),
      shirtColorHex: shirtColorHex,
      impact: _optionalString(row['impact_tag']) ?? 'Ready for 3D try-on',
      description:
          _optionalString(row['description']) ??
          'A design from the ClosetX community.',
      saveCount: saveCount,
      ratingAverage: ratingAverage,
      designerId: _optionalString(row['designer_id']),
      brandId: _optionalString(row['brand_id']),
      genderTarget: _optionalString(row['gender_target']) ?? 'unisex',
      garmentTemplate: _optionalString(row['garment_template']) ?? 'tshirt',
      patternMode: _optionalString(row['pattern_mode']) ?? 'chest_graphic',
      fitCut: _optionalString(row['fit_cut']) ?? 'Regular',
      impactTag: _optionalString(row['impact_tag']),
      isMadeToOrder: row['is_made_to_order'] == true,
      sizeChart: sizeChart,
      instagramUrl: brand is Map
          ? _optionalString(brand['instagram_url'])
          : null,
      facebookUrl: brand is Map ? _optionalString(brand['facebook_url']) : null,
      externalShopUrl: brand is Map
          ? _optionalString(brand['external_shop_url'])
          : null,
    );
  }

  // ---------------------------------------------------------------------------
  // Accounts
  // ---------------------------------------------------------------------------

  static const _profileColumns =
      'id, email, full_name, role, designer_status, '
      'designer_rejection_reason, fit_profile, avatar_url, avatar_path';

  Future<UserProfile?> loadProfile(String userId) async {
    final row = await retryTransient(
      () => _client
          .from('profiles')
          .select(_profileColumns)
          .eq('id', userId)
          .maybeSingle(),
    );
    return row == null ? null : UserProfile.fromRow(row);
  }

  Future<UserProfile> updateFullName(String userId, String fullName) async {
    final row = await _client
        .from('profiles')
        .update({'full_name': fullName})
        .eq('id', userId)
        .select(_profileColumns)
        .single();
    return UserProfile.fromRow(row);
  }

  /// Uploads [photo] and points the profile at it. The file name changes on
  /// every upload, so the public URL never serves a cached image.
  Future<UserProfile> updateProfilePhoto({
    required UserProfile profile,
    required DesignImage photo,
  }) async {
    final storage = _client.storage.from(avatarsBucket);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final path = '${profile.id}/avatar-$stamp.${photo.extension}';
    await storage.uploadBinary(
      path,
      photo.bytes,
      fileOptions: FileOptions(contentType: photo.mimeType),
    );
    try {
      final row = await _client
          .from('profiles')
          .update({
            'avatar_url': storage.getPublicUrl(path),
            'avatar_path': path,
          })
          .eq('id', profile.id)
          .select(_profileColumns)
          .single();
      final oldPath = profile.avatarPath;
      if (oldPath != null && oldPath != path) {
        // Photos not yet moved still sit in design-images under {id}/profile/.
        final oldBucket = oldPath.contains('/profile/')
            ? _client.storage.from(designImagesBucket)
            : storage;
        await oldBucket.remove([oldPath]).catchError((_) => <FileObject>[]);
      }
      return UserProfile.fromRow(row);
    } catch (error) {
      // After a network drop the row may already point at the new file.
      if (!isTransientNetworkError(error)) {
        await storage.remove([path]).catchError((_) => <FileObject>[]);
      }
      rethrow;
    }
  }

  Future<List<DesignerNotification>> loadDesignerNotifications(
    String designerId,
  ) async {
    final rows = await retryTransient(
      () => _client
          .from('designer_application_notifications')
          .select(
            'id, notification_type, status, rejection_reason, design_title, '
            'design_id, brand_id, brand_name, dedupe_key, created_at, is_read',
          )
          .eq('designer_id', designerId)
          .order('created_at', ascending: false),
    );
    final notifications = rows.map(DesignerNotification.fromRow).toList();
    // Only ask the platform for its version when there is an update notice.
    if (notifications.any((n) => n.isAppUpdate)) {
      final stale = <DesignerNotification>{};
      for (final n in notifications.where((n) => n.isAppUpdate)) {
        if (!await AppUpdateService.noticeApplies(n.appVersion)) stale.add(n);
      }
      notifications.removeWhere(stale.contains);
    }
    return notifications;
  }

  Future<void> markDesignerNotificationRead(String notificationId) async {
    await _client
        .from('designer_application_notifications')
        .update({'is_read': true})
        .eq('id', notificationId);
  }

  Future<void> markAllDesignerNotificationsRead(String designerId) async {
    await _client
        .from('designer_application_notifications')
        .update({'is_read': true})
        .eq('designer_id', designerId)
        .eq('is_read', false);
  }

  /// Adds an `app_update` (for [version]) or `inactivity_nudge` notice for
  /// the signed-in user. The server deduplicates; returns whether one was added.
  Future<bool> addSystemNotification(String type, {String? version}) async {
    final added = await _client.rpc(
      'add_system_notification',
      params: {'p_type': type, 'p_version': version},
    );
    return added == true;
  }

  RealtimeChannel subscribeToDesignerNotifications({
    required String designerId,
    required VoidCallback onChange,
    required void Function(RealtimeSubscribeStatus status, Object? error)
    onStatus,
  }) {
    return _client
        .channel('designer-application-notifications-$designerId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'designer_application_notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'designer_id',
            value: designerId,
          ),
          callback: (_) => onChange(),
        )
        .subscribe(onStatus);
  }

  Future<void> removeDesignerNotificationsSubscription(
    RealtimeChannel channel,
  ) async {
    await _client.removeChannel(channel);
  }

  Future<Brand?> loadBrandFor(String userId) async {
    final row = await retryTransient(
      () => _client
          .from('brands')
          .select(_brandColumns)
          .eq('owner_id', userId)
          .maybeSingle(),
    );
    return row == null ? null : Brand.fromRow(row);
  }

  /// The public view of a brand. [userId] fills in whether they follow it.
  Future<Brand> loadBrandProfile(String brandId, {String? userId}) async {
    final row = await retryTransient(
      () => _client
          .from('brands')
          .select(_brandColumns)
          .eq('id', brandId)
          .single(),
    );
    final count = await retryTransient(
      () => _client.rpc(
        'get_brand_follower_count',
        params: {'p_brand_id': brandId},
      ),
    );
    final follow = userId == null
        ? null
        : await retryTransient(
            () => _client
                .from('brand_follows')
                .select('brand_id, notify_releases')
                .eq('brand_id', brandId)
                .eq('user_id', userId)
                .maybeSingle(),
          );
    final designerName = await _optional(
      () => _client.rpc(
        'get_brand_designer_name',
        params: {'p_brand_id': brandId},
      ),
    );
    // Optional like the name: without it the page still loads.
    final designerPhoto = await _optional(
      () => _client.rpc(
        'get_brand_designer_photo',
        params: {'p_brand_id': brandId},
      ),
    );
    return Brand.fromRow(row).copyWith(
      designerName: designerName as String?,
      designerPhotoUrl: designerPhoto as String?,
      followerCount: (count as num).toInt(),
      isFollowing: follow != null,
      releaseAlerts: follow?['notify_releases'] == true,
    );
  }

  Future<void> setBrandFollowed({
    required String userId,
    required String brandId,
    required bool isFollowing,
  }) async {
    if (isFollowing) {
      try {
        await _client.from('brand_follows').insert({
          'user_id': userId,
          'brand_id': brandId,
        });
      } on PostgrestException catch (error) {
        if (error.code != '23505') rethrow;
      }
    } else {
      await _client
          .from('brand_follows')
          .delete()
          .eq('user_id', userId)
          .eq('brand_id', brandId);
    }
  }

  /// Turns release alerts on or off. Turning them on for a brand the user
  /// does not follow follows it too.
  Future<void> setBrandReleaseAlerts({
    required String userId,
    required String brandId,
    required bool enabled,
    required bool isFollowing,
  }) async {
    if (isFollowing) {
      await _client
          .from('brand_follows')
          .update({'notify_releases': enabled})
          .eq('user_id', userId)
          .eq('brand_id', brandId);
      return;
    }
    try {
      await _client.from('brand_follows').insert({
        'user_id': userId,
        'brand_id': brandId,
        'notify_releases': enabled,
      });
    } on PostgrestException catch (error) {
      if (error.code != '23505') rethrow;
      // Followed from another device meanwhile: set the flag on that row.
      await setBrandReleaseAlerts(
        userId: userId,
        brandId: brandId,
        enabled: enabled,
        isFollowing: true,
      );
    }
  }

  /// Creates or updates the designer's brand. A new [logo] replaces the
  /// previous one, which is then removed from storage.
  Future<Brand> saveBrand({
    required String userId,
    Brand? existing,
    required String name,
    required String bio,
    required String location,
    DesignImage? logo,
    String? instagramUrl,
    String? facebookUrl,
    String? externalShopUrl,
  }) async {
    final storage = _client.storage.from(designImagesBucket);
    final values = <String, Object?>{
      'name': name,
      'bio': bio,
      'location': location,
      'instagram_url': instagramUrl?.trim() ?? existing?.instagramUrl ?? '',
      'facebook_url': facebookUrl?.trim() ?? existing?.facebookUrl ?? '',
      'external_shop_url':
          externalShopUrl?.trim() ?? existing?.externalShopUrl ?? '',
    };
    // An earlier attempt may have created the brand before the connection dropped.
    existing ??= await loadBrandFor(userId);
    String? logoPath;
    try {
      final query = existing == null
          ? _client.from('brands').insert({...values, 'owner_id': userId})
          : _client.from('brands').update(values).eq('id', existing.id);
      var row = await query.select(_brandColumns).single();
      if (logo != null) {
        final stamp = DateTime.now().microsecondsSinceEpoch;
        logoPath = '$userId/${row['id']}/brand/logo-$stamp.${logo.extension}';
        await storage.uploadBinary(
          logoPath,
          logo.bytes,
          fileOptions: FileOptions(contentType: logo.mimeType),
        );
        row = await _client
            .from('brands')
            .update({
              'logo_url': storage.getPublicUrl(logoPath),
              'logo_path': logoPath,
            })
            .eq('id', row['id'])
            .select(_brandColumns)
            .single();
      }
      final oldLogoPath = existing?.logoPath;
      if (logoPath != null && oldLogoPath != null && oldLogoPath != logoPath) {
        await storage.remove([oldLogoPath]).catchError((_) => <FileObject>[]);
      }
      return Brand.fromRow(row);
    } catch (error) {
      // After a network drop the row may already point at the new logo.
      if (logoPath != null && !isTransientNetworkError(error)) {
        await storage.remove([logoPath]).catchError((_) => <FileObject>[]);
      }
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // Design uploads
  // ---------------------------------------------------------------------------

  /// Uploads a design's three images and adds it as pending review.
  ///
  /// Writes bucket `design-images` under `{userId}/{brandId}/designs/`, then
  /// `designs`. RLS allows approved designers only, with [userId] as themselves
  /// and their own [brand]. A new design is never public: an admin has to
  /// approve it first.
  ///
  /// Throws a [StorageException] or [PostgrestException] if either write is
  /// refused. Uploaded files are then removed, unless the connection dropped
  /// while saving the row, because the row may exist and need them.
  Future<void> createDesign({
    required String userId,
    required Brand brand,
    required NewDesign design,
  }) async {
    final storage = _client.storage.from(designImagesBucket);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final designPath = '$userId/${brand.id}/designs/$stamp';
    final thumbnailPath = '$designPath/thumbnail.${design.thumbnail.extension}';
    final frontPath = '$designPath/front.${design.front.extension}';
    final backPath = '$designPath/back.${design.back.extension}';
    final uploaded = <String>[];
    var inserting = false;

    try {
      for (final (path, image) in [
        (thumbnailPath, design.thumbnail),
        (frontPath, design.front),
        (backPath, design.back),
      ]) {
        await storage.uploadBinary(
          path,
          image.bytes,
          fileOptions: FileOptions(contentType: image.mimeType),
        );
        uploaded.add(path);
      }

      inserting = true;
      await _client.from('designs').insert({
        'brand_id': brand.id,
        'designer_id': userId,
        'title': design.title,
        'description': design.description,
        'price': design.price,
        'category': design.category,
        'shirt_color': design.shirtColorHex,
        'thumbnail_url': storage.getPublicUrl(thumbnailPath),
        'thumbnail_path': thumbnailPath,
        'front_image_url': storage.getPublicUrl(frontPath),
        'back_image_url': storage.getPublicUrl(backPath),
        'front_image_path': frontPath,
        'back_image_path': backPath,
        'front_print_scale': design.frontPrintAdjustment.scale,
        'front_print_offset_x': design.frontPrintAdjustment.offsetX,
        'front_print_offset_y': design.frontPrintAdjustment.offsetY,
        'back_print_scale': design.backPrintAdjustment.scale,
        'back_print_offset_x': design.backPrintAdjustment.offsetX,
        'back_print_offset_y': design.backPrintAdjustment.offsetY,
        'gender_target': design.genderTarget,
        'garment_template': design.garmentTemplate,
        'pattern_mode': design.patternMode,
        'fit_cut': design.fitCut,
        'impact_tag': design.impactTag,
        'is_made_to_order': design.isMadeToOrder,
        'size_chart': {
          for (final entry in design.sizeChart.entries)
            entry.key: entry.value.toJson(),
        },
      });
    } catch (error) {
      // A drop during the insert may still have saved the row: keep the files.
      final mayHaveSaved = inserting && isTransientNetworkError(error);
      if (uploaded.isNotEmpty && !mayHaveSaved) {
        await storage.remove(uploaded).catchError((_) => <FileObject>[]);
      }
      rethrow;
    }
  }

  /// Shows or hides a design in the shop.
  ///
  /// Updates `designs`. RLS allows the design's own designer and admins.
  /// Throws a [PostgrestException] if a designer does this before the design is
  /// approved.
  ///
  /// Anyone else gets **no error**: RLS matches no row, so nothing changes.
  Future<void> setPublished(String designId, bool isPublished) async {
    await _client
        .from('designs')
        .update({'is_published': isPublished})
        .eq('id', designId);
  }

  /// Loads the reviews of a design, newest first.
  ///
  /// Reads `design_reviews`. Open to guests and every signed-in role, but only
  /// while the design is published: a hidden design returns an empty list, even
  /// to its designer.
  Future<List<DesignReview>> loadDesignReviews(String designId) async {
    final rows = await retryTransient(
      () => _client
          .from('design_reviews')
          .select('rating, comment, author_name, created_at, user_id')
          .eq('design_id', designId)
          .order('created_at', ascending: false),
    );
    final userId = _client.auth.currentUser?.id;
    return rows
        .map(
          (row) => DesignReview(
            rating: row['rating'] as int,
            comment: row['comment'] as String,
            authorName:
                (row['author_name'] as String?)?.trim().isNotEmpty == true
                ? row['author_name'] as String
                : 'Shopper',
            createdAt: DateTime.parse(row['created_at'] as String),
            isMine: row['user_id'] == userId,
          ),
        )
        .toList(growable: false);
  }

  /// Adds the signed-in user's review, or replaces their earlier one.
  ///
  /// Writes `design_reviews`. RLS allows a new review from any signed-in user on
  /// a published design that is not their own, and lets users change only their
  /// own review. A trigger sets the public name from the user's profile, so the
  /// name sent here is ignored.
  ///
  /// Throws an [AuthException] when signed out, or a [PostgrestException] when
  /// RLS refuses a new review.
  Future<void> submitDesignReview({
    required String designId,
    required int rating,
    required String comment,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AuthException('Sign in to rate and comment on a design.');
    }
    final metadataName = user.userMetadata?['full_name'];
    final authorName = metadataName is String && metadataName.trim().isNotEmpty
        ? metadataName.trim()
        : (user.email?.split('@').first ?? 'Shopper');
    final existing = await retryTransient(
      () => _client
          .from('design_reviews')
          .select('id')
          .eq('design_id', designId)
          .eq('user_id', user.id)
          .maybeSingle(),
    );
    final values = {
      'author_name': authorName,
      'rating': rating,
      'comment': comment.trim(),
    };
    if (existing != null) {
      await _client
          .from('design_reviews')
          .update(values)
          .eq('id', existing['id']);
      return;
    }
    await _client.from('design_reviews').insert({
      ...values,
      'design_id': designId,
      'user_id': user.id,
    });
  }

  Future<void> submitFeedback({
    required String authorName,
    required String authorEmail,
    required String message,
    required int rating,
  }) async {
    final user = supabaseClient?.auth.currentUser;
    await _client.from('feedback').insert({
      'user_id': user?.id,
      'author_name': authorName.trim(),
      'author_email': authorEmail.trim(),
      'message': message.trim(),
      'rating': rating,
    });
  }

  /// Pass [shopperId] when signed in, otherwise [guest]. Without a [garment]
  /// the thread is about the brand in general. A new thread stays out of both
  /// inboxes until its first message.
  Future<String> createOrGetConversation({
    String? shopperId,
    GuestIdentity? guest,
    required String designerId,
    Garment? garment,
  }) async {
    final designId = garment == null ? null : _databaseDesignId(garment.id);
    if (shopperId == null) {
      final id = await _client.rpc(
        'guest_open_conversation',
        params: {
          'p_token': guest!.token,
          'p_name': guest.name,
          'p_designer_id': designerId,
          'p_design_id': designId,
        },
      );
      return id as String;
    }
    Future<String?> findExisting() async {
      final rows = await retryTransient(() {
        final query = _client
            .from('conversations')
            .select('id')
            .eq('shopper_id', shopperId)
            .eq('designer_id', designerId);
        return (designId == null
                ? query.isFilter('design_id', null)
                : query.eq('design_id', designId))
            .limit(1);
      });
      return rows.isEmpty ? null : rows.first['id'] as String;
    }

    final existing = await findExisting();
    if (existing != null) return existing;
    try {
      final row = await _client
          .from('conversations')
          .insert({
            'shopper_id': shopperId,
            'designer_id': designerId,
            'design_id': designId,
          })
          .select('id')
          .single();
      return row['id'] as String;
    } on PostgrestException catch (error) {
      // Another request (e.g. a double tap) created it first.
      if (error.code != '23505') rethrow;
      final id = await findExisting();
      if (id == null) rethrow;
      return id;
    }
  }

  /// Adds each row's brand name and logo (`designer_name`,
  /// `designer_logo_url`), looking up each designer's brand once per [cache].
  /// A failed lookup keeps the rows, with the fallback title and an initial.
  Future<List<Map<String, dynamic>>> _withBrands(
    List<Map<String, dynamic>> rows,
    Map<String, ({String name, String? logoUrl})> cache,
  ) async {
    final unknown = {
      for (final row in rows) row['designer_id'] as String,
    }.difference(cache.keys.toSet());
    if (unknown.isNotEmpty) {
      final brands = await _optional(
        () => _client
            .from('brands')
            .select('owner_id, name, logo_url')
            .inFilter('owner_id', unknown.toList()),
      );
      for (final brand in brands ?? const <Map<String, dynamic>>[]) {
        cache[brand['owner_id'] as String] = (
          name: brand['name'] as String,
          logoUrl: brand['logo_url'] as String?,
        );
      }
    }
    return [
      for (final row in rows)
        {
          ...row,
          'designer_name':
              cache[row['designer_id']]?.name ?? row['designer_name'],
          'designer_logo_url': cache[row['designer_id']]?.logoUrl,
        },
    ];
  }

  Stream<List<Conversation>> watchShopperConversations(String shopperId) {
    // Realtime rows cannot join, so brands are looked up once each.
    final brands = <String, ({String name, String? logoUrl})>{};
    return _client
        .from('conversations')
        .stream(primaryKey: ['id'])
        .eq('shopper_id', shopperId)
        .order('updated_at', ascending: false)
        .asyncMap((all) async {
          // Realtime filters only on one column, so hide here.
          final rows = all
              .where((row) => Conversation.fromRow(row).showsInInbox)
              .toList(growable: false);
          return (await _withBrands(
            rows,
            brands,
          )).map(Conversation.fromRow).toList(growable: false);
        });
  }

  Stream<List<Conversation>> watchDesignerConversations(String designerId) {
    // Shopper names and photos, fetched again only when a new shopper writes.
    final shoppers = <String, ({String? name, String? photoUrl})>{};
    return _client
        .from('conversations')
        .stream(primaryKey: ['id'])
        .eq('designer_id', designerId)
        .order('updated_at', ascending: false)
        .asyncMap((all) async {
          final rows = all
              .where(
                (row) =>
                    Conversation.fromRow(row, forDesigner: true).showsInInbox,
              )
              .toList(growable: false);
          final unknown = {
            for (final row in rows) ?row['shopper_id'] as String?,
          }.difference(shoppers.keys.toSet());
          if (unknown.isNotEmpty) {
            // A failed lookup keeps the inbox, with "Shopper" and an initial.
            final profiles = await _optional(
              () => _client.rpc('get_conversation_shopper_profiles'),
            );
            for (final profile in (profiles as List?) ?? const []) {
              final name = (profile['full_name'] as String?)?.trim();
              shoppers[profile['shopper_id'] as String] = (
                name: name == null || name.isEmpty ? null : name,
                photoUrl: profile['avatar_url'] as String?,
              );
            }
          }
          return [
            for (final row in rows)
              Conversation.fromRow({
                ...row,
                'shopper_name': shoppers[row['shopper_id']]?.name,
                'shopper_photo_url': shoppers[row['shopper_id']]?.photoUrl,
              }, forDesigner: true),
          ];
        });
  }

  Stream<List<ChatMessage>> watchMessages(String conversationId) => _client
      .from('messages')
      .stream(primaryKey: ['id'])
      .eq('conversation_id', conversationId)
      // Stream order() defaults to descending; chat reads oldest first.
      .order('created_at', ascending: true)
      .map((rows) => rows.map(ChatMessage.fromRow).toList(growable: false));

  // Guests cannot use Realtime (it needs table access), so they poll.
  Stream<List<Conversation>> watchGuestConversations(
    String token, {
    Duration every = const Duration(seconds: 3),
  }) {
    final brands = <String, ({String name, String? logoUrl})>{};
    return _poll(every: every, () async {
      final rows = await _client.rpc(
        'guest_list_conversations',
        params: {'p_token': token},
      );
      return (await _withBrands(
        (rows as List).cast<Map<String, dynamic>>(),
        brands,
      )).map(Conversation.fromRow).toList(growable: false);
    });
  }

  Stream<List<ChatMessage>> watchGuestMessages(
    String token,
    String conversationId,
  ) => _poll(() async {
    final rows = await _client.rpc(
      'guest_load_messages',
      params: {'p_token': token, 'p_conversation_id': conversationId},
    );
    return (rows as List)
        .cast<Map<String, dynamic>>()
        .map(ChatMessage.fromRow)
        .toList(growable: false);
  });

  Stream<T> _poll<T>(
    Future<T> Function() read, {
    Duration every = const Duration(seconds: 3),
  }) async* {
    T? last;
    while (true) {
      try {
        last = await retryTransient(read);
      } catch (error) {
        // After the first load, a dropped connection keeps the last result.
        if (last == null || !isTransientNetworkError(error)) rethrow;
      }
      // Yielding on every pass is also where a cancelled stream stops.
      yield last as T;
      await Future<void>.delayed(every);
      // No requests while the app or browser tab is in the background.
      while ((WidgetsBinding.instance.lifecycleState ??
              AppLifecycleState.resumed) !=
          AppLifecycleState.resumed) {
        await Future<void>.delayed(every);
      }
    }
  }

  /// Marks the caller's side only. Pass [guest] when signed out. Marking read
  /// also stamps `read_at` on the messages the caller received, which reaches
  /// the sender through Realtime (signed in) or the next poll (guest).
  Future<void> setConversationUnread(
    String conversationId,
    bool unread, {
    GuestIdentity? guest,
  }) async {
    await _client.rpc(
      guest == null
          ? 'set_conversation_unread'
          : 'guest_set_conversation_unread',
      params: {
        'p_token': ?guest?.token,
        'p_conversation_id': conversationId,
        'p_unread': unread,
      },
    );
  }

  /// Hides the thread and its messages so far from the caller only; the
  /// other side keeps theirs. A newer message brings it back.
  Future<void> deleteConversation(
    String conversationId, {
    GuestIdentity? guest,
  }) async {
    await _client.rpc(
      guest == null ? 'hide_conversation' : 'guest_delete_conversation',
      params: {'p_token': ?guest?.token, 'p_conversation_id': conversationId},
    );
  }

  Future<void> sendMessage({
    required String conversationId,
    String? senderId,
    GuestIdentity? guest,
    required String message,
    String? selectedSize,
  }) async {
    final text = message.trim();
    if (text.isEmpty) throw ArgumentError.value(message, 'message');
    if (senderId == null) {
      await _client.rpc(
        'guest_send_message',
        params: {
          'p_token': guest!.token,
          'p_name': guest.name,
          'p_conversation_id': conversationId,
          'p_message': text,
          'p_selected_size': selectedSize,
        },
      );
      return;
    }
    await _client.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': senderId,
      'message_text': text,
      'selected_size': selectedSize,
    });
  }

  Future<List<DesignQuestion>> loadDesignerQuestions(String designerId) async {
    final rows = await retryTransient(
      () => _client
          .from('design_questions')
          .select(
            'id, design_id, asker_name, question_text, designer_reply, replied_at, '
            'created_at, designs!inner(designer_id)',
          )
          .eq('designs.designer_id', designerId)
          .order('created_at', ascending: false),
    );
    return rows.map(DesignQuestion.fromRow).toList(growable: false);
  }

  Stream<List<DesignQuestion>> watchDesignQuestions(String designId) => _client
      .from('design_questions')
      .stream(primaryKey: ['id'])
      .eq('design_id', _databaseDesignId(designId))
      .order('created_at', ascending: false)
      .map((rows) => rows.map(DesignQuestion.fromRow).toList(growable: false));

  Future<void> submitDesignQuestion({
    required String designId,
    required String authorName,
    required String question,
  }) async {
    await _client.from('design_questions').insert({
      'design_id': _databaseDesignId(designId),
      'user_id': _client.auth.currentUser?.id,
      'asker_name': authorName.trim(),
      'question_text': question.trim(),
    });
  }

  Future<void> answerDesignQuestion({
    required String questionId,
    required String answer,
  }) async {
    await _client
        .from('design_questions')
        .update({
          'designer_reply': answer.trim(),
          'replied_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', questionId);
  }

  /// Deletes a design, then its images from bucket `design-images`.
  ///
  /// RLS allows only the design's own designer. Admins use the
  /// `admin-remove-design` Edge Function from the dashboard instead.
  ///
  /// Anyone else gets **no error**: RLS matches no row, so nothing is deleted.
  /// Failing to remove the images is ignored, which can leave unused files.
  Future<void> deleteDesign(DesignerDesign design) async {
    await _client.from('designs').delete().eq('id', design.id);
    await _client.storage
        .from(designImagesBucket)
        .remove(design.imagePaths)
        .catchError((_) => <FileObject>[]);
  }

  // ---------------------------------------------------------------------------

  String _requiredString(Map<String, dynamic> row, String key) {
    final value = _optionalString(row[key]);
    if (value == null) {
      throw FormatException('Design ${row['id']} is missing "$key".');
    }
    return value;
  }

  String? _optionalString(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  double _doubleValue(Object? value, {required double fallback}) =>
      value is num ? value.toDouble() : fallback;

  String _databaseDesignId(String id) =>
      id.startsWith('supabase:') ? id.substring('supabase:'.length) : id;
}

Color _colorFromHex(String hex) {
  final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
  return value == null ? const Color(0xFFE8E2D8) : Color(0xFF000000 | value);
}
