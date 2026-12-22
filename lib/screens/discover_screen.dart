import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/closetx_repository.dart';
import '../models/account.dart';
import '../models/garment.dart';
import '../state/closet_store.dart';
import '../state/session_store.dart';
import '../supabase/supabase_config.dart';
import '../theme.dart';
import '../utils/network.dart';
import '../widgets/closet_widgets.dart';
import '../widgets/skeletons.dart';
import '../services/app_update_service.dart';
import '../services/system_notifications.dart';
import 'account_screens.dart';
import 'brand_profile_screen.dart';
import 'closet_screens.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  String _category = 'All';
  String _gender = 'All';
  final _repository = ClosetXRepository();
  String? _savedOwnerKey;
  RealtimeChannel? _designChangesChannel;
  Timer? _catalogRefreshTimer;

  @override
  void initState() {
    super.initState();
    if (isSupabaseConfigured) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _loadDesigns();
        _subscribeToDesignChanges();
      });
    }
  }

  void _subscribeToDesignChanges() {
    _designChangesChannel = _repository.subscribeToDesignChanges(
      onChange: _scheduleCatalogRefresh,
      onStatus: (status, error) {
        if (status == RealtimeSubscribeStatus.subscribed) {
          _scheduleCatalogRefresh();
        } else if (status == RealtimeSubscribeStatus.channelError ||
            status == RealtimeSubscribeStatus.timedOut) {
          debugPrint('Design catalog realtime subscription failed: $error');
        }
      },
    );
  }

  void _scheduleCatalogRefresh() {
    _catalogRefreshTimer?.cancel();
    _catalogRefreshTimer = Timer(const Duration(milliseconds: 400), () {
      if (mounted) unawaited(_loadDesigns());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = SessionScope.of(context);
    final role = session.profile?.role.name ?? 'unknown';
    final ownerKey = '${session.userId ?? 'guest'}:$role';
    if (ownerKey == _savedOwnerKey) return;
    _savedOwnerKey = ownerKey;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ClosetStoreScope.of(context).replaceSavedIds(const []);
      _loadSavedDesigns();
    });
  }

  Future<void> _loadDesigns() async {
    await refreshCatalog(context);
    if (mounted) await _loadSavedDesigns();
  }

  Future<void> _loadSavedDesigns() async {
    final session = SessionScope.of(context);
    await session.ensureProfileLoaded();
    if (!mounted) return;
    if (!session.isShopper || session.userId == null) {
      ClosetStoreScope.of(context).replaceSavedIds(const []);
      return;
    }
    try {
      final ids = await _repository.loadSavedDesignIds(session.userId!);
      if (!mounted) return;
      ClosetStoreScope.of(
        context,
      ).replaceSavedIds(ids.map((id) => 'supabase:$id'));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyNetworkError(error))));
      }
    }
  }

  @override
  void dispose() {
    _catalogRefreshTimer?.cancel();
    final channel = _designChangesChannel;
    if (channel != null) {
      unawaited(_repository.removeDesignChangesSubscription(channel));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = ClosetStoreScope.of(context);
    final allGarments = store.garments;
    // A reload keeps showing what is already loaded.
    final isLoadingDatabase = store.isLoadingCatalog && allGarments.isEmpty;
    final databaseError = allGarments.isEmpty ? store.catalogError : null;
    const categories = [
      'T-Shirts',
      'Polo Shirts',
      'Crop Tops',
      'Blouses',
      'Dresses',
      'Gowns',
      'Skirts',
      'Hoodies',
    ];
    const genders = ['All', 'Women', 'Men', 'Unisex'];
    final garments = allGarments.where((garment) {
      final categoryMatches =
          _category == 'All' || garment.filterCategory == _category;
      final genderMatches =
          _gender == 'All' || garment.genderTarget == _gender.toLowerCase();
      return categoryMatches && genderMatches;
    }).toList();
    final newestOrder = {
      for (final entry in allGarments.asMap().entries)
        entry.value.id: entry.key,
    };
    int compareFeatured(Garment first, Garment second) {
      final firstScore = first.ratingAverage * 20 + first.saveCount;
      final secondScore = second.ratingAverage * 20 + second.saveCount;
      final scoreComparison = secondScore.compareTo(firstScore);
      return scoreComparison != 0
          ? scoreComparison
          : newestOrder[first.id]!.compareTo(newestOrder[second.id]!);
    }

    final featuredGarments = [...garments]..sort(compareFeatured);

    final scrollView = CustomScrollView(
      key: const PageStorageKey('showroom'),
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 12, 0),
            child: Row(
              children: [
                // Shrinks on narrow phones with large text.
                const Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: ClosetLogo(),
                    ),
                  ),
                ),
                if (!SessionScope.of(context).isSignedIn)
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (routeContext) => LoginScreen(
                          onContinue: () => Navigator.of(routeContext).pop(),
                        ),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: ink,
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Text('Sign in'),
                  ),
                IconButton(
                  tooltip: 'Search',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SearchScreen(),
                    ),
                  ),
                  icon: const Icon(Icons.search_rounded),
                ),
                if (SessionScope.of(context).isSignedIn)
                  const NotificationsButton(),
                CartCountButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const CartScreen()),
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 25, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'THE LOCAL DESIGNS',
                  style: TextStyle(
                    color: accent,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text('Find your next\nfavourite.', style: headingStyle(31)),
                const SizedBox(height: 15),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SearchScreen(),
                    ),
                  ),
                  child: IgnorePointer(
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search designers, pieces...',
                        prefixIcon: Icon(Icons.search_rounded, color: muted),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: _LocalEditCard(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ImpactScreen(showAppBar: true),
                ),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: DefaultTabController(
              length: genders.length,
              initialIndex: genders.indexOf(_gender),
              child: TabBar(
                onTap: (index) => setState(() => _gender = genders[index]),
                labelPadding: EdgeInsets.zero,
                labelColor: ink,
                unselectedLabelColor: muted,
                labelStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
                indicator: const UnderlineTabIndicator(
                  borderSide: BorderSide(color: brandX, width: 2),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: line,
                dividerHeight: 1,
                tabs: [for (final gender in genders) Tab(text: gender)],
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          // 48px row keeps the touch target; the chip itself draws at 32px.
          child: SizedBox(
            height: 48,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              scrollDirection: Axis.horizontal,
              children: [
                for (final category in ['All', ...categories])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(category),
                      labelStyle: TextStyle(
                        color: ink,
                        fontSize: 12,
                        fontWeight: _category == category
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                      showCheckmark: false,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      side: BorderSide(
                        color: _category == category
                            ? Colors.transparent
                            : line,
                      ),
                      selected: _category == category,
                      onSelected: (_) => setState(() => _category = category),
                    ),
                  ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text('Featured designs', style: headingStyle(21)),
                ),
                Text(
                  isLoadingDatabase ? 'Loading...' : 'Top rated and saved',
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        if (isLoadingDatabase)
          const SliverGridSkeleton()
        else if (databaseError != null)
          SliverFillRemaining(
            hasScrollBody: false,
            child: ErrorState(
              title: 'Could not load designs',
              error: databaseError,
              onRetry: _loadDesigns,
            ),
          )
        else if (allGarments.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: Icons.view_in_ar_outlined,
              title: 'No designs available yet',
              message:
                  "We're getting the latest styles ready for you. Check back "
                  'soon for new designs from local creators.',
            ),
          )
        else if (garments.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: Icons.search_rounded,
              title: 'No pieces found',
              message: 'Try another category.',
            ),
          )
        else ...[
          _designGrid(featuredGarments.take(5).toList()),
        ],
      ],
    );
    return RefreshIndicator(onRefresh: _loadDesigns, child: scrollView);
  }

  SliverPadding _designGrid(List<Garment> garments) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      sliver: SliverGrid(
        delegate: SliverChildBuilderDelegate(
          (context, index) => _garmentCard(context, garments[index]),
          childCount: garments.length,
        ),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 14,
          mainAxisSpacing: 20,
          childAspectRatio: 0.60,
        ),
      ),
    );
  }

  Widget _garmentCard(BuildContext context, Garment garment) {
    final store = ClosetStoreScope.of(context);
    return GarmentCard(
      garment: garment,
      isSaved: store.isSaved(garment),
      onSave: () => toggleSavedGarment(context, garment),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ProductDetailScreen(garment: garment),
        ),
      ),
    );
  }
}

