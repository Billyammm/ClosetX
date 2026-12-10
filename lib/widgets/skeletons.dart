/// Loading placeholders. Each one copies the sizes of the content it stands in
/// for, so nothing moves when the data arrives.
library;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Sweeps a soft highlight left to right across the bones below it.
class Shimmer extends StatefulWidget {
  const Shimmer({required this.child, super.key});

  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading',
    child: ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) => ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            final x = _controller.value * 4 - 2;
            return LinearGradient(
              begin: Alignment(x - 1, 0),
              end: Alignment(x + 1, 0),
              colors: const [line, paper, line],
            ).createShader(bounds);
          },
          child: child,
        ),
      ),
    ),
  );
}

class Bone extends StatelessWidget {
  const Bone({this.width, this.height, this.radius = 99, super.key});

  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: line,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

/// A pill exactly as tall as one line of text in [size].
class TextBone extends StatelessWidget {
  const TextBone(this.size, {this.width, super.key});

  final double size;
  final double? width;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.centerLeft,
    children: [
      Text(' ', style: TextStyle(fontSize: size)),
      Bone(width: width, height: size * 0.8),
    ],
  );
}

class _CardSkeleton extends StatelessWidget {
  const _CardSkeleton();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: Bone(width: double.infinity, radius: 17)),
      SizedBox(height: 9),
      Row(
        children: [
          Bone(width: 22, height: 22),
          SizedBox(width: 7),
          TextBone(9, width: 70),
        ],
      ),
      SizedBox(height: 5),
      TextBone(13, width: 110),
      SizedBox(height: 4),
      TextBone(12, width: 52),
    ],
  );
}

/// Stands in for the two-column design grid.
class SliverGridSkeleton extends StatelessWidget {
  const SliverGridSkeleton({super.key});

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
    sliver: SliverGrid(
      delegate: SliverChildBuilderDelegate(
        (_, _) => const Shimmer(child: _CardSkeleton()),
        childCount: 4,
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

/// Rows with a leading shape and a few lines: lists of people or designs.
class ListSkeleton extends StatelessWidget {
  const ListSkeleton({
    this.count = 5,
    this.leading = const Bone(width: 40, height: 40),
    this.lines = 2,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    super.key,
  });

  /// Rows shaped like a designer's own designs.
  const ListSkeleton.designs({super.key})
    : count = 4,
      leading = const Bone(width: 76, height: 92, radius: 13),
      lines = 4,
      padding = const EdgeInsets.fromLTRB(20, 8, 20, 8);

  final int count;
  final Widget? leading;
  final int lines;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Shimmer(
    child: SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: padding,
      child: Column(
        children: [
          for (var row = 0; row < count; row++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (leading != null) ...[leading!, const SizedBox(width: 13)],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < lines; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: TextBone(
                              i == 0 ? 15 : 12,
                              width: i == 0 ? 130 : (i.isOdd ? 200 : 150),
                            ),
                          ),
                      ],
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

/// Chat bubbles alternating between the two sides.
class ChatSkeleton extends StatelessWidget {
  const ChatSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Shimmer(
    child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        for (final (mine, width) in const [
          (false, 210.0),
          (true, 160.0),
          (false, 250.0),
          (true, 190.0),
        ])
          Align(
            alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Bone(width: width, height: 40, radius: 16),
            ),
          ),
      ],
    ),
  );
}
