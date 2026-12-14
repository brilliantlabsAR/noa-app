import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What a page wants in the header's top-right action slot.
///
/// The header is painted above page content, so a page cannot put its own
/// button up there and expect taps to reach it. It hands the button over
/// instead: the page owns what it does, the shell owns where it sits.
@immutable
class HeaderAction {
  const HeaderAction({
    required this.owner,
    required this.routePrefix,
    required this.onTap,
    required this.icon,
    required this.fill,
    required this.border,
    this.tooltip,
  });

  /// Which page registered this, so a page only ever clears its own.
  final Object owner;

  /// The route this belongs to. Tabs live side by side in one PageView and
  /// stay alive off screen, so "whoever registered last" is not the page the
  /// player is looking at — the route is.
  final String routePrefix;
  final VoidCallback onTap;
  final Widget icon;
  final Color fill;
  final Color border;
  final String? tooltip;
}

/// The action for the page currently on screen, or null for the default one.
class HeaderActionSlot extends Notifier<HeaderAction?> {
  @override
  HeaderAction? build() => null;

  void set(HeaderAction action) => state = action;

  /// Ignores a stale clear from a page that has already been replaced.
  void clear(Object owner) {
    if (state?.owner == owner) {
      state = null;
    }
  }
}

final headerActionSlotProvider =
    NotifierProvider<HeaderActionSlot, HeaderAction?>(HeaderActionSlot.new);
