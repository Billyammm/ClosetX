import 'package:flutter/material.dart';

import '../data/closetx_repository.dart';
import '../models/account.dart';
import '../models/garment.dart';
import '../state/closet_store.dart';
import '../state/session_store.dart';
import '../theme.dart';
import '../utils/network.dart';
import '../widgets/closet_widgets.dart';
import '../widgets/skeletons.dart';
import 'account_screens.dart';
import 'closet_screens.dart';
import 'messaging_screens.dart';

/// A brand's public profile: followers and published designs.
class BrandProfileScreen extends StatefulWidget {
  const BrandProfileScreen({required this.brandId, this.repository, super.key});

  final String brandId;

  /// Tests pass a fake; the app uses the real one.
  final ClosetXRepository? repository;

  @override
  State<BrandProfileScreen> createState() => _BrandProfileScreenState();
}

class _BrandProfileScreenState extends State<BrandProfileScreen> {
  late final _repository = widget.repository ?? ClosetXRepository();
  List<Garment>? _designs;
  Object? _error;
  bool _loadStarted = false;
  bool _openingChat = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loadStarted) return;
    _loadStarted = true;
    _load();
  }

  Future<void> _load() async {
    final store = ClosetStoreScope.of(context);
    final userId = SessionScope.of(context).userId;
    if (_error != null) setState(() => _error = null);
    try {
      final brandRead = _repository.loadBrandProfile(
        widget.brandId,
        userId: userId,
      );
      // Reported by the await below; this only avoids an unhandled error.
      brandRead.ignore();
      final designs = await _repository.loadPublishedDesigns(
        brandId: widget.brandId,
      );
      final brand = await brandRead;
      if (!mounted) return;
      store.setBrandProfile(brand);
      setState(() => _designs = designs);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  void _showMessage(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _toggleFollow() async {
    final userId = SessionScope.of(context).userId;
    if (userId == null) {
      _showMessage('Sign in to follow brands.');
      return;
    }
    try {
      await ClosetStoreScope.of(context).toggleFollowOptimistic(
        widget.brandId,
        (isFollowing) => _repository.setBrandFollowed(
          userId: userId,
          brandId: widget.brandId,
          isFollowing: isFollowing,
        ),
      );
    } catch (error) {
      if (mounted) _showMessage(friendlyNetworkError(error));
    }
  }

  Future<void> _toggleReleaseAlerts() async {
    final userId = SessionScope.of(context).userId;
    if (userId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Sign in to get alerts for new releases.'),
          action: SnackBarAction(
            label: 'Sign in',
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (routeContext) => LoginScreen(
                  shopperOnly: true,
                  onContinue: () => Navigator.of(routeContext).pop(),
                ),
              ),
            ),
          ),
        ),
      );
      return;
    }
    try {
      await ClosetStoreScope.of(context).toggleReleaseAlertsOptimistic(
        widget.brandId,
        (enabled, wasFollowing) => _repository.setBrandReleaseAlerts(
          userId: userId,
          brandId: widget.brandId,
          enabled: enabled,
          isFollowing: wasFollowing,
        ),
      );
    } catch (error) {
      if (mounted) _showMessage(friendlyNetworkError(error));
    }
  }

  Future<void> _message(Brand brand) async {
    if (_openingChat) return;
    _openingChat = true;
    await openDesignerChat(
      context,
      designerId: brand.ownerId!,
      designerName: brand.name,
    );
    _openingChat = false;
  }

  @override
  Widget build(BuildContext context) {
    final store = ClosetStoreScope.of(context);
    final session = SessionScope.of(context);
    final brand = store.brandProfile(widget.brandId);
    final designs = _designs;
    return Scaffold(
      appBar: AppBar(title: Text(brand?.name ?? 'Brand')),
      body: _error != null
          ? ErrorState(
              title: 'Could not load this brand',
              error: _error!,
              onRetry: _load,
            )
          : brand == null || designs == null
          ? const CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: _HeaderSkeleton()),
                SliverGridSkeleton(),
              ],
            )
          : CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                    child: _header(brand, session),
                  ),
                ),
                if (designs.isEmpty)
                  const SliverToBoxAdapter(
                    child: EmptyState(
                      icon: Icons.checkroom_outlined,
                      title: 'No designs yet',
                      message: 'Published designs will appear here.',
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
                    sliver: SliverGrid.builder(
                      itemCount: designs.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 14,
                            mainAxisSpacing: 20,
                            childAspectRatio: 0.60,
                          ),
                      itemBuilder: (context, index) {
                        final garment = designs[index];
                        return GarmentCard(
                          garment: garment,
                          linkBrand: false,
                          isSaved: store.isSaved(garment),
                          onSave: () => toggleSavedGarment(context, garment),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  ProductDetailScreen(garment: garment),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _header(Brand brand, SessionStore session) {
    final isOwn = session.isSignedIn && brand.ownerId == session.userId;
    final followIcon = Icon(
      brand.isFollowing ? Icons.check_rounded : Icons.add_rounded,
    );
    final followLabel = Text(brand.isFollowing ? 'Following' : 'Follow');
    const size = Size(0, 48);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            BrandLogo(name: brand.name, logoUrl: brand.logoUrl, size: 64),
            const SizedBox(width: 14),
            Expanded(child: BrandHeaderTitle(brand: brand)),
          ],
        ),
        if (brand.bio.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(brand.bio, style: const TextStyle(color: muted, height: 1.5)),
        ],
        if (!isOwn) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: brand.isFollowing
                    ? OutlinedButton.icon(
                        onPressed: _toggleFollow,
                        icon: followIcon,
                        label: followLabel,
                        style: OutlinedButton.styleFrom(minimumSize: size),
                      )
                    : FilledButton.icon(
                        onPressed: _toggleFollow,
                        icon: followIcon,
                        label: followLabel,
                        style: FilledButton.styleFrom(minimumSize: size),
                      ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: brand.releaseAlerts
                    ? 'Turn off new release alerts'
                    : 'Get alerts for new releases',
                onPressed: _toggleReleaseAlerts,
                isSelected: brand.releaseAlerts,
                style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                icon: const Icon(Icons.notifications_none_rounded),
                selectedIcon: const Icon(Icons.notifications_active_rounded),
              ),
              if (brand.ownerId != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _message(brand),
                    icon: const Icon(Icons.chat_bubble_outline_rounded),
                    label: const Text('Message'),
                    style: OutlinedButton.styleFrom(minimumSize: size),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _HeaderSkeleton extends StatelessWidget {
  const _HeaderSkeleton();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.fromLTRB(20, 12, 20, 20),
    child: Shimmer(
      child: Column(
        children: [
          Row(
            children: [
              Bone(width: 64, height: 64),
              SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextBone(24, width: 150),
                  SizedBox(height: 6),
                  TextBone(14, width: 110),
                  SizedBox(height: 4),
                  TextBone(13, width: 100),
                ],
              ),
            ],
          ),
          SizedBox(height: 14),
          Bone(width: double.infinity, height: 48),
        ],
      ),
    ),
  );
}

/// Brand name, then a small designer byline, then followers and location.
class BrandHeaderTitle extends StatelessWidget {
  const BrandHeaderTitle({required this.brand, super.key});

  final Brand brand;

  @override
  Widget build(BuildContext context) {
    final followers = brand.followerCount == 1 ? 'follower' : 'followers';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          brand.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: headingStyle(24),
        ),
        if (brand.designerName != null || brand.designerPhotoUrl != null) ...[
          const SizedBox(height: 6),
          _DesignerByline(
            name: brand.designerName,
            photoUrl: brand.designerPhotoUrl,
          ),
        ],
        const SizedBox(height: 4),
        Text(
          [
            '${brand.followerCount} $followers',
            if (brand.location.isNotEmpty) brand.location,
          ].join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: muted, fontSize: 13),
        ),
      ],
    );
  }
}

/// The person behind the brand: a 24 px photo with their name beside it.
class _DesignerByline extends StatelessWidget {
  const _DesignerByline({this.name, this.photoUrl});

  /// Null when the designer has not set a real name.
  final String? name;
  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    final name = this.name;
    final photoUrl = this.photoUrl;
    return Semantics(
      label: name == null ? 'Designer' : 'Designer $name',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: sage,
            foregroundImage: photoUrl == null ? null : NetworkImage(photoUrl),
            // A photo that fails to load falls back to the initial below it.
            onForegroundImageError: photoUrl == null ? null : (_, _) {},
            child: name == null
                ? const Icon(Icons.person_outline_rounded, size: 14, color: ink)
                : Text(
                    name.characters.first.toUpperCase(),
                    style: const TextStyle(
                      color: ink,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              name ?? 'Designer',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: ink,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
