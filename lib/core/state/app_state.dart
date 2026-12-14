import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:noa/services/noa_api.dart';

part 'app_state.freezed.dart';

/// Authentication status enum representing the current auth state of the user
enum AppAuthStatus {
  /// User is not authenticated and needs to log in or register
  unauthenticated,

  /// User is in the login process
  login,

  /// User is in the registration process
  register,

  /// User has authenticated but needs to complete onboarding
  onboarding,

  /// User is fully authenticated and has access to the app
  authenticated,
}

/// Bluetooth connection status enum representing the current Bluetooth state
enum AppBluetoothStatus {
  /// No active Bluetooth connection
  disconnected,

  /// Currently scanning for available devices
  scanning,

  /// Attempting to connect to a device
  connecting,

  /// Successfully connected to a device
  connected,

  /// Currently uploading data to connected device
  uploading,

  /// Currently updating device firmware
  firmwareUpdating,

  /// Bluetooth error has occurred
  error,
}

/// Service initialization status enum representing app-wide service states
enum AppServiceStatus {
  /// Service has not been initialized yet
  notInitialized,

  /// Service is currently initializing
  initializing,

  /// Service is ready and operational
  ready,

  /// Service has encountered an error
  error,
}

/// Service initialization strategy based on user state analysis
enum ServiceInitializationStrategy {
  /// Initialize all services (fully set up user with permissions)
  fullInitialization,

  /// Initialize only Bluetooth and restoration services (previously paired user)
  bluetoothOnly,

  /// Initialize Bluetooth and conditional services (authenticated user without device)
  authenticatedUser,

  /// Initialize minimal services only (new user or unauthenticated)
  minimalInitialization,
}

/// Startup analysis result containing comprehensive user state analysis
@freezed
sealed class StartupAnalysisResult with _$StartupAnalysisResult {
  const factory StartupAnalysisResult({
    required bool isAuthenticated,
    required bool hasPairedDevice,
    required bool hasAcceptedTerms,
    required bool hasPermissions,
    required bool hasSavedDeviceState,
    required ServiceInitializationStrategy strategy,
    required String analysisReason,
    @Default(<String>[]) List<String> missingPermissions,
    @Default(<String, dynamic>{}) Map<String, dynamic> platformSpecificData,
  }) = _StartupAnalysisResult;
}

/// Configuration for startup initialization process
@freezed
sealed class StartupConfig with _$StartupConfig {
  const factory StartupConfig({
    @Default(false) bool initializeBluetooth,
    @Default(false) bool initializeLocation,
    @Default(false) bool initializeForegroundService,
    @Default(false) bool initializeRestoration,
    @Default(false) bool hasAuthenticatedUser,
    @Default(false) bool hasPairedDevice,
    @Default(false) bool hasAcceptedTerms,
    @Default(false) bool hasPermissions,
    @Default(false) bool hasSavedDeviceState,
    @Default("") String reason, // Debug info for why services are initialized
    @Default(ServiceInitializationStrategy.minimalInitialization)
    ServiceInitializationStrategy strategy,
  }) = _StartupConfig;
}

/// Startup state tracking the initialization process
@freezed
sealed class StartupState with _$StartupState {
  const factory StartupState({
    @Default(StartupConfig()) StartupConfig config,
    @Default(false) bool isAnalyzing,
    @Default(false) bool servicesReady,
    @Default([]) List<String> initializedServices,
    @Default([]) List<String> deferredServices,
    @Default([]) List<String> failedServices,
    @Default(null) String? error,
    @Default(<String, String>{}) Map<String, String> serviceErrors,
  }) = _StartupState;
}

