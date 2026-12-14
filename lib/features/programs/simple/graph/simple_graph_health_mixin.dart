part of 'package:noa/features/programs/simple/simple_graph_provider.dart';

/// Operation guards, timeouts, failure counts and the health check.
mixin _SimpleGraphHealthMixin on _$SimpleGraphNotifier, _SimpleGraphStateMixin {
  // --- ENHANCED ERROR HANDLING AND SYSTEM HEALTH METHODS ---

  /// Validate provider state for operations
  @override
  bool _validateProviderState(String operation) {
    if (_isDisposed) {
      _log.warning('Operation $operation attempted on disposed provider');
      return false;
    }

    if (!ref.mounted) {
      _log.warning('Operation $operation attempted on unmounted provider');
      return false;
    }

    return true;
  }

  /// Execute an operation with timeout protection
  @override
  Future<T> _executeWithTimeout<T>(
    Future<T> Function() operation,
    Duration timeout,
    String operationName,
  ) async {
    try {
      return await Future.any([
        operation(),
        Future.delayed(timeout).then(
          (_) => throw TimeoutException('$operationName timed out', timeout),
        ),
      ]);
    } catch (e) {
      if (e is TimeoutException) {
        _logError('Operation timeout', e, {
          'operationName': operationName,
          'timeoutSeconds': timeout.inSeconds,
        });
      }
      rethrow;
    }
  }

  /// Increment failure count and handle system health
  @override
  void _incrementFailureCount() {
    _consecutiveFailures++;

    if (_consecutiveFailures >= _maxConsecutiveFailures) {
      _log.severe(
        'Maximum consecutive failures reached: $_consecutiveFailures',
      );
      // Don't automatically disable the provider, but log for monitoring
      _logError('System degraded due to consecutive failures', null, {
        'consecutiveFailures': _consecutiveFailures,
        'maxFailures': _maxConsecutiveFailures,
      });
    }

    _log.warning(
      'Failure count incremented: $_consecutiveFailures/$_maxConsecutiveFailures',
    );
  }

  /// Reset failure count on successful operations
  @override
  void _resetFailureCount() {
    if (_consecutiveFailures > 0) {
      _log.info('Resetting failure count from $_consecutiveFailures to 0');
      _consecutiveFailures = 0;
    }
  }

  /// Log operations with structured context
  void _logOperation(String message, Map<String, dynamic> context) {
    final logEntry = {
      'timestamp': DateTime.now().toIso8601String(),
      'level': 'INFO',
      'message': message,
      'context': context,
      'consecutiveFailures': _consecutiveFailures,
      'isDisposed': _isDisposed,
      'isMounted': ref.mounted,
    };

    // Keep error log size manageable
    if (_errorLog.length > 50) {
      _errorLog.removeAt(0);
    }

    _errorLog.add(jsonEncode(logEntry));
    if (kDebugMode) {
      _log.info('$message | Context: ${jsonEncode(context)}');
    }
  }

  /// Log errors with structured context
  @override
  void _logError(String message, dynamic error, Map<String, dynamic> context) {
    final logEntry = {
      'timestamp': DateTime.now().toIso8601String(),
      'level': 'ERROR',
      'message': message,
      'error': error?.toString(),
      'context': context,
      'consecutiveFailures': _consecutiveFailures,
      'isDisposed': _isDisposed,
      'isMounted': ref.mounted,
    };

    // Keep error log size manageable
    if (_errorLog.length > 50) {
      _errorLog.removeAt(0);
    }

    _errorLog.add(jsonEncode(logEntry));
    if (kDebugMode) {
      _log.severe(
        '$message: ${error?.toString()} | Context: ${jsonEncode(context)}',
      );
    }
  }

  /// Perform system health check
  bool performHealthCheck() {
    _lastHealthCheck = DateTime.now();

    try {
      // Check provider state
      if (!_validateProviderState('health_check')) {
        return false;
      }

      // Check graph state
      final validation = state.validate();
      if (!validation.isValid) {
        _log.warning(
          'Graph validation failed during health check: ${validation.errors}',
        );
        // Don't mark as unhealthy - validation errors might be temporary
      }

      // Check ghost node consistency
      final ghostNodeCount = ghostNodes.length;
      if (ghostNodeCount > 50) {
        _log.warning('Excessive ghost nodes detected: $ghostNodeCount');
      }

      // Check failure rate
      final isHealthy = _consecutiveFailures < _maxConsecutiveFailures;

      _log.info(
        'Health check completed: ${isHealthy ? 'HEALTHY' : 'DEGRADED'} (failures: $_consecutiveFailures/$_maxConsecutiveFailures)',
      );

      return isHealthy;
    } catch (e) {
      _logError('Health check failed', e, {});
      return false;
    }
  }

  /// Get system health summary
  Map<String, dynamic> getHealthSummary() {
    return {
      'isDisposed': _isDisposed,
      'isMounted': ref.mounted,
      'consecutiveFailures': _consecutiveFailures,
      'maxConsecutiveFailures': _maxConsecutiveFailures,
      'isCoordinatedWithQueue': _isCoordinatedWithQueue,
      'graphNodeCount': state.nodes.length,
      'ghostNodeCount': ghostNodes.length,
      'errorLogSize': _errorLog.length,
      'lastHealthCheck': _lastHealthCheck?.toIso8601String(),
      'graphValidation': state.validate().isValid,
    };
  }

  /// Get recent error logs for debugging
  List<String> getRecentErrors([int limit = 10]) {
    return _errorLog.take(limit).toList();
  }
}