class CommunityDesignsScreen extends StatefulWidget {
  const CommunityDesignsScreen({super.key});

  @override
  State<CommunityDesignsScreen> createState() => _CommunityDesignsScreenState();
}

class _CommunityDesignsScreenState extends State<CommunityDesignsScreen> {
  final _searchController = TextEditingController();
  String _category = 'All';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _reload() => refreshCatalog(context);

  @override
  Widget build(BuildContext context) {
    final store = ClosetStoreScope.of(context);
    final designerId = SessionScope.of(context).userId;
    final query = _searchController.text.trim().toLowerCase();
    final otherDesigns = store.garments.where((garment) {
      return garment.designerId != null &&
          garment.designerId != designerId &&
          (_category == 'All' || garment.filterCategory == _category) &&
          (query.isEmpty ||
              garment.name.toLowerCase().contains(query) ||
              garment.designer.toLowerCase().contains(query));
    }).toList();
    final categories =
        store.garments
            .where(
              (garment) =>
                  garment.designerId != null &&
                  garment.designerId != designerId,
            )
            .map((garment) => garment.filterCategory)
            .toSet()
            .toList()
          ..sort();

    final scrollView = CustomScrollView(
      key: const PageStorageKey('designer-community'),
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'DESIGNER COMMUNITY',
                  style: TextStyle(
                    color: accent,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text('Explore other designers.', style: headingStyle(27)),
                const SizedBox(height: 7),
                const Text(
                  'Browse published work from the ClosetX designer community and open a design to read its reviews.',
                  style: TextStyle(color: muted, fontSize: 13, height: 1.45),
                ),
                const SizedBox(height: 17),
                TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search designs or designers...',
                    prefixIcon: const Icon(Icons.search_rounded, color: muted),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                            icon: const Icon(Icons.close_rounded),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (categories.isNotEmpty)
          SliverToBoxAdapter(
            child: SizedBox(
              height: 64,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                scrollDirection: Axis.horizontal,
                children: [
                  for (final category in ['All', ...categories])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(category),
                        selected: _category == category,
                        onSelected: (_) => setState(() => _category = category),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (store.isLoadingCatalog && store.garments.isEmpty)
          const SliverGridSkeleton()
        else if (store.catalogError != null && store.garments.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: ErrorState(
              title: 'Could not load designs',
              error: store.catalogError!,
              onRetry: _reload,
            ),
          )
        else if (otherDesigns.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: Icons.groups_2_outlined,
              title: query.isNotEmpty || _category != 'All'
                  ? 'No matching designs'
                  : 'No community designs yet',
              message: query.isNotEmpty || _category != 'All'
                  ? 'Try another search or category.'
                  : 'Other designers’ published designs will appear here.',
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            sliver: SliverGrid(
              delegate: SliverChildBuilderDelegate((context, index) {
                final garment = otherDesigns[index];
                return GarmentCard(
                  garment: garment,
                  isSaved: false,
                  onSave: () {},
                  showSaveButton: false,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ProductDetailScreen(garment: garment),
                    ),
                  ),
                );
              }, childCount: otherDesigns.length),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 14,
                mainAxisSpacing: 20,
                childAspectRatio: 0.60,
              ),
            ),
          ),
      ],
    );
    return RefreshIndicator(onRefresh: _reload, child: scrollView);
  }
}

