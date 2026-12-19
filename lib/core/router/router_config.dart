import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/noa_env_constants.dart';
import 'package:noa/core/providers/router_provider.dart';
import 'package:noa/features/programs/providers/pending_store_program_provider.dart';
// Settings overlay is now handled in-tree via provider; no route import.
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/core/state/app_state.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/cloud_ai_consent/providers/cloud_ai_consent_provider.dart';
import 'package:noa/features/billing/ui/pages/noa_plans_page.dart';
import 'package:noa/features/cloud_ai_consent/ui/pages/cloud_ai_consent_page.dart';
import 'package:noa/features/home/ui/pages/splash_page.dart';
import 'package:noa/features/login/login_page.dart';
// Home is provided via SwipeTabsPage center
import 'package:noa/features/navigation/ui/pages/swipe_tabs_page.dart';
import 'package:noa/features/onboarding/providers/welcome_intro_provider.dart';
import 'package:noa/features/onboarding/ui/pages/welcome_page.dart';
import 'package:noa/features/programs/guided/guided_program_editor.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/providers/programs_catalog_loader.dart';
import 'package:noa/widgets/global/navigation_shell.dart';

/// Router configuration with redirect logic driven by [AppState.isLoggedIn].
class RouterConfig {
  static final _logger = Logger('RouterConfig');

  /// The program id of a Store share link. Ids are letters, digits, `-` and
  /// `_` only: the id goes into an API path, so `..`, `%2F` or a query from a
  /// crafted link must not reach it.
  static String? _storeProgramIdFromPath(String path) {
    final tools = RegExp(r'^/tools/store/([A-Za-z0-9_-]+)/?$').firstMatch(path);
    if (tools != null) {
      return tools.group(1);
    }
    final pub = RegExp(r'^/store/([A-Za-z0-9_-]+)/?$').firstMatch(path);
    return pub?.group(1);
  }

  static void _stashStoreProgramId(Ref ref, String? programId) {
    if (programId == null || programId.isEmpty) {
      return;
    }
    try {
      ref.read(pendingStoreProgramIdProvider.notifier).set(programId);
    } catch (_) {}
  }

  /// Root navigator key so we can present certain routes (like modal sheets)
  /// above the shell's nested navigator. This prevents popping the last page
  /// from a sub-navigator when dismissing the sheet via drag.
  static final GlobalKey<NavigatorState> rootNavigatorKey =
      GlobalKey<NavigatorState>();

