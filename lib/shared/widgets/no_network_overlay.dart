import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/core/constants/app_animations.dart';
import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/core/network/network_status_provider.dart';
import 'package:mail_forge/shared/widgets/app_card.dart';
import 'package:mail_forge/shared/widgets/no_data_widget.dart';

/// Full-screen glassmorphism overlay displayed automatically when the device
/// loses internet reachability, and dismissed automatically once online.
class NoNetworkOverlay extends ConsumerWidget {
  const NoNetworkOverlay({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOnline = ref.watch(networkStatusProvider);
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return Stack(
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            ignoring: isOnline,
            child: AnimatedSwitcher(
              duration: disableAnimations ? Duration.zero : AppAnimations.normal,
              switchInCurve: AppAnimations.decelerate,
              switchOutCurve: Curves.easeIn,
              child: isOnline
                  ? const SizedBox.shrink(key: ValueKey('online'))
                  : _NoNetworkBackdrop(
                      key: const ValueKey('offline'),
                      onRetry: () =>
                          ref.read(networkStatusProvider.notifier).recheck(),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NoNetworkBackdrop extends StatelessWidget {
  const _NoNetworkBackdrop({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Stack(
      fit: StackFit.expand,
      children: [
        const ModalBarrier(dismissible: false, color: Colors.transparent),
        BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: ColoredBox(
            color: (isDark ? Colors.black : colorScheme.surface)
                .withValues(alpha: 0.72),
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppLayout.spacingLg),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Material(
                      color: Colors.transparent,
                      child: AppCard(
                        child: NoDataWidget(
                          icon: Icons.wifi_off_rounded,
                          title: 'No Internet Connection',
                          subtitle:
                              'Please check your Wi-Fi or mobile data connection. MailForge will resume automatically when you are back online.',
                          actionLabel: 'Check Again',
                          actionIcon: Icons.refresh_rounded,
                          onAction: onRetry,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
