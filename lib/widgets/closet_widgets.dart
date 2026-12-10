import 'package:flutter/material.dart';

import '../models/garment.dart';
import '../screens/brand_profile_screen.dart';
import '../state/closet_store.dart';
import '../theme.dart';
import '../utils/network.dart';
import 'skeletons.dart';

class FashionImage extends StatelessWidget {
  const FashionImage({
    required this.imageUrl,
    required this.background,
    super.key,
  });

  final String imageUrl;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      imageUrl,
      fit: BoxFit.cover,
      frameBuilder: (context, child, frame, wasSynchronous) =>
          wasSynchronous || frame != null
          ? child
          : const Shimmer(child: Bone(radius: 0)),
      errorBuilder: (context, error, stackTrace) => Container(
        color: background,
        alignment: Alignment.center,
        child: const Icon(
          Icons.checkroom_outlined,
          color: Colors.white70,
          size: 42,
        ),
      ),
    );
  }
}

/// A brand's logo in a circle, falling back to its initial.
class BrandLogo extends StatelessWidget {
  const BrandLogo({
    required this.name,
    required this.logoUrl,
    this.size = 22,
    super.key,
  });

  final String name;
  final String? logoUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initial = Text(
      name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
      style: TextStyle(
        color: ink,
        fontSize: size * 0.45,
        fontWeight: FontWeight.w700,
      ),
    );
    final logoUrl = this.logoUrl;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: line),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: logoUrl == null || logoUrl.isEmpty
          ? initial
          : Image.network(
              logoUrl,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => initial,
            ),
    );
  }
}

/// Brand logo and name. Taps open the brand unless [linkBrand] is false.
class BrandTag extends StatelessWidget {
  const BrandTag({
    required this.garment,
    this.logoSize = 22,
    this.style = const TextStyle(
      color: muted,
      fontSize: 9,
      fontWeight: FontWeight.w700,
      letterSpacing: 1,
    ),
    this.linkBrand = true,
    super.key,
  });

  final Garment garment;
  final bool linkBrand;
  final double logoSize;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final brandId = linkBrand ? garment.brandId : null;
    final large = logoSize >= 30;
    final tag = Row(
      children: [
        BrandLogo(
          name: garment.designer,
          logoUrl: garment.designerLogoUrl,
          size: logoSize,
        ),
        SizedBox(width: logoSize * 0.32),
        Flexible(
          child: Text(
            garment.designer.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        if (large && brandId != null)
          Icon(Icons.chevron_right_rounded, color: style.color),
      ],
    );
    // Padded either way, so linked and unlinked tags are the same height.
    final padded = Padding(
      padding: EdgeInsets.symmetric(vertical: large ? 9 : 5),
      child: tag,
    );
    if (brandId == null) return padded;
    return Semantics(
      button: true,
      hint: 'View brand',
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => BrandProfileScreen(brandId: brandId),
          ),
        ),
        child: padded,
      ),
    );
  }
}

class GarmentCard extends StatelessWidget {
  const GarmentCard({
    required this.garment,
    required this.isSaved,
    required this.onSave,
    required this.onTap,
    this.showSaveButton = true,
    this.linkBrand = true,
    super.key,
  });

  final Garment garment;
  final bool isSaved;
  final VoidCallback onSave;
  final VoidCallback onTap;
  final bool showSaveButton;
  final bool linkBrand;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(17),
                  child: FashionImage(
                    imageUrl: garment.imageUrl,
                    background: garment.color,
                  ),
                ),
                Positioned(
                  top: 9,
                  left: 9,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.favorite_rounded,
                          color: accent,
                          size: 13,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${garment.saveCount}',
                          style: const TextStyle(
                            color: ink,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (showSaveButton)
                  Positioned(
                    top: 9,
                    right: 9,
                    child: Material(
                      color: Colors.white.withValues(alpha: 0.94),
                      shape: const CircleBorder(),
                      child: InkWell(
                        onTap: onSave,
                        customBorder: const CircleBorder(),
                        child: Padding(
                          padding: const EdgeInsets.all(7),
                          child: Icon(
                            isSaved
                                ? Icons.bookmark_rounded
                                : Icons.bookmark_border_rounded,
                            color: isSaved ? accent : ink,
                            size: 18,
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: 9,
                  bottom: 9,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: paper.withValues(alpha: 0.95),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.eco_outlined, size: 12, color: accent),
                        const SizedBox(width: 4),
                        Text(
                          garment.impact,
                          style: const TextStyle(
                            color: ink,
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          BrandTag(garment: garment, linkBrand: linkBrand),
          Text(
            garment.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: ink,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            garment.formattedPrice,
            style: const TextStyle(
              color: ink,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// The shared "could not load" view: friendly text and a Retry button.
class ErrorState extends StatelessWidget {
  const ErrorState({
    required this.title,
    required this.error,
    required this.onRetry,
    super.key,
  });

  final String title;
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: Icons.cloud_off_outlined,
    title: title,
    message: friendlyNetworkError(error),
    onRetry: onRetry,
  );
}

/// A [StreamBuilder] that holds its stream across rebuilds and can retry it.
class RetryStreamBuilder<T> extends StatefulWidget {
  const RetryStreamBuilder({
    required this.create,
    required this.builder,
    required this.errorTitle,
    this.loading = const ListSkeleton(),
    super.key,
  });

  final Stream<T> Function() create;
  final Widget Function(BuildContext context, T data) builder;
  final String errorTitle;
  final Widget loading;

  @override
  State<RetryStreamBuilder<T>> createState() => _RetryStreamBuilderState<T>();
}

class _RetryStreamBuilderState<T> extends State<RetryStreamBuilder<T>> {
  late Stream<T> _stream = widget.create();

  @override
  Widget build(BuildContext context) => StreamBuilder<T>(
    stream: _stream,
    builder: (context, snapshot) {
      final data = snapshot.data;
      if (snapshot.hasError) {
        return ErrorState(
          title: widget.errorTitle,
          error: snapshot.error!,
          onRetry: () => setState(() => _stream = widget.create()),
        );
      }
      return data == null ? widget.loading : widget.builder(context, data);
    },
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.onRetry,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 34, color: accent),
            const SizedBox(height: 12),
            Text(title, style: headingStyle(19), textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: muted, fontSize: 13, height: 1.5),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ClosetLogo extends StatelessWidget {
  const ClosetLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return const Text.rich(
      TextSpan(
        style: TextStyle(
          color: ink,
          fontSize: 30,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.5,
        ),
        children: [
          TextSpan(text: 'closet'),
          TextSpan(
            text: 'X',
            style: TextStyle(color: brandX),
          ),
        ],
      ),
    );
  }
}

class CartCountButton extends StatelessWidget {
  const CartCountButton({required this.onPressed, super.key});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final count = ClosetStoreScope.of(context).cartCount;
    return IconButton(
      tooltip: 'Fitting List',
      onPressed: onPressed,
      icon: Badge(
        isLabelVisible: count > 0,
        label: Text('$count'),
        child: const Icon(Icons.bookmark_add_outlined),
      ),
    );
  }
}
