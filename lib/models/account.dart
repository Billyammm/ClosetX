import 'garment.dart';

enum AccountRole {
  shopper,
  designer;

  static AccountRole parse(Object? value) =>
      value == 'designer' ? AccountRole.designer : AccountRole.shopper;
}

class FitProfile {
  const FitProfile({
    this.chestCm,
    this.waistCm,
    this.hipsCm,
    this.heightCm,
    this.preferredFit = 'regular',
  });

  factory FitProfile.fromJson(Map<String, dynamic> json) => FitProfile(
    chestCm: _number(json['chest_cm']),
    waistCm: _number(json['waist_cm']),
    hipsCm: _number(json['hips_cm']),
    heightCm: _number(json['height_cm']),
    preferredFit: (json['preferred_fit'] as String?) ?? 'regular',
  );

  final double? chestCm;
  final double? waistCm;
  final double? hipsCm;
  final double? heightCm;
  final String preferredFit;

  bool get hasMeasurements =>
      chestCm != null || waistCm != null || hipsCm != null;

  Map<String, Object?> toJson() => {
    'chest_cm': chestCm,
    'waist_cm': waistCm,
    'hips_cm': hipsCm,
    'height_cm': heightCm,
    'preferred_fit': preferredFit,
  };
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    required this.designerStatus,
    this.designerRejectionReason,
    this.fitProfile,
    this.avatarUrl,
    this.avatarPath,
  });

  factory UserProfile.fromRow(Map<String, dynamic> row) => UserProfile(
    id: row['id'] as String,
    email: (row['email'] as String?) ?? '',
    fullName: (row['full_name'] as String?) ?? '',
    role: AccountRole.parse(row['role']),
    designerStatus: (row['designer_status'] as String?) ?? 'approved',
    designerRejectionReason: row['designer_rejection_reason'] as String?,
    fitProfile: row['fit_profile'] is Map
        ? FitProfile.fromJson(
            Map<String, dynamic>.from(row['fit_profile'] as Map),
          )
        : null,
    avatarUrl: row['avatar_url'] as String?,
    avatarPath: row['avatar_path'] as String?,
  );

  final String id;
  final String email;
  final String fullName;

  /// Designer profile photo; the storage path is kept so a new one can
  /// replace it.
  final String? avatarUrl;
  final String? avatarPath;
  final AccountRole role;
  final String designerStatus;
  final String? designerRejectionReason;
  final FitProfile? fitProfile;

  bool get isDesigner => role == AccountRole.designer;
  bool get isApprovedDesigner => isDesigner && designerStatus == 'approved';
  String get displayName => fullName.trim().isEmpty ? email : fullName;
}

class DesignerNotification {
  const DesignerNotification({
    required this.id,
    required this.type,
    required this.createdAt,
    required this.isRead,
    this.status,
    this.rejectionReason,
    this.designTitle,
    this.designId,
    this.brandId,
    this.brandName,
    this.dedupeKey,
  });

  factory DesignerNotification.fromRow(Map<String, dynamic> row) =>
      DesignerNotification(
        id: row['id'] as String,
        type: row['notification_type'] as String,
        status: row['status'] as String?,
        createdAt: DateTime.parse(row['created_at'] as String),
        isRead: row['is_read'] as bool? ?? false,
        rejectionReason: row['rejection_reason'] as String?,
        designTitle: row['design_title'] as String?,
        designId: row['design_id'] as String?,
        brandId: row['brand_id'] as String?,
        brandName: row['brand_name'] as String?,
        dedupeKey: row['dedupe_key'] as String?,
      );

  final String id;
  final String type;
  final String? status;
  final DateTime createdAt;
  final bool isRead;
  final String? rejectionReason;
  final String? designTitle;
  final String? designId;
  final String? brandId;
  final String? brandName;

  /// `release:<design>`, `app_update:<version>` or `inactivity:<date>`.
  final String? dedupeKey;

  bool get isDesignSaved => type == 'design_saved';
  bool get isNewRelease => type == 'new_release';
  bool get isAppUpdate => type == 'app_update';
  bool get isInactivityNudge => type == 'inactivity_nudge';

  /// Saves and releases; everything else is a system notice.
  bool get isActivity => isDesignSaved || isNewRelease;