  static GoRouter router(Ref ref) {
    return GoRouter(
      navigatorKey: rootNavigatorKey,
      initialLocation: RouteConstants.splash,
      // Route history is personal data: debug and dev (tester) builds only.
      debugLogDiagnostics: kDebugMode || NoaEnvConstants.flavor == 'dev',

      // Redirect logic based on AppStateManager auth state
      redirect: (context, state) {
        // Get the AppStateManager state
        final appState = ref.read(appStateManagerProvider);
        final currentRoute = state.uri.toString();
        final currentPath = state.uri.path;

        // Log redirect decisions for debugging
        _logRedirectDecision(currentRoute, appState, ref);

        // Keep splash visible until restoreSession() finishes
        final isSplash = currentRoute == RouteConstants.splash;
        final servicesReady = appState.serviceStatus == AppServiceStatus.ready;
        if (isSplash && !servicesReady) {
          return null;
        }
        if (!servicesReady && !isSplash) {
          // Cold-start Store deeplink arrives before services are ready.
          _stashStoreProgramId(ref, _storeProgramIdFromPath(currentPath));
          return RouteConstants.splash; // send back to splash until ready
        }

        // Ask / Make / Play welcome: once per install, before consent and
        // login. A signed-in session never sees it (app updates skip it).
        const welcomeRoute = RouteConstants.welcome;
        if (!appState.isLoggedIn && !ref.read(welcomeIntroSeenProvider)) {
          // Keep a cold-start Store link for after login.
          _stashStoreProgramId(ref, _storeProgramIdFromPath(currentPath));
          return currentRoute == welcomeRoute ? null : welcomeRoute;
        }

        // Cloud AI consent comes before anything else — login included.
        // Until it is given nothing may reach the cloud (App Review 5.1.1).
        const consentRoute = RouteConstants.cloudAiConsent;
        if (!ref.read(cloudAiConsentProvider)) {
          return currentRoute == consentRoute ? null : consentRoute;
        }
        if (currentRoute == consentRoute || currentRoute == welcomeRoute) {
          return appState.isLoggedIn
              ? RouteConstants.home
              : RouteConstants.login;
        }

        // Auth-based routing once services are ready
        // By the time we navigate, all data is already loaded
        switch (appState.authStatus) {
          case AppAuthStatus.unauthenticated:
            // Preserve Store deeplink across login.
            _stashStoreProgramId(ref, _storeProgramIdFromPath(currentPath));
            // Always send unauthenticated users to /login, even from /splash
            if (currentRoute != RouteConstants.login) {
              return RouteConstants.login;
            }
            return null;

          case AppAuthStatus.login:
            _stashStoreProgramId(ref, _storeProgramIdFromPath(currentPath));
            // User is in login process - allow login routes only
            final allowedLoginRoutes = [
              RouteConstants.login,
              RouteConstants.splash,
            ];
            if (!allowedLoginRoutes.contains(currentRoute)) {
              return RouteConstants.login;
            }
            return null;

          case AppAuthStatus.register:
            // User is in registration process - allow login/register routes
            final allowedRegisterRoutes = [
              RouteConstants.login,
              RouteConstants.splash,
            ];
            if (!allowedRegisterRoutes.contains(currentRoute)) {
              return RouteConstants.login;
            }
            return null;

          case AppAuthStatus.onboarding:
            // Onboarding is now modular on the homepage. Treat as authenticated.
            // Fall through to authenticated handler.
            continue authenticated;

          authenticated:
          case AppAuthStatus.authenticated:
            // User is fully authenticated - allow main app routes
            final restrictedAuthRoutes = [
              RouteConstants.splash,
              RouteConstants.login,
            ];

            // Store listing deeplink → Tools tab + pending sheet open
            final storeProgramId = _storeProgramIdFromPath(currentPath);
            if (storeProgramId != null) {
              _stashStoreProgramId(ref, storeProgramId);
              return RouteConstants.tools;
            }

            // Bare Store link (payment "Back to Noa", shared site link): no
            // listing to open, so land on Home. Logged out, the cases above
            // already send it to login, then Home.
            if (currentPath == '/store' || currentPath == '/store/') {
              return RouteConstants.avatar;
            }

            // Normalize legacy paths to Home | MiniApp tabs
            const legacyToTri = {
              RouteConstants.home: RouteConstants.avatar,
              RouteConstants.world: RouteConstants.avatar,
              '/build': RouteConstants.avatar,
              '/profile': RouteConstants.avatar,
              '/programs': RouteConstants.tools,
            };
            if (legacyToTri.containsKey(currentRoute)) {
              return legacyToTri[currentRoute]!;
            }

            // Legacy program editor path -> new tools program editor path
            if (currentRoute.startsWith('/programs/editor/')) {
              final id = currentRoute.substring('/programs/editor/'.length);
              return RouteConstants.getProgramEditorRoute(id);
            }

            // Normalize overlay deep link param for tabs: /:tab?overlay=settings -> /:tab
            final qp = state.uri.queryParameters;
            final isTab =
                currentRoute.startsWith(RouteConstants.tools) ||
                currentRoute.startsWith(RouteConstants.avatar) ||
                currentRoute.startsWith(RouteConstants.world) ||
                currentRoute.startsWith(RouteConstants.home);
            if (isTab && qp['overlay'] == 'settings') {
              // Signal pending overlay open to the shell and strip query
              try {
                ref
                    .read(pendingOverlaySignalProvider.notifier)
                    .setForPath(path: state.uri.path, overlay: 'settings');
              } catch (_) {}
              return state.uri.replace(queryParameters: {}).toString();
            }

            if (restrictedAuthRoutes.contains(currentRoute)) {
              // Deeplink stashed at cold start / login: land on Tools so the
              // Library page builds and opens the Store sheet.
              final pendingStore = ref.read(pendingStoreProgramIdProvider);
              if (pendingStore != null && pendingStore.isNotEmpty) {
                return RouteConstants.tools;
              }
              return RouteConstants.avatar;
            }
            return null;
        }
      },

      // Add observer for navigation state coordination
      observers: [_NavigationStateObserver(ref)],

      // Make router reactive to auth and service state changes
      refreshListenable: ref.watch(routerChangeNotifierProvider),

      routes: [
        // Splash screen
        GoRoute(
          path: RouteConstants.splash,
          name: 'splash',
          builder: (context, state) => const SplashPage(),
        ),

        // Authentication routes
        GoRoute(
          path: RouteConstants.welcome,
          builder: (context, state) => const WelcomePage(),
        ),
        GoRoute(
          path: RouteConstants.cloudAiConsent,
          builder: (context, state) => const CloudAiConsentPage(),
        ),
        GoRoute(
          path: RouteConstants.login,
          name: 'login',
          builder: (context, state) => const LoginForm(),
        ),

        // Onboarding route removed — onboarding is now modular on homepage

        // Program editor now renders inside the shell so the global
        // background/logo/avatar/nav remain visible

        // Settings overlay is handled in-tree via provider (Route A). No /tune route.

        // Main app shell with nested routes
        ShellRoute(
          builder: (context, state, child) => NavigationShell(child: child),
          routes: [
            // Consolidated swipeable tabs route (tools, avatar, world, home)
            GoRoute(
              path: '/:tab(tools|avatar|home)',
              name: 'swipe_tabs',
              builder: (context, state) => const SwipeTabsPage(),
            ),
          ],
        ),

        // App Store paywall — full-screen, above the shell
        GoRoute(
          parentNavigatorKey: RouterConfig.rootNavigatorKey,
          path: RouteConstants.plans,
          name: 'plans',
          builder: (context, state) => const NoaPlansPage(),
        ),

        // Program editor — full-screen, above the shell (no NavigationShell chrome)
        GoRoute(
          parentNavigatorKey: RouterConfig.rootNavigatorKey,
          path: RouteConstants.programEditor,
          name: 'program_editor',
          builder: (context, state) {
            final programId = state.pathParameters['programId']!;
            return _ProgramEditorLoader(programId: programId);
          },
        ),
      ],

      // Basic error handling
      // A generic message: the unknown link can come from another app or a
      // web page, so it is not shown back to the user.
      errorBuilder: (context, state) =>
          const Scaffold(body: Center(child: Text('Page not found'))),
    );
  }

