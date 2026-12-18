import 'package:flutter/material.dart';

import 'package:mail_forge/core/constants/app_animations.dart';

/// Subtle fade + upward slide entrance for list items as they enter the viewport.
class AnimatedReveal extends StatelessWidget {
  const AnimatedReveal({super.key, required this.child, this.offsetY = 12.0, this.duration = AppAnimations.listItem});

  final Widget child;
  final double offsetY;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      return child;
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: duration,
      curve: AppAnimations.standard,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(offset: Offset(0, (1.0 - value) * offsetY), child: child),
        );
      },
      child: child,
    );
  }
}

/// Smoothly expands and collapses [child] using [AnimatedSize] and fade.
class AnimatedExpandable extends StatelessWidget {
  const AnimatedExpandable({
    super.key,
    required this.isExpanded,
    required this.child,
    this.duration = AppAnimations.expand,
    this.alignment = Alignment.topCenter,
  });

  final bool isExpanded;
  final Widget child;
  final Duration duration;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final effectiveDuration = disableAnimations ? Duration.zero : duration;

    return AnimatedSize(
      duration: effectiveDuration,
      curve: AppAnimations.emphasized,
      alignment: alignment,
      child: isExpanded
          ? AnimatedOpacity(opacity: 1.0, duration: effectiveDuration, curve: AppAnimations.standard, child: child)
          : const SizedBox.shrink(),
    );
  }
}