class NotificationsButton extends StatefulWidget {
  const NotificationsButton({super.key});

  @override
  State<NotificationsButton> createState() => _NotificationsButtonState();
}

class _NotificationsButtonState extends State<NotificationsButton> {
  final _repository = ClosetXRepository();
  List<DesignerNotification> _notifications = const [];
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadNotifications();
      _subscribe();
      unawaited(_addSystemNotices());
    });
  }

  /// Shoppers get app-update and welcome-back notices in their feed.
  Future<void> _addSystemNotices() async {
    final session = SessionScope.of(context);
    final userId = session.userId;
    await session.ensureProfileLoaded();
    if (!mounted || userId == null || !session.isShopper) return;
    await SystemNotifications.sync(
      userId: userId,
      add: _repository.addSystemNotification,
    );
    if (mounted) await _loadNotifications();
  }

  void _subscribe() {
    final designerId = SessionScope.of(context).userId;
    if (designerId == null) return;
    _channel = _repository.subscribeToDesignerNotifications(
      designerId: designerId,
      onChange: () => unawaited(_loadNotifications()),
      onStatus: (status, error) {
        if (status == RealtimeSubscribeStatus.subscribed) {
          unawaited(_loadNotifications());
        } else if (status == RealtimeSubscribeStatus.channelError ||
            status == RealtimeSubscribeStatus.timedOut) {
          debugPrint('Designer notification subscription failed: $error');
        }
      },
    );
  }

  int _loadGeneration = 0;

  Future<void> _loadNotifications() async {
    final designerId = SessionScope.of(context).userId;
    if (designerId == null) return;
    final generation = ++_loadGeneration;
    try {
      final notifications = await _repository.loadDesignerNotifications(
        designerId,
      );
      // A newer load started meanwhile; its snapshot is the current one.
      if (!mounted || generation != _loadGeneration) return;
      setState(() => _notifications = notifications);
    } catch (error) {
      if (!mounted) return;
      debugPrint('Could not load designer notifications: $error');
    }
  }

  Future<void> _openNotifications() async {
    final designerId = SessionScope.of(context).userId;
    if (designerId == null) return;
    final tapped = await showModalBottomSheet<DesignerNotification>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => NotificationHistory(
        designerId: designerId,
        repository: _repository,
        onChanged: _loadNotifications,
        isDesigner: SessionScope.of(context).profile?.isDesigner == true,
      ),
    );
    if (!mounted) return;
    if (tapped != null) _follow(tapped);
    await _loadNotifications();
  }

  void _follow(DesignerNotification notification) {
    final brandId = notification.brandId;
    if (notification.isNewRelease && brandId != null) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => BrandProfileScreen(brandId: brandId),
        ),
      );
    } else if (notification.isAppUpdate) {
      unawaited(
        AppUpdateService.openUpdate().catchError((Object error) {
          debugPrint('Could not open the update: $error');
        }),
      );
    } else if (notification.isInactivityNudge) {
      const ShowTabNotification('Browse').dispatch(context);
    }
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) {
      unawaited(_repository.removeDesignerNotificationsSubscription(channel));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount = _notifications.where((item) => !item.isRead).length;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          tooltip: 'Notifications',
          onPressed: _openNotifications,
          icon: const Icon(Icons.notifications_none_rounded),
        ),
        if (unreadCount > 0)
          Positioned(
            top: 3,
            right: 1,
            child: IgnorePointer(
              child: Container(
                constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: Colors.red.shade700,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Text(
                  unreadCount > 9 ? '9+' : '$unreadCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Icon, tone, title and text for one notification.
({IconData icon, bool good, String title, String body}) describeNotification(
  DesignerNotification n,
) {
  final design = '“${n.designTitle ?? 'Your design'}”';
  final reason = n.rejectionReason?.trim() ?? '';
  if (n.isNewRelease) {
    return (
      icon: Icons.new_releases_rounded,
      good: true,
      title: 'New from ${n.brandName ?? 'a brand you follow'}',
      body: '“${n.designTitle ?? 'A new design'}” just dropped. Tap to see it.',
    );
  }
  if (n.isAppUpdate) {
    return (
      icon: Icons.system_update_rounded,
      good: true,
      title: 'App update available',
      body: 'Version ${n.appVersion ?? 'new'} is ready. Tap to update.',
    );
  }
  if (n.isInactivityNudge) {
    return (
      icon: Icons.waving_hand_rounded,
      good: true,
      title: 'New drops are waiting',
      body: 'Browse the latest designs in ClosetX.',
    );
  }
  if (n.isDesignSaved) {
    return (
      icon: Icons.bookmark_rounded,
      good: true,
      title: 'A shopper saved your design',
      body: '$design was added to a shopper’s saved designs.',
    );
  }
  final accepted = n.isAccepted;
  if (n.isDesignReviewDecision) {
    return (
      icon: accepted ? Icons.check_rounded : Icons.close_rounded,
      good: accepted,
      title: accepted ? 'Your design was approved' : 'Your design was declined',
      body: accepted
          ? '$design was approved and is now available to shoppers.'
          : '$design was declined. Reason: '
                '${reason.isNotEmpty ? reason : 'No reason was provided.'}',
    );
  }
  return (
    icon: accepted ? Icons.check_rounded : Icons.close_rounded,
    good: accepted,
    title: accepted
        ? 'Your designer application was accepted'
        : 'Your designer application was declined',
    body: accepted
        ? 'Your brand is ready. You can now upload designs.'
        : reason.isNotEmpty
        ? reason
        : 'Your application was not approved at this time.',
  );
}

/// A signed-in user's notification sheet, in a System and an activity
/// section. Each shows its latest five first, the rest on request. Pops with
/// the tapped notification when it leads somewhere.
class NotificationHistory extends StatefulWidget {
  const NotificationHistory({
    required this.designerId,
    required this.repository,
    required this.onChanged,
    this.isDesigner = true,
    super.key,
  });

  /// The recipient's profile id (the column is named for its first use).
  final String designerId;
  final bool isDesigner;
  final ClosetXRepository repository;
  final Future<void> Function() onChanged;

  @override
  State<NotificationHistory> createState() => _NotificationHistoryState();
}

class _NotificationHistoryState extends State<NotificationHistory> {
  static const _collapsedCount = 5;

  List<DesignerNotification> _notifications = const [];
  Object? _error;
  bool _isLoading = true;
  final Set<String> _expanded = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final notifications = await widget.repository.loadDesignerNotifications(
        widget.designerId,
      );
      if (!mounted) return;
      setState(() => _notifications = notifications);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _markRead(DesignerNotification notification) async {
    if (notification.isRead) return;
    _setRead(notification, true);
    try {
      await widget.repository.markDesignerNotificationRead(notification.id);
      if (mounted) await widget.onChanged();
    } catch (error) {
      if (mounted) {
        _setRead(notification, false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyNetworkError(error))));
      }
    }
  }

  void _open(DesignerNotification notification) {
    unawaited(_markRead(notification));
    if (notification.isNewRelease ||
        notification.isAppUpdate ||
        notification.isInactivityNudge) {
      Navigator.of(context).pop(notification);
    }
  }

  Future<void> _markAllRead() async {
    final before = _notifications;
    setState(() {
      _notifications = [for (final item in before) _withRead(item, true)];
    });
    try {
      await widget.repository.markAllDesignerNotificationsRead(
        widget.designerId,
      );
      if (mounted) await widget.onChanged();
    } catch (error) {
      if (!mounted) return;
      setState(() => _notifications = before);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(friendlyNetworkError(error))));
    }
  }

  static DesignerNotification _withRead(
    DesignerNotification item,
    bool isRead,
  ) => DesignerNotification(
    id: item.id,
    type: item.type,
    status: item.status,
    createdAt: item.createdAt,
    isRead: isRead,
    rejectionReason: item.rejectionReason,
    designTitle: item.designTitle,
    designId: item.designId,
    brandId: item.brandId,
    brandName: item.brandName,
    dedupeKey: item.dedupeKey,
  );

  void _setRead(DesignerNotification notification, bool isRead) {
    setState(() {
      _notifications = [
        for (final item in _notifications)
          item.id == notification.id ? _withRead(item, isRead) : item,
      ];
    });
  }

  /// One titled section: its newest five first, the rest behind a toggle.
  List<Widget> _section(
    String title,
    IconData icon,
    String emptyText,
    List<DesignerNotification> items,
  ) {
    final expanded = _expanded.contains(title);
    final hidden = items.length > _collapsedCount
        ? items.length - _collapsedCount
        : 0;
    final visible = expanded ? items : items.take(items.length - hidden);
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
        child: Row(
          children: [
            Icon(icon, size: 17, color: muted),
            const SizedBox(width: 7),
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w800, color: ink),
            ),
            const SizedBox(width: 6),
            Text(
              '${items.length}',
              style: const TextStyle(color: muted, fontSize: 12),
            ),
          ],
        ),
      ),
      if (items.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text(
            emptyText,
            style: const TextStyle(color: muted, fontSize: 12),
          ),
        ),
      for (final notification in visible)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _card(notification),
        ),
      if (hidden > 0)
        Center(
          child: TextButton.icon(
            onPressed: () => setState(
              () => expanded ? _expanded.remove(title) : _expanded.add(title),
            ),
            icon: Icon(
              expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
            ),
            label: Text(
              expanded
                  ? 'Show less'
                  : 'Show $hidden older '
                        '${hidden == 1 ? 'notification' : 'notifications'}',
            ),
          ),
        ),
    ];
  }

  Widget _card(DesignerNotification notification) {
    final look = describeNotification(notification);
    return Material(
      color: notification.isRead ? Colors.white : const Color(0xFFF2F6F2),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _open(notification),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: line),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 21,
                backgroundColor: look.good ? sage : const Color(0xFFFFEEEE),
                child: Icon(
                  look.icon,
                  color: look.good ? accent : Colors.red.shade700,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      look.title,
                      style: TextStyle(
                        fontWeight: notification.isRead
                            ? FontWeight.w600
                            : FontWeight.w800,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      look.body,
                      style: const TextStyle(
                        color: muted,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _formatDate(notification.createdAt),
                      style: const TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              if (!notification.isRead)
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(top: 5, left: 8),
                  decoration: const BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    final dateText = MaterialLocalizations.of(context).formatMediumDate(local);
    final timeText = MaterialLocalizations.of(
      context,
    ).formatTimeOfDay(TimeOfDay.fromDateTime(local));
    return '$dateText · $timeText';
  }

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      heightFactor: 0.82,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 14, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Notifications', style: headingStyle(23)),
                        const SizedBox(height: 3),
                        Text(
                          widget.isDesigner
                              ? 'Application updates and shopper activity'
                              : 'App updates and new releases',
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Mark all as read',
                    onPressed: _notifications.any((item) => !item.isRead)
                        ? _markAllRead
                        : null,
                    icon: const Icon(Icons.done_all_rounded),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _isLoading
                  ? const ListSkeleton(lines: 3)
                  : _error != null
                  ? ErrorState(
                      title: 'Could not load notifications',
                      error: _error!,
                      onRetry: _load,
                    )
                  : _notifications.isEmpty
                  ? Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.notifications_none_rounded,
                              size: 36,
                              color: muted,
                            ),
                            SizedBox(height: 12),
                            Text(
                              'No notifications yet',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            SizedBox(height: 5),
                            Text(
                              widget.isDesigner
                                  ? 'Application updates and design saves will appear here.'
                                  : 'App updates and new releases from brands you follow will appear here.',
                              style: const TextStyle(
                                color: muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                      children: [
                        ..._section(
                          'System',
                          Icons.campaign_outlined,
                          widget.isDesigner
                              ? 'Application and design review updates will appear here.'
                              : 'App updates will appear here.',
                          [
                            for (final item in _notifications)
                              if (!item.isActivity) item,
                          ],
                        ),
                        const SizedBox(height: 10),
                        ..._section(
                          widget.isDesigner
                              ? 'Saves & activity'
                              : 'New releases',
                          widget.isDesigner
                              ? Icons.bookmark_border_rounded
                              : Icons.new_releases_outlined,
                          widget.isDesigner
                              ? 'When shoppers save your designs, it will show here.'
                              : 'Tap the bell on a brand page to hear about its new designs.',
                          [
                            for (final item in _notifications)
                              if (item.isActivity) item,
                          ],
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class SavedScreen extends StatelessWidget {
  const SavedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = ClosetStoreScope.of(context);
    final garments = store.savedGarments;
    return CustomScrollView(
      key: const PageStorageKey('saved'),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'YOUR EDIT',
                  style: TextStyle(
                    color: accent,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text('Saved pieces', style: headingStyle(31)),
              ],
            ),
          ),
        ),
        if (garments.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: Icons.bookmark_border_rounded,
              title: 'Your edit is waiting',
              message: 'Tap the bookmark on any piece to save it here.',
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            sliver: SliverGrid(
              delegate: SliverChildBuilderDelegate((context, index) {
                final garment = garments[index];
                return GarmentCard(
                  garment: garment,
                  isSaved: true,
                  onSave: () => toggleSavedGarment(context, garment),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ProductDetailScreen(garment: garment),
                    ),
                  ),
                );
              }, childCount: garments.length),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 14,
                mainAxisSpacing: 20,
                childAspectRatio: 0.60,
              ),
            ),
          ),
      ],
    );
  }
}

