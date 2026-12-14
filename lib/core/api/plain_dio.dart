import 'package:dio/dio.dart';

/// Shared Dio for requests that must not go through the Noa API pipeline:
/// third-party hosts, signed media URLs and user-configured mini-app
/// endpoints.
///
/// It has no base URL and none of the `ApiClient` interceptors (no JWT, no
/// retry, no error mapping), so nothing of ours is attached to a foreign
/// host. Callers pass their own timeouts, response type and status check per
/// request. One instance keeps the connection pool, so repeat calls to the
/// same host reuse the TCP and TLS session instead of a new client per call.
/// Never close it.
final Dio plainDio = Dio();
