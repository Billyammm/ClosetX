import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/account.dart';
import '../models/garment.dart';
import '../data/closetx_repository.dart';
import '../services/sizing_service.dart';
import '../state/closet_store.dart';
import '../state/session_store.dart';
import '../theme.dart';
import '../utils/network.dart';
import '../widgets/fit_profile_editor.dart';
import '../widgets/closet_widgets.dart';
import '../widgets/quick_tour.dart';
import '../widgets/skeletons.dart';
import '../widgets/tryon_view.dart';
import 'account_screens.dart';
import 'messaging_screens.dart';
import 'tryon_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({this.isBrowse = false, super.key});

  final bool isBrowse;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _searchController = TextEditingController();
  String _category = 'All';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = ClosetStoreScope.of(context);
    final query = _searchController.text.trim().toLowerCase();
    final garments = store.garments.where((garment) {
      final categoryMatches =
          _category == 'All' || garment.filterCategory == _category;
      final queryMatches =
          query.isEmpty ||
          garment.name.toLowerCase().contains(query) ||
          garment.designer.toLowerCase().contains(query) ||
          garment.impact.toLowerCase().contains(query);
      return categoryMatches && queryMatches;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isBrowse ? 'Browse designs' : 'Search the edit'),
        actions: [
          CartCountButton(
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => const CartScreen())),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: TextField(
              controller: _searchController,
              autofocus: !widget.isBrowse,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Designers, pieces, materials...',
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
          ),
          SizedBox(
            height: 64,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              scrollDirection: Axis.horizontal,
              children: [
                for (final category in [
                  'All',
                  ...{
                    for (final garment in store.garments)
                      garment.filterCategory,
                  },
                ])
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
          Expanded(
            child: store.garments.isEmpty && store.catalogError != null
                ? ErrorState(
                    title: 'Could not load designs',
                    error: store.catalogError!,
                    onRetry: () => refreshCatalog(context),
                  )
                : garments.isEmpty
                ? const EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No pieces found',
                    message:
                        'Try a different search or choose another category.',
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                    itemCount: garments.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 20,
                          childAspectRatio: 0.60,
                        ),
                    itemBuilder: (context, index) {
                      final garment = garments[index];
                      return GarmentCard(
                        garment: garment,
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
}

class ProductDetailScreen extends StatefulWidget {
  const ProductDetailScreen({
    required this.garment,
    this.sizingService,
    super.key,
  });

  final Garment garment;
  final SizingService? sizingService;

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  int _quantity = 1;
  String? _pickedSize; // only what the shopper tapped
  bool _useInches = false;
  String? _fitProfileUserId;
  FitProfile? _fitProfile;
  bool _fitProfileLoaded = false;
  bool _fitProfileSaved = false; // a load still running is now out of date
  final _repository = ClosetXRepository();
  late final _sizingService = widget.sizingService ?? SizingService();
  List<DesignReview> _reviews = const [];
  bool _reviewsLoading = false;
  Object? _reviewsError;

  // Input kept after a failed send, so reopening the form restores it.
  FitProfile? _unsavedFitProfile;
  (String, String)? _questionDraft;
  (int, String)? _reviewDraft;

  void _showError(Object error) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(friendlyNetworkError(error))));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_fitProfileLoaded) return;
    _fitProfileLoaded = true;
    final session = SessionScope.of(context);
    _fitProfileUserId = session.userId;
    _loadFitProfile();
  }

  Future<void> _loadFitProfile() async {
    try {
      final profile = await _sizingService.loadFitProfile(
        userId: _fitProfileUserId,
      );
      if (mounted && !_fitProfileSaved) setState(() => _fitProfile = profile);
    } catch (error) {
      if (!mounted || _fitProfileSaved) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(friendlyNetworkError(error)),
          action: SnackBarAction(label: 'Retry', onPressed: _loadFitProfile),
        ),
      );
    }
  }

  SizeRecommendation? get _sizeRecommendation => _sizingService.recommendSize(
    profile: _fitProfile,
    sizeChart: widget.garment.sizeChart,
  );

  String get _selectedSize => _pickedSize ?? _sizeRecommendation?.size ?? 'M';

  Future<void> _editFitProfile() async {
    final profile = await showModalBottomSheet<FitProfile>(
      context: context,
      isScrollControlled: true,
      builder: (_) => FitProfileEditorSheet(
        initialProfile: _unsavedFitProfile ?? _fitProfile,
      ),
    );
    if (profile == null) return;
    _unsavedFitProfile = profile;
    try {
      await _sizingService.saveFitProfile(profile, userId: _fitProfileUserId);
      _unsavedFitProfile = null;
      _fitProfileSaved = true;
      if (mounted) setState(() => _fitProfile = profile);
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  bool _openingChat = false;

  Future<void> _messageDesigner() async {
    final garment = widget.garment;
    final designerId = garment.designerId;
    if (_designId == null || designerId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Designer contact is not available.')),
      );
      return;
    }
    if (_openingChat) return;
    _openingChat = true;
    await openDesignerChat(
      context,
      designerId: designerId,
      designerName: garment.designer,
      garment: garment,
      selectedSize: _selectedSize,
    );
    _openingChat = false;
  }

  Future<void> _askPublicQuestion() async {
    final nameController = TextEditingController(text: _questionDraft?.$1);
    final questionController = TextEditingController(text: _questionDraft?.$2);
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ask a public question'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              maxLength: 60,
              decoration: const InputDecoration(labelText: 'Your name'),
            ),
            TextField(
              controller: questionController,
              maxLength: 600,
              minLines: 2,
              maxLines: 5,
              decoration: const InputDecoration(labelText: 'Question'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (nameController.text.trim().isEmpty ||
                  questionController.text.trim().length < 2) {
                return;
              }
              Navigator.pop(dialogContext, (
                nameController.text.trim(),
                questionController.text.trim(),
              ));
            },
            child: const Text('Post question'),
          ),
        ],
      ),
    );
    nameController.dispose();
    questionController.dispose();
    if (result == null || _designId == null) return;
    _questionDraft = result;
    try {
      await _repository.submitDesignQuestion(
        designId: _designId!,
        authorName: result.$1,
        question: result.$2,
      );
      _questionDraft = null;
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  Future<void> _openDesignerLink(String? value) async {
    if (value == null || value.trim().isEmpty) return;
    final uri = Uri.tryParse(value.trim());
    if (uri == null || !['https', 'http'].contains(uri.scheme)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This designer link is invalid.')),
      );
      return;
    }
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open this designer link.')),
      );
    }
  }

  void _openTryOn(Garment garment, TryOnMode mode) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TryOnScreen(
          garment: garment,
          initialMode: mode,
          initialSize: _selectedSize,
        ),
      ),
    );
  }

  Future<void> _addToBag() async {
    final session = SessionScope.of(context);
    if (!session.isSignedIn) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (routeContext) => LoginScreen(
            shopperOnly: true,
            onContinue: () => Navigator.of(routeContext).pop(),
          ),
        ),
      );
      if (!mounted || !session.isSignedIn) return;
    }

    await session.ensureProfileLoaded();
    if (!mounted) return;
    if (session.loadError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not verify your shopper account.')),
      );
      return;
    }
    if (!session.isShopper) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sign in with a shopper account to add items.'),
        ),
      );
      return;
    }

    final store = ClosetStoreScope.of(context);
    store.addToCart(widget.garment, quantity: _quantity);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Expanded(
              child: Text('${widget.garment.name} added to your Fitting List'),
            ),
            TextButton(
              onPressed: () {
                messenger.hideCurrentSnackBar();
                navigator.push(
                  MaterialPageRoute<void>(builder: (_) => const CartScreen()),
                );
              },
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onInverseSurface,
              ),
              child: const Text('VIEW FITTING LIST'),
            ),
          ],
        ),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  String? get _designId {
    const prefix = 'supabase:';
    return widget.garment.id.startsWith(prefix)
        ? widget.garment.id.substring(prefix.length)
        : null;
  }

  @override
  void initState() {
    super.initState();
    if (_designId != null) _loadReviews();
  }

  Future<void> _loadReviews() async {
    setState(() {
      _reviewsLoading = true;
      _reviewsError = null;
    });
    try {
      final reviews = await _repository.loadDesignReviews(_designId!);
      if (mounted) setState(() => _reviews = reviews);
    } catch (error) {
      if (mounted) setState(() => _reviewsError = error);
    } finally {
      if (mounted) setState(() => _reviewsLoading = false);
    }
  }

  Future<void> _openReviewComposer() async {
    final session = SessionScope.of(context);
    if (!session.isSignedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sign in to rate and comment on a design.'),
        ),
      );
      return;
    }
    if (session.userId == widget.garment.designerId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("You can't rate your own design.")),
      );
      return;
    }
    final existing = _reviews.where((review) => review.isMine).firstOrNull;
    var rating = _reviewDraft?.$1 ?? existing?.rating ?? 5;
    final controller = TextEditingController(
      text: _reviewDraft?.$2 ?? existing?.comment ?? '',
    );
    final result = await showDialog<int>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            existing == null ? 'Rate this design' : 'Edit your review',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 2,
                children: [
                  for (var value = 1; value <= 5; value++)
                    IconButton(
                      tooltip: '$value star${value == 1 ? '' : 's'}',
                      onPressed: () => setDialogState(() => rating = value),
                      icon: Icon(
                        value <= rating
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: accent,
                      ),
                    ),
                ],
              ),
              TextField(
                controller: controller,
                maxLines: 4,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Comment',
                  hintText: 'What do you think about this design?',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (controller.text.trim().isEmpty) return;
                Navigator.of(dialogContext).pop(rating);
              },
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) {
      controller.dispose();
      return;
    }
    _reviewDraft = (result, controller.text);
    try {
      await _repository.submitDesignReview(
        designId: _designId!,
        rating: result,
        comment: controller.text,
      );
      _reviewDraft = null;
      await _loadReviews();
    } catch (error) {
      if (mounted) _showError(error);
    } finally {
      controller.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final garment = widget.garment;
    final store = ClosetStoreScope.of(context);

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 400,
            backgroundColor: paper,
            actions: [
              IconButton(
                tooltip: store.isSaved(garment) ? 'Remove saved item' : 'Save',
                onPressed: () => toggleSavedGarment(context, garment),
                icon: Icon(
                  store.isSaved(garment)
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  color: store.isSaved(garment) ? accent : ink,
                ),
              ),
              CartCountButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const CartScreen()),
                ),
              ),
              IconButton(
                tooltip: 'Rate this design',
                onPressed: _designId == null ? null : _openReviewComposer,
                icon: const Icon(Icons.rate_review_outlined, color: ink),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: FashionImage(
                imageUrl: garment.imageUrl,
                background: garment.color,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              // 8px less on top offsets the taller, tappable brand row.
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BrandTag(
                    garment: garment,
                    logoSize: 30,
                    style: const TextStyle(
                      color: accent,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.3,
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(garment.name, style: headingStyle(27)),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        garment.formattedPrice,
                        style: const TextStyle(
                          color: ink,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  Row(
                    children: [
                      const Icon(Icons.eco_outlined, size: 17, color: accent),
                      const SizedBox(width: 7),
                      Text(
                        garment.impact,
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      _DetailBadge(label: _displayLabel(garment.genderTarget)),
                      _DetailBadge(
                        label: '${_displayLabel(garment.fitCut)} fit',
                      ),
                      if (garment.isMadeToOrder)
                        const _DetailBadge(label: 'Made to order'),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _SizeGuideCard(
                    sizeChart: garment.sizeChart,
                    hasSleeves: garmentModelForTemplate(
                      garment.garmentTemplate,
                    ).hasSleeves,
                    selectedSize: _selectedSize,
                    useInches: _useInches,
                    recommendation: _sizeRecommendation,
                    onSizeChanged: (size) => setState(() => _pickedSize = size),
                    onUnitChanged: (useInches) =>
                        setState(() => _useInches = useInches),
                    onEditFitProfile: _editFitProfile,
                  ),
                  const SizedBox(height: 16),
                  if (garment.hasDesignerLinks)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (garment.instagramUrl != null)
                          OutlinedButton.icon(
                            onPressed: () =>
                                _openDesignerLink(garment.instagramUrl),
                            icon: const Icon(Icons.camera_alt_outlined),
                            label: const Text('Instagram'),
                          ),
                        if (garment.facebookUrl != null)
                          OutlinedButton.icon(
                            onPressed: () =>
                                _openDesignerLink(garment.facebookUrl),
                            icon: const Icon(Icons.facebook_rounded),
                            label: const Text('Facebook'),
                          ),
                        if (garment.externalShopUrl != null)
                          OutlinedButton.icon(
                            onPressed: () =>
                                _openDesignerLink(garment.externalShopUrl),
                            icon: const Icon(Icons.open_in_new_rounded),
                            label: const Text('Designer link'),
                          ),
                      ],
                    ),
                  if (garment.designerId != null) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _messageDesigner,
                        icon: const Icon(Icons.chat_bubble_outline_rounded),
                        label: const Text('Message Designer'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  _DesignReviews(
                    reviews: _reviews,
                    isLoading: _reviewsLoading,
                    error: _reviewsError,
                    onRetry: _loadReviews,
                    onReview: _designId == null ? null : _openReviewComposer,
                  ),
                  const SizedBox(height: 20),
                  _PublicProductQuestions(
                    designId: _designId,
                    repository: _repository,
                    onAsk: _designId == null ? null : _askPublicQuestion,
                  ),
                  const SizedBox(height: 22),
                  Text(
                    garment.description,
                    style: const TextStyle(
                      color: muted,
                      fontSize: 14,
                      height: 1.55,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      const Text(
                        'Quantity',
                        style: TextStyle(
                          color: ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Decrease quantity',
                        onPressed: _quantity > 1
                            ? () => setState(() => _quantity--)
                            : null,
                        icon: const Icon(Icons.remove_circle_outline_rounded),
                      ),
                      Text(
                        '$_quantity',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      IconButton(
                        tooltip: 'Increase quantity',
                        onPressed: () => setState(() => _quantity++),
                        icon: const Icon(Icons.add_circle_outline_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _addToBag,
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: const Text('Add to Fitting List'),
                      style: FilledButton.styleFrom(
                        backgroundColor: ink,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 52),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () =>
                              _openTryOn(garment, TryOnMode.viewer3d),
                          icon: const Icon(Icons.view_in_ar_outlined),
                          label: const Text('View in 3D'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: ink,
                            minimumSize: const Size(0, 50),
                            side: const BorderSide(color: line),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () =>
                              _openTryOn(garment, TryOnMode.camera),
                          icon: const Icon(Icons.center_focus_strong_rounded),
                          label: const Text('Try on'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: ink,
                            minimumSize: const Size(0, 50),
                            side: const BorderSide(color: line),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _displayLabel(String value) => value
    .split('_')
    .map(
      (part) =>
          part.isEmpty ? part : '${part[0].toUpperCase()}${part.substring(1)}',
    )
    .join(' ');

class _DetailBadge extends StatelessWidget {
  const _DetailBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: sage.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: const TextStyle(
        color: ink,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _SizeGuideCard extends StatelessWidget {
  const _SizeGuideCard({
    required this.sizeChart,
    required this.hasSleeves,
    required this.selectedSize,
    required this.useInches,
    required this.recommendation,
    required this.onSizeChanged,
    required this.onUnitChanged,
    required this.onEditFitProfile,
  });

  final Map<String, GarmentSizeSpec> sizeChart;
  final bool hasSleeves;
  final String selectedSize;
  final bool useInches;
  final SizeRecommendation? recommendation;
  final ValueChanged<String> onSizeChanged;
  final ValueChanged<bool> onUnitChanged;
  final VoidCallback onEditFitProfile;

  String _measurement(double? value) {
    if (value == null) return '—';
    final converted = useInches ? value / 2.54 : value;
    return converted.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final spec = sizeChart[selectedSize];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Size guide & fit match',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          if (recommendation != null)
            _DetailBadge(
              label:
                  'Recommended: Size ${recommendation!.size} · '
                  '${recommendation!.fitMatchPercent}% Fit Match',
            )
          else if (sizeChart.isNotEmpty)
            const Text(
              'Set your fit profile for a personalized size recommendation.',
              style: TextStyle(color: muted, fontSize: 12),
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            children: [
              for (final size in const ['XS', 'S', 'M', 'L', 'XL', 'XXL'])
                ChoiceChip(
                  label: Text(size),
                  selected: selectedSize == size,
                  onSelected: (_) => onSizeChanged(size),
                ),
            ],
          ),
          const SizedBox(height: 6),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('cm')),
              ButtonSegment(value: true, label: Text('in')),
            ],
            selected: {useInches},
            onSelectionChanged: (selection) => onUnitChanged(selection.first),
          ),
          const SizedBox(height: 10),
          if (sizeChart.isEmpty)
            const Text(
              'No size chart provided by the designer.',
              style: TextStyle(color: muted, fontSize: 12),
            )
          else
            Wrap(
              spacing: 14,
              runSpacing: 8,
              children: [
                _SizeMeasurement(
                  label: 'Chest',
                  value: _measurement(spec?.chest),
                ),
                _SizeMeasurement(
                  label: 'Waist',
                  value: _measurement(spec?.waist),
                ),
                _SizeMeasurement(
                  label: 'Hips',
                  value: _measurement(spec?.hips),
                ),
                _SizeMeasurement(
                  label: 'Length',
                  value: _measurement(spec?.length),
                ),
                if (hasSleeves && spec?.sleeve != null)
                  _SizeMeasurement(
                    label: 'Sleeve',
                    value: _measurement(spec?.sleeve),
                  ),
              ],
            ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onEditFitProfile,
            icon: const Icon(Icons.straighten_rounded),
            label: const Text('Set My Fit Profile'),
          ),
        ],
      ),
    );
  }
}

class _SizeMeasurement extends StatelessWidget {
  const _SizeMeasurement({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) =>
      Text('$label $value', style: const TextStyle(color: muted, fontSize: 11));
}

class _PublicProductQuestions extends StatelessWidget {
  const _PublicProductQuestions({
    required this.designId,
    required this.repository,
    required this.onAsk,
  });

  final String? designId;
  final ClosetXRepository repository;
  final VoidCallback? onAsk;

  @override
  Widget build(BuildContext context) {
    if (designId == null) {
      return const Text(
        'Public product Q&A is available for published designs.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Product Q&A',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ),
            TextButton.icon(
              onPressed: onAsk,
              icon: const Icon(Icons.help_outline_rounded, size: 18),
              label: const Text('Ask'),
            ),
          ],
        ),
        RetryStreamBuilder<List<DesignQuestion>>(
          create: () => repository.watchDesignQuestions(designId!),
          errorTitle: 'Questions are unavailable',
          loading: const SizedBox(
            height: 90,
            child: ListSkeleton(
              count: 1,
              leading: null,
              padding: EdgeInsets.zero,
            ),
          ),
          builder: (context, questions) {
            if (questions.isEmpty) {
              return const Text(
                'No questions yet. Ask the designer about this piece.',
                style: TextStyle(color: muted, fontSize: 12),
              );
            }
            return Column(
              children: [
                for (final item in questions)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: paper,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Q · ${item.question}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'Asked by ${item.authorName}',
                          style: const TextStyle(color: muted, fontSize: 11),
                        ),
                        if (item.answer != null) ...[
                          const SizedBox(height: 8),
                          Text('A · ${item.answer}'),
                        ],
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _DesignReviews extends StatelessWidget {
  const _DesignReviews({
    required this.reviews,
    required this.isLoading,
    required this.onReview,
    required this.error,
    required this.onRetry,
  });

  final List<DesignReview> reviews;
  final bool isLoading;
  final VoidCallback? onReview;
  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final average = reviews.isEmpty
        ? 0
        : reviews.map((review) => review.rating).reduce((a, b) => a + b) /
              reviews.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Reviews',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 10),
            if (reviews.isNotEmpty) ...[
              const Icon(Icons.star_rounded, size: 18, color: accent),
              const SizedBox(width: 3),
              Text(
                '${average.toStringAsFixed(1)} (${reviews.length})',
                style: const TextStyle(color: muted, fontSize: 13),
              ),
            ],
            const Spacer(),
            TextButton.icon(
              onPressed: onReview,
              icon: const Icon(Icons.rate_review_outlined, size: 18),
              label: Text(
                reviews.any((review) => review.isMine) ? 'Edit' : 'Review',
              ),
            ),
          ],
        ),
        if (isLoading)
          const SizedBox(
            height: 150,
            child: ListSkeleton(
              count: 2,
              leading: null,
              padding: EdgeInsets.zero,
            ),
          )
        else if (error != null)
          ErrorState(
            title: 'Reviews are unavailable',
            error: error!,
            onRetry: onRetry,
          )
        else if (reviews.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'No reviews yet. Be the first to share what you think.',
              style: TextStyle(color: muted, height: 1.45),
            ),
          )
        else
          ...reviews
              .take(3)
              .map(
                (review) => Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: paper,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: line),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  review.authorName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Row(
                                children: [
                                  for (var star = 1; star <= 5; star++)
                                    Icon(
                                      star <= review.rating
                                          ? Icons.star_rounded
                                          : Icons.star_border_rounded,
                                      size: 16,
                                      color: accent,
                                    ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            review.comment,
                            style: const TextStyle(color: muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ],
    );
  }
}

class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = ClosetStoreScope.of(context);
    final items = store.cartItems;

    return Scaffold(
      appBar: AppBar(title: const Text('Fitting List')),
      body: items.isEmpty
          ? const EmptyState(
              icon: Icons.shopping_bag_outlined,
              title: 'Your Fitting List is empty',
              message: 'Save a piece to keep it ready for an inquiry.',
            )
          : Column(
              children: [
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const Divider(height: 24),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(13),
                            child: SizedBox(
                              width: 88,
                              height: 110,
                              child: FashionImage(
                                imageUrl: item.garment.imageUrl,
                                background: item.garment.color,
                              ),
                            ),
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                BrandTag(garment: item.garment, logoSize: 18),
                                const SizedBox(height: 5),
                                Text(
                                  item.garment.name,
                                  style: const TextStyle(
                                    color: ink,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  item.garment.formattedPrice,
                                  style: const TextStyle(
                                    color: ink,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Row(
                                  children: [
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'Decrease quantity',
                                      onPressed: () => store.setQuantity(
                                        item,
                                        item.quantity - 1,
                                      ),
                                      icon: const Icon(
                                        Icons.remove_circle_outline_rounded,
                                        size: 20,
                                      ),
                                    ),
                                    Text(
                                      '${item.quantity}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'Increase quantity',
                                      onPressed: () => store.setQuantity(
                                        item,
                                        item.quantity + 1,
                                      ),
                                      icon: const Icon(
                                        Icons.add_circle_outline_rounded,
                                        size: 20,
                                      ),
                                    ),
                                    const Spacer(),
                                    TextButton(
                                      onPressed: () =>
                                          store.removeFromCart(item),
                                      child: const Text('Remove'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(top: BorderSide(color: line)),
                    ),
                    child: Column(
                      children: [
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'These pieces are saved for direct inquiry with their designers.',
                            style: TextStyle(color: muted, fontSize: 11),
                          ),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ProductDetailScreen(
                                  garment: items.first.garment,
                                ),
                              ),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: ink,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 50),
                            ),
                            child: const Text('Inquire with Designer'),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            for (final item in [...items]) {
                              if (!store.isSaved(item.garment)) {
                                store.toggleSaved(item.garment);
                              }
                              store.removeFromCart(item);
                            }
                          },
                          child: const Text('Save for Later'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class ImpactScreen extends StatelessWidget {
  const ImpactScreen({super.key, this.showAppBar = false});

  final bool showAppBar;

  @override
  Widget build(BuildContext context) {
    final content = ListView(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 30),
      children: [
        const Text(
          'DRESS WITH INTENTION',
          style: TextStyle(
            color: accent,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 8),
        Text('A little more\nthoughtful.', style: headingStyle(31)),
        const SizedBox(height: 10),
        const Text(
          'Discover the people and choices behind a more considered wardrobe.',
          style: TextStyle(color: muted, fontSize: 14, height: 1.5),
        ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: sage,
            borderRadius: BorderRadius.circular(22),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.eco_outlined, color: accent, size: 27),
              SizedBox(height: 20),
              Text(
                'BUY LESS.\nCHOOSE WELL.',
                style: TextStyle(
                  color: ink,
                  fontSize: 25,
                  height: 1.05,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 10),
              Text(
                'Get to know the local makers behind the clothes you choose.',
                style: TextStyle(color: muted, fontSize: 13, height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const _ImpactRow(
          icon: Icons.design_services_outlined,
          title: 'Made by local designers',
          subtitle: 'Explore Filipino creativity, one piece at a time.',
        ),
        const _ImpactRow(
          icon: Icons.recycling_outlined,
          title: 'More considered choices',
          subtitle: 'Learn about the fabric and process behind each item.',
        ),
        const _ImpactRow(
          icon: Icons.favorite_border_rounded,
          title: 'Pieces to keep',
          subtitle: 'Discover thoughtful designs made for repeat wear.',
        ),
        const SizedBox(height: 10),
        const Text(
          'Impact information is illustrative in this prototype.',
          style: TextStyle(color: muted, fontSize: 11),
        ),
      ],
    );

    if (!showAppBar) return content;

    return Scaffold(
      appBar: AppBar(title: const Text('Our local edit')),
      body: content,
    );
  }
}

class _ImpactRow extends StatelessWidget {
  const _ImpactRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 45,
            height: 45,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: accent, size: 22),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(color: muted, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Asks the main shell to show a bottom tab, keeping the bar visible.
/// Ignored if the current tab set has no tab with that label.
class ShowTabNotification extends Notification {
  const ShowTabNotification(this.tab);

  /// The tab's label, e.g. 'Saved'. Indexes differ between roles.
  final String tab;
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = ClosetStoreScope.of(context);
    final session = SessionScope.of(context);
    final isDesigner = session.profile?.isDesigner == true;
    final brand = session.brand;
    final tourRole = TourRole.of(session);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 30),
      children: [
        const Text(
          'YOUR CLOSETX',
          style: TextStyle(
            color: accent,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 8),
        Text('Your style,\nyour way.', style: headingStyle(31)),
        const SizedBox(height: 25),
        const _AccountCard(),
        const SizedBox(height: 8),
        if (!isDesigner)
          _ProfileOption(
            icon: Icons.straighten_rounded,
            title: 'My Fit Profile',
            subtitle: 'Set body measurements for size recommendations',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const FitProfileScreen()),
            ),
          ),
        if (session.profile?.isDesigner == true)
          _DesignerSection(profile: session.profile!),
        const SizedBox(height: 12),
        if (isDesigner) ...[
          if (brand != null)
            _ProfileOption(
              icon: Icons.storefront_outlined,
              title: 'Brand profile',
              subtitle: 'Edit your brand information and logo',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const BrandEditorScreen(),
                ),
              ),
            ),
          if (session.profile?.isApprovedDesigner == true)
            _ProfileOption(
              icon: Icons.checkroom_outlined,
              title: 'My Designs',
              subtitle: 'Manage your uploaded designs',
              onTap: () =>
                  const ShowTabNotification('My Designs').dispatch(context),
            ),
        ] else ...[
          _ProfileOption(
            icon: Icons.bookmark_border_rounded,
            title: 'Saved pieces',
            subtitle: '${store.savedGarments.length} in your edit',
            onTap: () => const ShowTabNotification('Saved').dispatch(context),
          ),
          _ProfileOption(
            icon: Icons.bookmark_add_outlined,
            title: 'Fitting List',
            subtitle: '${store.cartCount} pieces',
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => const CartScreen())),
          ),
        ],
        _ProfileOption(
          icon: Icons.eco_outlined,
          title: 'Our local edit',
          subtitle: 'Meet the makers and materials',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const ImpactScreen(showAppBar: true),
            ),
          ),
        ),
        _ProfileOption(
          icon: Icons.chat_bubble_outline_rounded,
          title: 'Share feedback',
          subtitle: 'Tell us how ClosetX could be better',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const FeedbackScreen()),
          ),
        ),
        if (tourRole != null)
          _ProfileOption(
            icon: Icons.play_circle_outline_rounded,
            title: 'Replay Tour',
            subtitle: 'See the Quick Tour again',
            onTap: () => showQuickTour(context, tourRole),
          ),
        const SizedBox(height: 15),
        Text(
          isDesigner
              ? 'Application status updates appear in the notification icon.'
              : session.isSignedIn
              ? 'Saved pieces are kept in your account. Your Fitting List is '
                    'kept for this session only.'
              : 'Sign in to save pieces and build a Fitting List.',
          style: TextStyle(color: muted, fontSize: 11, height: 1.5),
        ),
      ],
    );
  }
}

class _ProfileOption extends StatelessWidget {
  const _ProfileOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 3),
      leading: Icon(icon, color: muted),
      title: Text(
        title,
        style: const TextStyle(
          color: ink,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(color: muted, fontSize: 11),
      ),
      trailing: const Icon(Icons.chevron_right_rounded, color: muted),
      onTap: onTap,
    );
  }
}

/// Round monogram, or [photo] when there is one.
class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({required this.title, this.photo});

  final String title;
  final ImageProvider? photo;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 28,
    backgroundColor: sage,
    foregroundImage: photo,
    // A photo that fails to load falls back to the monogram underneath.
    onForegroundImageError: photo == null ? null : (_, _) {},
    child: title.isEmpty
        ? const Icon(Icons.person_outline_rounded, color: ink)
        : ExcludeSemantics(
            child: Text(
              title.characters.first.toUpperCase(),
              style: headingStyle(24),
            ),
          ),
  );
}

/// The account's avatar: tap to upload or change the profile photo.
class _ProfilePhotoButton extends StatefulWidget {
  const _ProfilePhotoButton({required this.profile, required this.title});

  final UserProfile profile;
  final String title;

  @override
  State<_ProfilePhotoButton> createState() => _ProfilePhotoButtonState();
}

class _ProfilePhotoButtonState extends State<_ProfilePhotoButton> {
  /// The picked image, shown while it uploads.
  Uint8List? _uploading;

  Future<void> _change() async {
    final session = SessionScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final photo = await pickProfilePhoto(context);
    if (photo == null || !mounted) return;
    setState(() => _uploading = photo.bytes);
    try {
      await session.updateProfilePhoto(photo);
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(friendlyNetworkError(error))),
      );
    } finally {
      if (mounted) setState(() => _uploading = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uploading = _uploading;
    final url = widget.profile.avatarUrl;
    final hasPhoto = url != null && url.isNotEmpty;
    return Semantics(
      button: true,
      label: hasPhoto ? 'Change profile photo' : 'Add profile photo',
      child: Tooltip(
        message: hasPhoto ? 'Change profile photo' : 'Add profile photo',
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: uploading == null ? _change : null,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              _ProfileAvatar(
                title: widget.title,
                photo: uploading != null
                    ? MemoryImage(uploading)
                    : hasPhoto
                    ? NetworkImage(url)
                    : null,
              ),
              if (uploading != null)
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Color(0x66000000),
                      shape: BoxShape.circle,
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                        semanticsLabel: 'Uploading photo',
                      ),
                    ),
                  ),
                ),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: ink,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: const Icon(
                    Icons.photo_camera_outlined,
                    size: 13,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard();

  Future<void> _confirmSignOut(BuildContext context) async {
    final shouldSignOut = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Are you sure you want to sign out of your ClosetX account?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (shouldSignOut != true || !context.mounted) return;

    try {
      await SessionScope.of(context).signOut();
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyNetworkError(error))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final profile = session.profile;
    final signedIn = session.isSignedIn;

    final guestName = session.guestName;

    // An empty title shows a skeleton while the name loads.
    final String title;
    final String? role;
    final String detail;
    if (!signedIn) {
      title = guestName ?? '';
      role = 'Guest';
      detail = 'Guest session · Saved on this device';
    } else if (profile == null) {
      title = session.isLoading ? '' : 'Signed in';
      role = null;
      detail = session.loadError == null
          ? ''
          : friendlyNetworkError(session.loadError!);
    } else if (profile.isDesigner) {
      title = profile.displayName;
      role = 'Designer';
      detail = switch (profile.designerStatus) {
        'approved' => session.brand?.name ?? '',
        'rejected' => 'Application not approved',
        _ => 'Application pending review',
      };
    } else {
      title = profile.displayName;
      role = 'Shopper';
      detail = profile.email;
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (profile != null)
                _ProfilePhotoButton(profile: profile, title: title)
              else
                _ProfileAvatar(title: title),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title.isEmpty)
                      const Shimmer(child: TextBone(16, width: 140))
                    else
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: ink,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          if ((!signedIn && guestName != null) ||
                              profile != null)
                            IconButton(
                              tooltip: profile != null
                                  ? 'Change your name'
                                  : 'Change guest name',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => profile != null
                                  ? showProfileNameDialog(
                                      context,
                                      profile.fullName,
                                    )
                                  : showGuestNameDialog(context, guestName!),
                              icon: const Icon(
                                Icons.edit_outlined,
                                size: 18,
                                color: muted,
                              ),
                            ),
                        ],
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (role != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: sage,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              role,
                              style: const TextStyle(
                                color: ink,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        if (detail.isNotEmpty)
                          Text(
                            detail,
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (signedIn && session.loadError != null)
                IconButton(
                  tooltip: 'Retry',
                  onPressed: session.refresh,
                  icon: const Icon(Icons.refresh_rounded, color: accent),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (signedIn)
            OutlinedButton.icon(
              onPressed: () => _confirmSignOut(context),
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Sign out'),
            )
          else
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (routeContext) => LoginScreen(
                    onContinue: () => Navigator.of(routeContext).pop(),
                  ),
                ),
              ),
              icon: const Icon(Icons.login_rounded, size: 18),
              label: const Text('Sign in or create account'),
            ),
        ],
      ),
    );
  }
}

class _DesignerSection extends StatelessWidget {
  const _DesignerSection({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    final brand = SessionScope.of(context).brand;
    if (!profile.isApprovedDesigner) {
      final rejected = profile.designerStatus == 'rejected';
      return Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: sage,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              rejected ? 'APPLICATION NOT APPROVED' : 'APPLICATION IN REVIEW',
              style: const TextStyle(
                color: accent,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.3,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              rejected
                  ? 'Thank you for applying.'
                  : 'We are reviewing your application.',
              style: headingStyle(20),
            ),
            const SizedBox(height: 6),
            Text(
              rejected
                  ? (profile.designerRejectionReason?.trim().isNotEmpty == true
                        ? profile.designerRejectionReason!
                        : 'Contact ClosetX if you have questions.')
                  : 'We will let you know when your designer access is ready.',
              style: const TextStyle(color: muted, fontSize: 12, height: 1.45),
            ),
          ],
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: sage,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'DESIGNER STUDIO',
            style: TextStyle(
              color: accent,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.3,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            brand == null ? 'Create your brand' : brand.name,
            style: headingStyle(21),
          ),
          const SizedBox(height: 6),
          Text(
            brand == null
                ? 'Set up your label, then upload front and back artwork for each shirt.'
                : !brand.hasLogo
                ? 'Add your brand logo so shoppers recognise your shirts.'
                : brand.location.isEmpty
                ? 'Upload shirts and manage what shoppers see.'
                : brand.location,
            style: const TextStyle(color: muted, fontSize: 12, height: 1.45),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () => brand == null
                ? Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const BrandEditorScreen(),
                    ),
                  )
                : const ShowTabNotification('My Designs').dispatch(context),
            style: FilledButton.styleFrom(
              backgroundColor: ink,
              foregroundColor: Colors.white,
            ),
            icon: Icon(
              brand == null
                  ? Icons.storefront_outlined
                  : Icons.checkroom_outlined,
            ),
            label: Text(brand == null ? 'Create brand' : 'Open studio'),
          ),
        ],
      ),
    );
  }
}
