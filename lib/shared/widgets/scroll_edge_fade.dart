import 'package:flutter/material.dart';

/// Applies a smooth top/bottom edge fade to scrollable content based on
/// current scroll position:
/// - At top with overflow: bottom fade only.
/// - In middle: both top and bottom fades.
/// - At bottom: top fade only.
/// - No overflow: no fade.
class ScrollEdgeFade extends StatefulWidget {
  const ScrollEdgeFade({super.key, required this.child, this.fadeFraction = 0.12});

  final Widget child;
  final double fadeFraction;

  @override
  State<ScrollEdgeFade> createState() => _ScrollEdgeFadeState();
}

class _ScrollEdgeFadeState extends State<ScrollEdgeFade> {
  final ValueNotifier<({bool top, bool bottom})> _edgeState = ValueNotifier<({bool top, bool bottom})>((top: false, bottom: false));

  @override
  void dispose() {
    _edgeState.dispose();
    super.dispose();
  }

  void _updateFromMetrics(ScrollMetrics metrics) {
    if (metrics.axis != Axis.vertical) return;
    final hasOverflow = metrics.maxScrollExtent > 2.0;
    final showTop = hasOverflow && metrics.pixels > 2.0;
    final showBottom = hasOverflow && metrics.pixels < (metrics.maxScrollExtent - 2.0);
    final next = (top: showTop, bottom: showBottom);
    if (_edgeState.value != next) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _edgeState.value != next) {
          _edgeState.value = next;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        _updateFromMetrics(notification.metrics);
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          _updateFromMetrics(notification.metrics);
          return false;
        },
        child: ValueListenableBuilder<({bool top, bool bottom})>(
          valueListenable: _edgeState,
          builder: (context, edges, child) {
            if (!edges.top && !edges.bottom) {
              return child!;
            }
            final f = widget.fadeFraction.clamp(0.02, 0.35);
            return ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (Rect bounds) {
                return LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    edges.top ? Colors.transparent : Colors.white,
                    Colors.white,
                    Colors.white,
                    edges.bottom ? Colors.transparent : Colors.white,
                  ],
                  stops: [0.0, edges.top ? f : 0.0, edges.bottom ? 1.0 - f : 1.0, 1.0],
                ).createShader(bounds);
              },
              child: child,
            );
          },
          child: widget.child,
        ),
      ),
    );
  }
}