/// Comprehensive app state model that serves as the single source of truth
/// for all global application state including authentication, navigation,
/// Bluetooth, services, overlays, configuration, and system state.
@freezed
sealed class AppState with _$AppState {
  const factory AppState({
    // Authentication Properties
    /// Current authentication status of the user
    @Default(AppAuthStatus.unauthenticated) AppAuthStatus authStatus,

    /// Unique identifier for the authenticated user
    String? userId,

    /// Merged user data from the Django API profile
    NoaUser? currentUser,

    /// Whether the user has accepted terms and conditions
    @Default(false) bool hasAcceptedTerms,

    /// Whether authentication operations are currently loading
    @Default(false) bool isAuthLoading,

    /// Current authentication-related error message
    String? authError,

    // Onboarding Properties
    /// Current onboarding page index (0-3: welcome, terms, tutorial, permissions)
    @Default(0) int currentOnboardingPage,

    /// Map of granted permissions (key: permission name, value: granted status)
    @Default(<String, bool>{}) Map<String, bool> grantedPermissions,

    /// Whether onboarding operations are currently loading
    @Default(false) bool isOnboardingLoading,

    // Navigation Properties
    /// Current bottom navigation index
    @Default(0) int navigationIndex,

    /// Current route path
    @Default('/') String currentRoute,

    /// Whether a navigation operation is in progress
    @Default(false) bool isNavigating,

    // Bluetooth Properties
    /// Current Bluetooth connection status
    @Default(AppBluetoothStatus.disconnected)
    AppBluetoothStatus bluetoothStatus,

    /// Name of the currently connected Bluetooth device
    String? connectedDeviceName,

    /// Whether Bluetooth is available on this device
    @Default(false) bool isBluetoothAvailable,

    /// Current upload progress (0.0 to 1.0)
    @Default(0.0) double uploadProgress,

    // Services Properties
    /// Overall initialization status of app services
    @Default(AppServiceStatus.notInitialized) AppServiceStatus serviceStatus,

    /// List of services that have been successfully initialized
    @Default(<String>[]) List<String> initializedServices,

    /// List of services that are pending initialization
    @Default(<String>[]) List<String> pendingServices,

    // Configuration Properties
    /// Whether notifications are enabled
    @Default(true) bool notificationsEnabled,

    /// Whether friends can see your live location (default on).
    /// Location uploads continue either way; backend enforces visibility.
    @Default(true) bool locationEnabled,

    /// Game features on / off (profile `gameMode`).
    @Default(true) bool gameMode,

    /// Current language code (e.g., 'en', 'es')
    @Default('en') String languageCode,

    // System Properties
    /// Whether the device has an active network connection
    @Default(true) bool hasNetworkConnection,

    /// Whether the app is currently in the foreground
    @Default(true) bool isForeground,

    /// Whether the app is running in debug mode
    @Default(false) bool isInDebugMode,

    // Error Handling Properties
    /// Global application error message
    String? globalError,

    /// Field-specific validation errors (key: field name, value: error message)
    @Default(<String, String>{}) Map<String, String> fieldErrors,

    // Startup Properties
    /// Current startup configuration
    @Default(StartupConfig()) StartupConfig startupConfig,

    /// Whether startup analysis is currently in progress
    @Default(false) bool isStartupAnalyzing,

    /// Whether startup services are ready
    @Default(false) bool startupServicesReady,

    /// List of startup services that have been initialized
    @Default(<String>[]) List<String> startupInitializedServices,

    /// List of startup services that were deferred
    @Default(<String>[]) List<String> startupDeferredServices,

    /// List of startup services that failed to initialize
    @Default(<String>[]) List<String> startupFailedServices,

    /// Startup-related error messages
    @Default(<String, String>{}) Map<String, String> startupServiceErrors,

    /// Whether the app has completed its startup sequence
    @Default(false) bool hasCompletedStartup,

    /// Whether remote user preferences are currently loading
    @Default(false) bool isLoadingRemotePrefs,

    /// Whether remote user preferences have been successfully loaded
    @Default(false) bool remotePrefsLoaded,

    /// Startup progress percentage (0.0 to 1.0)
    @Default(0.0) double startupProgress,
  }) = _AppState;

  const AppState._();

  // Convenience Getters

