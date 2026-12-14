import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'connectivity_monitoring_service.freezed.dart';
part 'connectivity_monitoring_service.g.dart';

final _log = Logger('ConnectivityMonitoringService');

enum NetworkType { none, wifi, mobile, ethernet, vpn, other }

enum ConnectivityQuality { online, offline }

/// Snapshot from [connectivity_plus] only — no backend health probes.
@freezed
sealed class ConnectivityState with _$ConnectivityState {
  const factory ConnectivityState({
    @Default(false) bool isConnected,
    @Default(NetworkType.none) NetworkType networkType,
    @Default(ConnectivityQuality.offline) ConnectivityQuality quality,
    @Default([]) List<ConnectivityResult> connectivityResults,
    @Default(0) int connectionLostCount,
    DateTime? lastConnectedAt,
    DateTime? lastDisconnectedAt,
    String? lastError,
  }) = _ConnectivityState;

  const ConnectivityState._();
}

extension ConnectivityStateX on ConnectivityState {
  String get statusDescription {
    if (!this.isConnected) {
      return 'Offline';
    }
    return networkType.name.toUpperCase();
  }
}

/// Listens to OS network changes (wifi / cellular / none).
///
/// Use for fast-fail REST, offline queue drain, LiveKit reconnect, and toasts.
/// API success/failure is handled by Dio — not probed here.
class ConnectivityMonitoringService {
  static const Duration _verifyInterval = Duration(seconds: 60);

  ConnectivityState _state = const ConnectivityState();
  ConnectivityState get state => _state;

  /// True after the first OS connectivity snapshot (avoids blocking API calls
  /// while [checkConnectivity] is still in flight on cold start).
  bool _hasLinkSnapshot = false;
  bool get hasLinkSnapshot => _hasLinkSnapshot;

  /// Only reject outbound HTTP once we know the device is offline.
  bool get shouldBlockOutboundRequests =>
      _hasLinkSnapshot && !_state.isConnected;

  /// Mark online when HTTP succeeds while OS still reports offline.
  void noteSuccessfulNetworkIo() {
    if (_state.isConnected) {
      return;
    }
    _hasLinkSnapshot = true;
    _log.info('Successful network I/O while marked offline — marking online');
    _updateState(
      _state.copyWith(
        isConnected: true,
        networkType: _state.networkType == NetworkType.none
            ? NetworkType.other
            : _state.networkType,
        quality: ConnectivityQuality.online,
        lastConnectedAt: DateTime.now(),
        lastError: null,
      ),
    );
  }

  final Completer<void> _initCompleter = Completer<void>();

  /// Completes after the first [initialize] pass (success or failure).
  Future<void> get whenInitialized => _initCompleter.future;

  final _stateController = StreamController<ConnectivityState>.broadcast();
  Stream<ConnectivityState> get stateStream => _stateController.stream;

  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  Timer? _verifyTimer;

  Future<void> initialize() async {
    _log.info('Initializing (OS connectivity only)');
    try {
      _connectivitySub = Connectivity().onConnectivityChanged.listen(
        _onConnectivityChanged,
      );

      final initial = await Connectivity().checkConnectivity();
      _applyResults(initial);

      _verifyTimer = Timer.periodic(
        _verifyInterval,
        (_) => _verifyConnectivity(),
      );

      _log.info('Initialized: connected=${_state.isConnected}');
    } catch (e) {
      _log.severe('Initialization error: $e');
      _updateState(_state.copyWith(lastError: e.toString()));
    } finally {
      if (!_initCompleter.isCompleted) {
        _initCompleter.complete();
      }
    }
  }

  void dispose() {
    _connectivitySub?.cancel();
    _verifyTimer?.cancel();
    _stateController.close();
    _log.info('Disposed');
  }

  Future<void> forceCheck() async {
    try {
      final results = await Connectivity().checkConnectivity();
      _applyResults(results);
    } catch (e) {
      _log.warning('Force check error: $e');
      _updateState(_state.copyWith(lastError: e.toString()));
    }
  }

