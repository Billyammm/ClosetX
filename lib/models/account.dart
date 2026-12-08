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
  );

  final String id;
  final String email;
  final String fullName;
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
      );

  final String id;
  final String type;
  final String? status;
  final DateTime createdAt;
  final bool isRead;
  final String? rejectionReason;
  final String? designTitle;

  bool get isDesignSaved => type == 'design_saved';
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

  bool get hasLogo => logoUrl?.isNotEmpty ?? false;
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.message,
    required this.createdAt,
    this.selectedSize,
  });

  factory ChatMessage.fromRow(Map<String, dynamic> row) => ChatMessage(
    id: row['id'] as String,
    conversationId: row['conversation_id'] as String,
    senderId: row['sender_id'] as String,
    message: row['message_text'] as String,
    createdAt: DateTime.parse(row['created_at'] as String),
    selectedSize: row['selected_size'] as String?,
  );

  final String id;
  final String conversationId;
  final String senderId;
  final String message;
  final DateTime createdAt;
  final String? selectedSize;
}

class Conversation {
  const Conversation({
    required this.id,
    required this.shopperId,
    required this.designerId,
    this.updatedAt,
    this.garmentId,
    this.designerName,
    this.shopperName,
    this.garmentTitle,
    this.lastMessage,
  });

  factory Conversation.fromRow(Map<String, dynamic> row) => Conversation(
    id: row['id'] as String,
    shopperId: row['shopper_id'] as String,
    designerId: row['designer_id'] as String,
    updatedAt: row['updated_at'] is String
        ? DateTime.parse(row['updated_at'] as String)
        : null,
    garmentId: row['design_id'] as String?,
    designerName: row['designer_name'] as String?,
    shopperName: row['shopper_name'] as String?,
    garmentTitle: row['design_title'] as String?,
    lastMessage: row['last_message'] as String?,
  );

  final String id;
  final String shopperId;
  final String designerId;
  final DateTime? updatedAt;
  final String? garmentId;
  final String? designerName;
  final String? shopperName;
  final String? garmentTitle;
  final String? lastMessage;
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
