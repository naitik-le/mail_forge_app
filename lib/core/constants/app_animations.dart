import 'package:flutter/animation.dart';

/// Centralized animation durations and curves for MailForge.
abstract final class AppAnimations {
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration normal = Duration(milliseconds: 240);
  static const Duration expand = Duration(milliseconds: 240);
  static const Duration listItem = Duration(milliseconds: 220);
  static const Duration pageTransition = Duration(milliseconds: 260);

  static const Curve standard = Curves.easeOutCubic;
  static const Curve decelerate = Curves.easeOutQuart;
  static const Curve emphasized = Curves.easeInOutCubic;
}