  void resetStatistics() {
    _updateState(_state.copyWith(connectionLostCount: 0, lastError: null));
  }

  Map<String, dynamic> getDetailedInfo() => {
    'isConnected': _state.isConnected,
    'networkType': _state.networkType.name,
    'quality': _state.quality.name,
    'connectionLostCount': _state.connectionLostCount,
    'lastConnectedAt': _state.lastConnectedAt?.toIso8601String(),
    'lastDisconnectedAt': _state.lastDisconnectedAt?.toIso8601String(),
    'lastError': _state.lastError,
    'statusDescription': _state.statusDescription,
  };

  void _updateState(ConnectivityState next) {
    _state = next;
    // initialize() awaits an OS plugin call — dispose can win that race
    // (provider teardown), and adding to a closed controller throws.
    if (_stateController.isClosed) {
      return;
    }
    _stateController.add(next);
  }

  void _onConnectivityChanged(List<ConnectivityResult> results) {
    _log.fine('OS connectivity: $results');
    _applyResults(results);
  }

  void _applyResults(List<ConnectivityResult> results) {
    _hasLinkSnapshot = true;
    final wasConnected = _state.isConnected;
    final isConnected = results.any((r) => r != ConnectivityResult.none);
    final networkType = _resolveNetworkType(results);
    final now = DateTime.now();

    if (!wasConnected && isConnected) {
      _updateState(
        _state.copyWith(
          isConnected: true,
          networkType: networkType,
          connectivityResults: results,
          lastConnectedAt: now,
          lastError: null,
          quality: ConnectivityQuality.online,
        ),
      );
      return;
    }

    if (wasConnected && !isConnected) {
      _updateState(
        _state.copyWith(
          isConnected: false,
          networkType: networkType,
          connectivityResults: results,
          lastDisconnectedAt: now,
          connectionLostCount: _state.connectionLostCount + 1,
          quality: ConnectivityQuality.offline,
        ),
      );
      return;
    }

    _updateState(
      _state.copyWith(
        isConnected: isConnected,
        networkType: networkType,
        connectivityResults: results,
        quality: isConnected
            ? ConnectivityQuality.online
            : ConnectivityQuality.offline,
        lastError: null,
      ),
    );
  }

  NetworkType _resolveNetworkType(List<ConnectivityResult> results) {
    if (results.contains(ConnectivityResult.ethernet)) {
      return NetworkType.ethernet;
    }
    if (results.contains(ConnectivityResult.wifi)) {
      return NetworkType.wifi;
    }
    if (results.contains(ConnectivityResult.mobile)) {
      return NetworkType.mobile;
    }
    if (results.contains(ConnectivityResult.vpn)) {
      return NetworkType.vpn;
    }
    if (results.contains(ConnectivityResult.other)) {
      return NetworkType.other;
    }
    return NetworkType.none;
  }

  Future<void> _verifyConnectivity() async {
    if (!_state.isConnected) {
      return;
    }
    try {
      final results = await Connectivity().checkConnectivity();
      final stillConnected = results.any((r) => r != ConnectivityResult.none);
      if (!stillConnected) {
        _log.warning('Verify timer: link lost');
        _applyResults(results);
      }
    } catch (e) {
      _log.fine('Verify timer error: $e');
    }
  }
}

@Riverpod(keepAlive: true)
ConnectivityMonitoringService connectivityMonitoringService(Ref ref) {
  final service = ConnectivityMonitoringService();
  service.initialize();
  ref.onDispose(service.dispose);
  return service;
}

@riverpod
Stream<ConnectivityState> connectivityState(Ref ref) =>
    ref.watch(connectivityMonitoringServiceProvider).stateStream;

@riverpod
bool isConnected(Ref ref) => ref
    .watch(connectivityStateProvider)
    .when(
      data: (s) => s.isConnected,
      // Optimistic until the first OS snapshot — avoids false-offline on splash.
      loading: () => true,
      error: (_, _) => true,
    );

@riverpod
bool canReachApi(Ref ref) => ref.watch(isConnectedProvider);