  String? get appVersion =>
      isAppUpdate ? dedupeKey?.substring('app_update:'.length) : null;
  bool get isDesignReviewDecision => type == 'design_review_decision';
  bool get isAccepted => status == 'approved';
}

class Brand {
  const Brand({
    required this.id,
    required this.name,
    required this.bio,
    required this.location,
    this.logoUrl,
    this.logoPath,
    this.instagramUrl,
    this.facebookUrl,
    this.externalShopUrl,
    this.ownerId,
    this.followerCount = 0,
    this.isFollowing = false,
    this.releaseAlerts = false,
    this.designerName,
    this.designerPhotoUrl,
  });

  factory Brand.fromRow(Map<String, dynamic> row) => Brand(
    id: row['id'] as String,
    name: (row['name'] as String?) ?? '',
    bio: (row['bio'] as String?) ?? '',
    location: (row['location'] as String?) ?? '',
    logoUrl: row['logo_url'] as String?,
    logoPath: row['logo_path'] as String?,
    instagramUrl: row['instagram_url'] as String?,
    facebookUrl: row['facebook_url'] as String?,
    externalShopUrl: row['external_shop_url'] as String?,
    ownerId: row['owner_id'] as String?,
  );

  final String id;
  final String name;
  final String bio;
  final String location;
  final String? logoUrl;
  final String? logoPath;
  final String? instagramUrl;
  final String? facebookUrl;
  final String? externalShopUrl;

  /// The designer to message.
  final String? ownerId;
  final int followerCount;
  final bool isFollowing;

  /// The viewer gets a notification when this brand publishes a design.
  final bool releaseAlerts;

  /// Only loaded for the public profile.
  final String? designerName;
  final String? designerPhotoUrl;

  bool get hasLogo => logoUrl?.isNotEmpty ?? false;

  Brand copyWith({
    int? followerCount,
    bool? isFollowing,
    bool? releaseAlerts,
    String? designerName,
    String? designerPhotoUrl,
  }) => Brand(
    id: id,
    name: name,
    bio: bio,
    location: location,
    logoUrl: logoUrl,
    logoPath: logoPath,
    instagramUrl: instagramUrl,
    facebookUrl: facebookUrl,
    externalShopUrl: externalShopUrl,
    ownerId: ownerId,
    followerCount: followerCount ?? this.followerCount,
    isFollowing: isFollowing ?? this.isFollowing,
    releaseAlerts: releaseAlerts ?? this.releaseAlerts,
    designerName: designerName ?? this.designerName,
    designerPhotoUrl: designerPhotoUrl ?? this.designerPhotoUrl,
  );
}

/// How a signed-out visitor is known: a secret [token] that owns their
/// threads, and the display [name] designers see.
typedef GuestIdentity = ({String token, String name});

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.message,
    required this.createdAt,
    this.selectedSize,
    this.readAt,
  });

  factory ChatMessage.fromRow(Map<String, dynamic> row) => ChatMessage(
    id: row['id'] as String,
    conversationId: row['conversation_id'] as String,
    senderId: row['sender_id'] as String?,
    message: row['message_text'] as String,
    createdAt: DateTime.parse(row['created_at'] as String),
    selectedSize: row['selected_size'] as String?,
    readAt: row['read_at'] is String
        ? DateTime.parse(row['read_at'] as String)
        : null,
  );

  final String id;
  final String conversationId;

  /// Null when a guest sent it.
  final String? senderId;
  final String message;
  final DateTime createdAt;
  final String? selectedSize;

  /// When the recipient read it; null while only sent.
  final DateTime? readAt;

  /// Read by the recipient (double check) rather than only sent.
  bool get isRead => readAt != null;
}

class Conversation {
  const Conversation({
    required this.id,
    required this.shopperId,
    required this.designerId,
    this.updatedAt,
    this.garmentId,
    this.designerName,
    this.designerLogoUrl,
    this.shopperName,
    this.shopperPhotoUrl,
    this.garmentTitle,
    this.lastMessage,
    this.lastMessageAt,
    this.deletedAt,
    this.guestDisplayName,
    this.isUnread = false,
  });

