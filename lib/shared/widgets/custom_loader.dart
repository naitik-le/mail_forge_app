import 'dart:ui';

import 'package:flutter/material.dart';

import 'package:mail_forge/core/constants/app_layout.dart';

/// Reusable, theme-aware loading indicator for MailForge.
///
/// - [CustomLoader] — centered page/section loader.
/// - [CustomLoader.inline] — compact spinner for buttons and app-bar icons.
/// - [CustomLoader.badge] — elevated circular surface loader.
/// - [CustomLoader.overlay] — full-screen glassmorphism blur overlay that
///   blocks all pointer interactions with the screen behind it.
class CustomLoader extends StatelessWidget {
  const CustomLoader({super.key, this.size = 36.0, this.strokeWidth = 3.0, this.color, this.message, this.centered = true})
    : _variant = _LoaderVariant.standard,
      blurSigma = 0.0,
      barrierColor = null;

  /// Compact inline loader suitable for buttons and icon actions.
  const CustomLoader.inline({super.key, this.size = 18.0, this.strokeWidth = 2.0, this.color})
    : message = null,
      centered = false,
      _variant = _LoaderVariant.standard,
      blurSigma = 0.0,
      barrierColor = null;

  /// Elevated circular badge loader for prominent card states.
  const CustomLoader.badge({super.key, this.size = 28.0, this.strokeWidth = 2.8, this.color, this.message, this.centered = true})
    : _variant = _LoaderVariant.badge,
      blurSigma = 0.0,
      barrierColor = null;

  /// Full-screen glassmorphism blur overlay that blocks all taps behind it.
  const CustomLoader.overlay({super.key, this.size = 32.0, this.strokeWidth = 3.0, this.color, this.message, this.blurSigma = 8.0, this.barrierColor})
    : centered = true,
      _variant = _LoaderVariant.overlay;

  final double size;
  final double strokeWidth;
  final Color? color;
  final String? message;
  final bool centered;
  final double blurSigma;
  final Color? barrierColor;
  final _LoaderVariant _variant;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final indicatorColor = color ?? colorScheme.primary;

    final spinner = SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(strokeWidth: strokeWidth, valueColor: AlwaysStoppedAnimation<Color>(indicatorColor)),
    );

    if (_variant == _LoaderVariant.overlay) {
      final isDark = theme.brightness == Brightness.dark;
      final effectiveBarrier = barrierColor ?? (isDark ? Colors.black.withValues(alpha: 0.42) : Colors.white.withValues(alpha: 0.35));

      return AbsorbPointer(
        absorbing: true,
        child: SizedBox.expand(
          child: Stack(
            children: [
              const ModalBarrier(dismissible: false, color: Colors.transparent),
              Positioned.fill(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
                  child: ColoredBox(color: effectiveBarrier),
                ),
              ),
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppLayout.radiusLg),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: blurSigma * 1.5, sigmaY: blurSigma * 1.5),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppLayout.spacingLg, vertical: AppLayout.spacingLg),
                      decoration: BoxDecoration(
                        color: colorScheme.surface.withValues(alpha: isDark ? 0.72 : 0.78),
                        borderRadius: BorderRadius.circular(AppLayout.radiusLg),
                        border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.55)),
                        boxShadow: [BoxShadow(color: colorScheme.shadow.withValues(alpha: 0.14), blurRadius: 20, offset: const Offset(0, 8))],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          spinner,
                          if (message != null && message!.trim().isNotEmpty) ...[
                            const SizedBox(height: AppLayout.spacingMd),
                            Text(
                              message!,
                              style: theme.textTheme.bodyMedium?.copyWith(color: colorScheme.onSurface, fontWeight: FontWeight.w500),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget indicator = spinner;
    if (_variant == _LoaderVariant.badge) {
      indicator = Container(
        padding: const EdgeInsets.all(AppLayout.spacingMd),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: colorScheme.shadow.withValues(alpha: 0.14), blurRadius: 12, offset: const Offset(0, 4))],
          border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.6)),
        ),
        child: spinner,
      );
    }

    Widget content = indicator;
    if (message != null && message!.trim().isNotEmpty) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          indicator,
          const SizedBox(height: AppLayout.spacingMd),
          Text(
            message!,
            style: theme.textTheme.bodyMedium?.copyWith(color: colorScheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ],
      );
    }

    return centered ? Center(child: content) : content;
  }
}

enum _LoaderVariant { standard, badge, overlay }

/// Convenience wrapper that displays [CustomLoader.overlay] over [child]
/// whenever [isLoading] is `true`, blocking all behind-screen taps with a
/// glassmorphism blur effect.
class CustomLoaderOverlay extends StatelessWidget {
  const CustomLoaderOverlay({super.key, required this.isLoading, required this.child, this.message, this.blurSigma = 8.0, this.barrierColor});

  final bool isLoading;
  final Widget child;
  final String? message;
  final double blurSigma;
  final Color? barrierColor;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        if (isLoading)
          Positioned.fill(
            child: CustomLoader.overlay(message: message, blurSigma: blurSigma, barrierColor: barrierColor),
          ),
      ],
    );
  }
}
