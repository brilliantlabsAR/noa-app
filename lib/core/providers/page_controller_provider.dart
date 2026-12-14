import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'page_controller_provider.g.dart';

/// Persistent PageController for Home | MiniApps.
/// initialPage: 0 (home).
@Riverpod(keepAlive: true)
PageController pageController(Ref ref) {
  final controller = PageController(initialPage: 0);
  ref.onDispose(() => controller.dispose());
  return controller;
}

@riverpod
class PageControllerNavigator extends _$PageControllerNavigator {
  @override
  void build() {}

  void animateToPage(int page) {
    final controller = ref.read(pageControllerProvider);
    if (controller.hasClients && controller.page?.round() != page) {
      controller.animateToPage(
        page,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }
}