  /// [forDesigner] picks which side's unread flag and delete time apply.
  factory Conversation.fromRow(
    Map<String, dynamic> row, {
    bool forDesigner = false,
  }) => Conversation(
    id: row['id'] as String,
    shopperId: row['shopper_id'] as String?,
    designerId: row['designer_id'] as String,
    updatedAt: row['updated_at'] is String
        ? DateTime.parse(row['updated_at'] as String)
        : null,
    garmentId: row['design_id'] as String?,
    designerName: row['designer_name'] as String?,
    designerLogoUrl: row['designer_logo_url'] as String?,
    shopperName: row['shopper_name'] as String?,
    shopperPhotoUrl: row['shopper_photo_url'] as String?,
    garmentTitle: row['design_title'] as String?,
    lastMessage: row['last_message'] as String?,
    lastMessageAt: _time(row['last_message_at']),
    deletedAt: _time(
      row[forDesigner ? 'designer_deleted_at' : 'shopper_deleted_at'],
    ),
    guestDisplayName: row['guest_display_name'] as String?,
    isUnread: row[forDesigner ? 'designer_unread' : 'shopper_unread'] == true,
  );

  static DateTime? _time(Object? value) =>
      value is String ? DateTime.parse(value) : null;

  final String id;

  /// Null for a guest thread.
  final String? shopperId;
  final String designerId;
  final DateTime? updatedAt;
  final String? garmentId;
  final String? designerName;

  /// The designer's brand logo, shown to the shopper or guest.
  final String? designerLogoUrl;
  final String? shopperName;

  /// The shopper's profile photo, shown to the designer.
  final String? shopperPhotoUrl;
  final String? garmentTitle;

  /// Text of the newest message, the inbox preview.
  final String? lastMessage;

  /// Null until the first message is sent.
  final DateTime? lastMessageAt;

  /// When the viewer deleted the thread from their inbox, if they did.
  final DateTime? deletedAt;
  final String? guestDisplayName;

  /// Whether the viewer has not read the latest message.
  final bool isUnread;

  bool get isGuest => shopperId == null;

  /// Has a message, and one newer than the viewer's delete.
  bool get showsInInbox {
    final last = lastMessageAt;
    final deleted = deletedAt;
    return last != null && (deleted == null || last.isAfter(deleted));
  }
}

class DesignQuestion {
  const DesignQuestion({
    required this.id,
    required this.designId,
    required this.authorName,
    required this.question,
    required this.createdAt,
    this.answer,
    this.answeredAt,
  });

  factory DesignQuestion.fromRow(Map<String, dynamic> row) => DesignQuestion(
    id: row['id'] as String,
    designId: row['design_id'] as String,
    authorName: row['asker_name'] as String,
    question: row['question_text'] as String,
    createdAt: DateTime.parse(row['created_at'] as String),
    answer: row['designer_reply'] as String?,
    answeredAt: row['replied_at'] is String
        ? DateTime.parse(row['replied_at'] as String)
        : null,
  );

  final String id;
  final String designId;
  final String authorName;
  final String question;
  final DateTime createdAt;
  final String? answer;
  final DateTime? answeredAt;
}

class GuestInquiry {
  const GuestInquiry({
    required this.id,
    required this.designId,
    required this.designerId,
    required this.name,
    required this.contact,
    required this.selectedSize,
    required this.message,
    required this.status,
    required this.createdAt,
  });

  factory GuestInquiry.fromRow(Map<String, dynamic> row) => GuestInquiry(
    id: row['id'] as String,
    designId: row['design_id'] as String,
    designerId: row['designer_id'] as String,
    name: row['guest_name'] as String,
    contact: row['contact_info'] as String,
    selectedSize: row['selected_size'] as String?,
    message: row['message'] as String,
    status: row['is_resolved'] == true ? 'resolved' : 'new',
    createdAt: DateTime.parse(row['created_at'] as String),
  );

  final String id;
  final String designId;
  final String designerId;
  final String name;
  final String contact;
  final String? selectedSize;
  final String message;
  final String status;
  final DateTime createdAt;
}

/// A design owned by the signed-in designer, with the storage paths needed
/// to clean up its artwork.
class DesignerDesign {
  const DesignerDesign({
    required this.id,
    required this.garment,
    required this.isPublished,
    required this.reviewStatus,
    this.rejectionReason,
    required this.saveCount,
    required this.imagePaths,
  });

  final String id;
  final Garment garment;
  final bool isPublished;
  final String reviewStatus;
  final String? rejectionReason;
  final int saveCount;
  final List<String> imagePaths;
}

double? _number(Object? value) =>
    value is num ? value.toDouble() : double.tryParse('$value');
