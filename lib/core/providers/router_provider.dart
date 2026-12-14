import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:go_router/go_router.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/core/router/router_change_notifier.dart';
import 'package:noa/core/router/router_config.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:logging/logging.dart';

part 'router_provider.freezed.dart';
part 'router_provider.g.dart';

final _log = Logger('NavigationState');

/// Pending overlay deep-link signal
class PendingOverlay {
  final String path;
  final String overlay;
  const PendingOverlay({required this.path, required this.overlay});
}

/// One-shot provider that stores a pending overlay to open after base route loads
@riverpod
class PendingOverlaySignal extends _$PendingOverlaySignal {
  @override
  PendingOverlay? build() => null;

  void setForPath({required String path, required String overlay}) {
    state = PendingOverlay(path: path, overlay: overlay);
  }

  void clear() => state = null;
}

/// Provider for the GoRouter instance
@riverpod
GoRouter goRouter(Ref ref) {
  return RouterConfig.router(ref);
}

/// Provider for the RouterChangeNotifier that bridges Riverpod state with GoRouter
@riverpod
RouterChangeNotifier routerChangeNotifier(Ref ref) {
  final notifier = RouterChangeNotifier(ref);
  ref.onDispose(notifier.dispose);
  return notifier;
}

/// Navigation state provider that integrates with AppStateManager
/// This serves as a bridge between widgets and the AppStateManager navigation functionality
@riverpod
class NavigationState extends _$NavigationState {
  @override
  NavigationStateModel build() {
    // Keep this provider alive to avoid disposal during route transitions
    // while async or router operations are in-flight.
    // This prevents "Cannot use Ref after it has been disposed" on tab taps.
    ref.keepAlive();
    // Sync navigation fields only — avoid listening to the full AppState blob.
    ref.listen(
      appStateManagerProvider.select(
        (s) => (s.navigationIndex, s.currentRoute, s.isLoading, s.isNavigating),
      ),
      (previous, next) {
        if (previous != null &&
            previous.$1 == next.$1 &&
            previous.$2 == next.$2 &&
            previous.$3 == next.$3 &&
            previous.$4 == next.$4) {
          return;
        }
        if (!ref.mounted) return;
        state = NavigationStateModel(
          currentIndex: next.$1,
          currentRoute: next.$2,
          isLoading: next.$3 || next.$4,
          lastError: state.lastError,
        );
      },
    );

    // Initialize with current app state
    final appState = ref.watch(
      appStateManagerProvider.select(
        (state) => (
          state.navigationIndex,
          state.currentRoute,
          state.isLoading,
          state.isNavigating,
        ),
      ),
    );
    return NavigationStateModel(
      currentIndex: appState.$1,
      currentRoute: appState.$2,
      isLoading: appState.$3 || appState.$4,
    );
  }

  /// Navigate to a specific tab by index
  Future<void> navigateToTab(int index) async {
    try {
      final router = ref.read(goRouterProvider);
      final stateManager = ref.read(appStateManagerProvider.notifier);

      // Determine target route from index
      final route = RouteConstants.getTabRoute(index);

      // Navigate using GoRouter, then sync AppStateManager
      router.go(route);
      stateManager.navigateToTab(index);
    } catch (e) {
      _handleNavigationError('Failed to navigate to tab $index', e);
    }
  }

  /// Navigate to a specific route
  Future<void> navigateToRoute(String route) async {
    try {
      final router = ref.read(goRouterProvider);
      final stateManager = ref.read(appStateManagerProvider.notifier);

      // Update AppStateManager first
      stateManager.updateRoute(route);

      // Navigate using GoRouter
      await router.push(route);

      // Update local state
      if (!ref.mounted) return;
      state = state.copyWith(currentRoute: route, isLoading: false);
    } catch (e) {
      _handleNavigationError('Failed to navigate to route $route', e);
    }
  }

  /// Push a new route onto the navigation stack
  Future<void> pushRoute(String route) async {
    try {
      final router = ref.read(goRouterProvider);
      final stateManager = ref.read(appStateManagerProvider.notifier);

      // Update AppStateManager
      stateManager.updateRoute(route);

      // Push route using GoRouter
      await router.push(route);

      // Update local state
      if (!ref.mounted) return;
      state = state.copyWith(currentRoute: route, isLoading: false);
    } catch (e) {
      _handleNavigationError('Failed to push route $route', e);
    }
  }

  /// Pop the current route
  Future<void> popRoute() async {
    try {
      final router = ref.read(goRouterProvider);

      // Pop route using GoRouter
      if (router.canPop()) {
        router.pop();

        // Update AppStateManager with the previous route
        final previousRoute = router.routeInformationProvider.value.uri.path;
        final stateManager = ref.read(appStateManagerProvider.notifier);
        stateManager.updateRoute(previousRoute);

        // Local state will be updated by the listener we set up in build()
      }
    } catch (e) {
      _handleNavigationError('Failed to pop route', e);
    }
  }

  /// Replace the current route
  Future<void> replaceRoute(String route) async {
    try {
      final router = ref.read(goRouterProvider);
      final stateManager = ref.read(appStateManagerProvider.notifier);

      // Update AppStateManager
      stateManager.updateRoute(route);

      // Replace route using GoRouter
      router.pushReplacement(route);

      // Local state will be updated by the listener we set up in build()
    } catch (e) {
      _handleNavigationError('Failed to replace route $route', e);
    }
  }

  /// Navigate to Home (Local/Global map) — page index 0 → `/avatar`.
  Future<void> goHome() async {
    await navigateToTab(HeaderBrandConstants.homePageIndex);
  }

  /// Navigate to MiniApps — page index 1 → `/tools`.
  Future<void> goMiniApps() async {
    await navigateToTab(HeaderBrandConstants.miniAppPageIndex);
  }

  /// Alias for [goMiniApps] (legacy name).
  Future<void> goPrograms() async => goMiniApps();

  /// Get the current navigation index
  int get currentIndex => state.currentIndex;

  /// Get the current route
  String get currentRoute => state.currentRoute;

  /// Check if navigation is currently loading
  bool get isLoading => state.isLoading;

  /// Handle navigation errors
  void _handleNavigationError(String message, dynamic error) {
    // Update state to show error
    if (ref.mounted) {
      state = state.copyWith(isLoading: false, lastError: '$message: $error');
    }

    // You could add logging or error reporting here
    // Using simple logging for now - replace with proper logging framework
    _log.warning('Navigation Error: $message: $error');
  }

  /// Clear any navigation errors
  void clearError() {
    if (ref.mounted) {
      state = state.copyWith(lastError: null);
    }
  }
}

/// Model for navigation state
@freezed
sealed class NavigationStateModel with _$NavigationStateModel {
  const factory NavigationStateModel({
    required int currentIndex,
    required String currentRoute,
    required bool isLoading,
    String? lastError,
  }) = _NavigationStateModel;

  const NavigationStateModel._();
}

/// Extension methods for NavigationState provider
extension NavigationStateExtension on WidgetRef {
  /// Check if the current route is a tab route
  bool get isCurrentRouteTab {
    final navigationState = read(navigationStateProvider);
    return RouteConstants.getTabIndex(navigationState.currentRoute) >= 0;
  }

  /// Get the current tab index (returns -1 if not on a tab)
  int get currentTabIndex {
    final navigationState = read(navigationStateProvider);
    return RouteConstants.getTabIndex(navigationState.currentRoute);
  }

  /// Check if we can pop the current route
  bool get canPop {
    final router = read(goRouterProvider);
    return router.canPop();
  }
}
