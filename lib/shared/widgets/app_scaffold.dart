import 'package:flutter/material.dart';

import 'package:mail_forge/core/constants/app_layout.dart';

/// Responsive scaffold wrapper that constrains content width on large viewports.
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.body,
    this.title,
    this.actions,
    this.leading,
    this.floatingActionButton,
    this.bottomNavigationBar,
    this.maxWidth = AppLayout.maxContentWidth,
    this.scrollable = true,
  });

  final Widget body;
  final String? title;
  final List<Widget>? actions;
  final Widget? leading;
  final Widget? floatingActionButton;
  final Widget? bottomNavigationBar;
  final double maxWidth;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: title != null || actions != null || leading != null
          ? AppBar(
              title: title != null ? Text(title!) : null,
              leading: leading,
              actions: actions,
            )
          : null,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = AppLayout.isWideViewport(constraints.maxWidth);
            final padding = isWide
                ? AppLayout.pagePaddingWide
                : AppLayout.pagePaddingMobile;

            final constrainedBody = Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Padding(padding: padding, child: body),
              ),
            );

            if (!scrollable) {
              return constrainedBody;
            }

            return SingleChildScrollView(child: constrainedBody);
          },
        ),
      ),
      floatingActionButton: floatingActionButton,
      bottomNavigationBar: bottomNavigationBar,
    );
  }
}
