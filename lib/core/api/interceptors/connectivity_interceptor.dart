import 'package:dio/dio.dart';
import 'package:noa/core/api/api_constants.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/services/connectivity_monitoring_service.dart';

/// Rejects requests immediately when the OS reports no network link.
///
/// Public auth paths are never blocked. Successful responses call
/// [ConnectivityMonitoringService.noteSuccessfulNetworkIo] to clear false offline.
class ConnectivityInterceptor extends Interceptor {
  final ConnectivityMonitoringService _connectivityService;

  ConnectivityInterceptor({
    required ConnectivityMonitoringService connectivityService,
  }) : _connectivityService = connectivityService;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final path = options.path;
    final isPublicAuth = ApiConstants.publicEndpoints.any(
      (ep) => path.contains(ep),
    );
    if (isPublicAuth) {
      handler.next(options);
      return;
    }

    if (_connectivityService.shouldBlockOutboundRequests) {
      handler.reject(
        DioException(
          requestOptions: options,
          error: ApiException.network(
            'No internet connection — request blocked',
          ),
          type: DioExceptionType.connectionError,
        ),
      );
      return;
    }

    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    _connectivityService.noteSuccessfulNetworkIo();
    handler.next(response);
  }
}
