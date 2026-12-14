import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/core/providers/router_provider.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

/// The shell tab a piece of UI is drawn over.
///
/// Full-screen overlays (evolution, NPC / PvP encounters, challenge
/// wizard) and map actions belong to Home; mini-app screens to MiniApps.
/// Opened over the other tab they sit on the wrong page, and closing them
/// there leaves the shell chrome wrong.
enum ShellTab { home, miniApps }

/// How long the PageView slide takes to settle (300 ms animation + margin).
const Duration _shellTabSettle = Duration(milliseconds: 320);

/// Brings [tab] on screen before tab-specific UI opens: push taps, toast
/// taps, inbox rows. Already on [tab]: returns at once, no delay. Otherwise
/// routes there, slides the PageView and waits for the slide to settle.
///
/// [read] is `ref.read` from a `Ref` or a `WidgetRef`.
Future<void> ensureShellTab(
  T Function<T>(ProviderListenable<T>) read,
  ShellTab tab,
) async {
  final (:page, :route, :onPage, :onRoute) = _where(read, tab);
  if (onPage && onRoute) {
    return;
  }
  if (!onRoute) {
    read(goRouterProvider).go(route);
  }
  read(pageControllerNavigatorProvider.notifier).animateToPage(page);
  await Future<void>.delayed(_shellTabSettle);
}

/// [tab] is on screen now (its page and exactly its route): for work that
/// started there and must not land on another tab when it finishes late.
bool isShellTabShown(T Function<T>(ProviderListenable<T>) read, ShellTab tab) {
  final w = _where(read, tab);
  return w.onPage && w.onRoute;
}

({int page, String route, bool onPage, bool onRoute}) _where(
  T Function<T>(ProviderListenable<T>) read,
  ShellTab tab,
) {
  final page = switch (tab) {
    ShellTab.home => HeaderBrandConstants.homePageIndex,
    ShellTab.miniApps => HeaderBrandConstants.miniAppPageIndex,
  };
  final controller = read(pageControllerProvider);
  final onPage =
      !controller.hasClients ||
      HeaderBrandConstants.pageValue(controller).round() == page;
  final router = read(goRouterProvider);
  final route = switch (tab) {
    ShellTab.home => RouteConstants.avatar,
    ShellTab.miniApps => RouteConstants.tools,
  };
  final location = router.routerDelegate.currentConfiguration.uri.path;
  // Exactly the tab route: a page pushed on top of it (program editor,
  // chat) must be left too.
  final onRoute = switch (tab) {
    ShellTab.home =>
      location == RouteConstants.avatar ||
          location == RouteConstants.home ||
          location == RouteConstants.world,
    ShellTab.miniApps => location == RouteConstants.tools,
  };
  return (page: page, route: route, onPage: onPage, onRoute: onRoute);
}