  /// Returns true when the user has a valid session (JWT) and may use the main app.
  ///
  /// Includes [AppAuthStatus.onboarding] so shell chrome (header, chat input, FCM)
  /// matches router behavior, which treats onboarding like authenticated routes.
  bool get isLoggedIn =>
      authStatus == AppAuthStatus.authenticated ||
      authStatus == AppAuthStatus.onboarding;

  /// Returns true if the user needs to authenticate (login/register)
  bool get needsAuth => authStatus == AppAuthStatus.unauthenticated;

  /// Returns true if Bluetooth is connected to a device
  bool get isBluetoothConnected =>
      bluetoothStatus == AppBluetoothStatus.connected;

  /// Returns true if all services are ready
  bool get isReady => serviceStatus == AppServiceStatus.ready;

  /// Returns true if there are any active errors (auth or global)
  bool get hasError => authError != null || globalError != null;

  /// Returns true if there are any field validation errors
  bool get hasFieldErrors => fieldErrors.isNotEmpty;

  /// Returns true if the app is currently performing any loading operations
  bool get isLoading =>
      isAuthLoading ||
      serviceStatus == AppServiceStatus.initializing ||
      isStartupAnalyzing;

  /// Returns true if Bluetooth is in an active state (scanning, connecting, uploading, firmware updating)
  bool get isBluetoothActive => [
    AppBluetoothStatus.scanning,
    AppBluetoothStatus.connecting,
    AppBluetoothStatus.uploading,
    AppBluetoothStatus.firmwareUpdating,
  ].contains(bluetoothStatus);

  /// Returns true if the app is in an authentication flow
  bool get isInAuthFlow =>
      [AppAuthStatus.login, AppAuthStatus.register].contains(authStatus);

  /// Checks if a specific service is initialized
  bool isServiceInitialized(String serviceName) {
    return initializedServices.contains(serviceName);
  }

  /// Gets the first available error message (auth error takes priority)
  String? get firstError => authError ?? globalError;

  // Startup Convenience Getters

  /// Returns true if startup analysis is in progress
  bool get isStartupInProgress => isStartupAnalyzing;

  /// Returns true if startup has been completed successfully
  bool get isStartupComplete => hasCompletedStartup && startupServicesReady;

  /// Returns true if there are any startup errors
  bool get hasStartupErrors =>
      startupServiceErrors.isNotEmpty || startupFailedServices.isNotEmpty;

  /// Returns true if a specific startup service is initialized
  bool isStartupServiceInitialized(String serviceName) {
    return startupInitializedServices.contains(serviceName);
  }

  /// Returns true if a specific startup service was deferred
  bool isStartupServiceDeferred(String serviceName) {
    return startupDeferredServices.contains(serviceName);
  }

  /// Returns true if a specific startup service failed
  bool isStartupServiceFailed(String serviceName) {
    return startupFailedServices.contains(serviceName);
  }

  /// Gets the error for a specific startup service
  String? getStartupServiceError(String serviceName) {
    return startupServiceErrors[serviceName];
  }

  /// Returns true if the app needs startup analysis (first time startup)
  bool get needsStartupAnalysis => !hasCompletedStartup && !isStartupAnalyzing;

  /// Returns the onboarding progress (0.0 to 1.0)
  /// Now simplified to just check hasAcceptedTerms (permissions checked at runtime)
  double get onboardingProgress => hasAcceptedTerms ? 1.0 : 0.0;

  /// Returns true if user can complete onboarding
  /// Permissions are checked at runtime elsewhere, not stored in state
  bool get canCompleteOnboarding => hasAcceptedTerms;

  /// Returns a summary of the current app state for debugging
  String get debugSummary {
    return 'AppState('
        'auth: $authStatus, '
        'bt: $bluetoothStatus, '
        'services: $serviceStatus, '
        'loading: $isLoading, '
        'error: $hasError, '
        'startup: ${isStartupComplete ? "complete" : (isStartupAnalyzing ? "analyzing" : "pending")}'
        ')';
  }
}