  /// Logs redirect decisions for debugging purposes
  static void _logRedirectDecision(
    String currentRoute,
    AppState appState,
    Ref ref,
  ) {
    _logger.fine(
      'Redirect decision: route=$currentRoute, '
      'authStatus=${appState.authStatus}, '
      'isLoading=${appState.isLoading}, '
      'serviceStatus=${appState.serviceStatus}, '
      'userId=${appState.userId}',
    );
  }
}

/// Observer class for coordinating navigation state with AppStateManager
class _NavigationStateObserver extends NavigatorObserver {
  final Ref ref;
  final _logger = Logger('NavigationStateObserver');

  _NavigationStateObserver(this.ref);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    // Skip anonymous routes (plain Navigator.push without a GoRouter name)
    // to avoid spurious AppStateManager rebuilds.
    if (_getRoutePath(route) == '/') return;
    _setNavigationLoading(true);
    _updateNavigationState(route);
    _setNavigationLoading(false);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    if (previousRoute == null) {
      return;
    }
    if (_getRoutePath(previousRoute) == '/') {
      return;
    }
    _setNavigationLoading(true);
    _updateNavigationState(previousRoute);
    _setNavigationLoading(false);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    if (newRoute == null) {
      return;
    }
    if (_getRoutePath(newRoute) == '/') {
      return;
    }
    _setNavigationLoading(true);
    _updateNavigationState(newRoute);
    _setNavigationLoading(false);
  }

  /// Sets the navigation loading state in AppStateManager
  void _setNavigationLoading(bool loading) {
    // Defer provider mutation to after the current frame to avoid
    // lifecycle conflicts (build/initState/etc.).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!ref.mounted) return;
      try {
        final stateManager = ref.read(appStateManagerProvider.notifier);
        stateManager.setNavigationLoading(loading);
      } catch (e) {
        _logger.warning('Error setting navigation loading state: $e');
      }
    });
  }

  /// Updates the AppStateManager with the current navigation state.
  /// Caller has already verified routePath != '/' before calling this.
  void _updateNavigationState(Route<dynamic> route) {
    final routePath = _getRoutePath(route);
    final tabIndex = RouteConstants.getTabIndex(routePath);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!ref.mounted) return;
      try {
        final stateManager = ref.read(appStateManagerProvider.notifier);

        // Update current route in AppStateManager
        stateManager.updateRoute(routePath);

        // Update navigation index if this is a tab route
        if (tabIndex >= 0 && tabIndex <= 3) {
          stateManager.navigateToTab(tabIndex);
        }

        _logger.fine(
          'Updated navigation state: '
          'route=$routePath, index=$tabIndex',
        );
      } catch (e) {
        _logger.warning('Error updating navigation state: $e');
      }
    });
  }

  /// Extracts the route path from a route object
  String _getRoutePath(Route<dynamic> route) {
    if (route.settings.name != null) {
      // Convert route name to path if it's a known route name
      switch (route.settings.name) {
        case 'splash':
          return RouteConstants.splash;
        case 'login':
          return RouteConstants.login;
        case 'onboarding':
          // Legacy — onboarding removed, redirect to avatar
          return RouteConstants.avatar;
        case 'swipe_tabs':
          // For the consolidated swipe tabs route, extract the tab parameter
          // from the route name or arguments if available
          final routeName = route.settings.name ?? '';
          if (routeName.contains('swipe_tabs')) {
            // Try to extract tab from route arguments or use default
            return route.settings.arguments?.toString() ??
                RouteConstants.avatar;
          }
          return RouteConstants.avatar;
        case 'home':
          return RouteConstants.home;
        case 'avatar':
          return RouteConstants.avatar;
        case 'tools':
          return RouteConstants.tools;
        case 'world':
          return RouteConstants.avatar;
        case 'program_editor':
          return RouteConstants.programEditor;
        default:
          return route.settings.name ?? '/';
      }
    }

    // Fallback to extracting from route arguments or default
    return route.settings.arguments?.toString() ?? '/';
  }
}

/// Loads a program from the catalog and opens the guided program editor.
class _ProgramEditorLoader extends ConsumerWidget {
  final String programId;

  const _ProgramEditorLoader({required this.programId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final programsState = ref.watch(programsNotifierProvider);
    var program = programsState.programsById[programId];

    // Not loaded yet: the MiniApps page loads apps a page at a time.
    if (program == null) {
      final fetched = ref.watch(programFetchByIdProvider(programId));
      if (fetched.isLoading) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      program = fetched.value;
    }

    if (program == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Program Not Found')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text('Program with ID "$programId" not found'),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Go Back'),
              ),
            ],
          ),
        ),
      );
    }

    return GuidedProgramEditor(program: program);
  }
}
