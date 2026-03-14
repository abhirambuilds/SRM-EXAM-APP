import 'package:flutter/material.dart';

class NoScrollBehavior extends ScrollBehavior {
  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    // Removes glow on Android & stretch on newer versions
    return child;
  }

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    // Removes bounce on iOS and edge dragging
    return const ClampingScrollPhysics();
  }
}