class _LocalEditCard extends StatefulWidget {
  const _LocalEditCard({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_LocalEditCard> createState() => _LocalEditCardState();
}

class _LocalEditCardState extends State<_LocalEditCard> {
  final _pageController = PageController();
  int _page = 0;

  static const _stories = [
    (
      'MADE HERE. WORN EVERYWHERE.',
      'Meet the makers\nbehind the pieces.',
      'https://images.unsplash.com/photo-1525507119028-ed4c629a60a3?w=1200&auto=format&fit=crop&q=85',
    ),
    (
      'LOCAL WOMEN. DISTINCT POINTS OF VIEW.',
      'Pieces made to\nfeel like you.',
      'https://images.unsplash.com/photo-1483985988355-763728e1935b?w=1200&auto=format&fit=crop&q=85',
    ),
    (
      'SLOW MADE. MADE TO LAST.',
      'Discover the craft\nbehind made-to-order.',
      'https://images.unsplash.com/photo-1452860606245-08befc0ff44b?w=1200&auto=format&fit=crop&q=85',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: 190,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              controller: _pageController,
              itemCount: _stories.length,
              onPageChanged: (page) => setState(() => _page = page),
              itemBuilder: (context, index) => FashionImage(
                imageUrl: _stories[index].$3,
                background: const Color(0xFFD8CDC1),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    const Color(0xFF201D19).withValues(alpha: 0.75),
                    const Color(0xFF201D19).withValues(alpha: 0.05),
                  ],
                ),
              ),
            ),
            Positioned.fill(
              child: InkWell(
                onTap: widget.onTap,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        _stories[_page].$1,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _stories[_page].$2,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          height: 1.12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Our local edit',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          SizedBox(width: 4),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 14,
                            color: Colors.white,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              right: 18,
              bottom: 18,
              child: Row(
                children: [
                  for (var index = 0; index < _stories.length; index++)
                    Container(
                      width: 7,
                      height: 7,
                      margin: const EdgeInsets.only(left: 5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: index == _page
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.55),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }
}
