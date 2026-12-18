import 'package:flutter/widgets.dart';

/// Shared spacing, radius, and responsive layout constants for MailForge.
abstract final class AppLayout {
  // Spacing scale
  static const double spacingXs = 4.0;
  static const double spacingSm = 8.0;
  static const double spacingMd = 16.0;
  static const double spacingLg = 24.0;
  static const double spacingXl = 32.0;

  // Border radii
  static const double radiusSm = 8.0;
  static const double radiusMd = 12.0;
  static const double radiusLg = 16.0;

  // Icon sizes
  static const double iconSm = 18.0;
  static const double iconMd = 20.0;
  static const double iconLg = 24.0;

  // Responsive breakpoints & constraints
  static const double mobileBreakpoint = 600.0;
  static const double tabletBreakpoint = 960.0;
  static const double maxContentWidth = 680.0;
  static const double maxWideContentWidth = 960.0;

  static const EdgeInsets pagePaddingMobile = EdgeInsets.symmetric(
    horizontal: spacingMd,
    vertical: spacingLg,
  );

  static const EdgeInsets pagePaddingWide = EdgeInsets.symmetric(
    horizontal: spacingLg,
    vertical: spacingXl,
  );

  /// Returns true when the viewport width is tablet-sized or wider.
  static bool isWideViewport(double width) => width >= mobileBreakpoint;
}
