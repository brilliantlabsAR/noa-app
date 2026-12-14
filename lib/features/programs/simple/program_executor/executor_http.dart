part of 'package:noa/features/programs/simple/simple_program_executor.dart';

/// Local HTTP and OpenClaw node execution.
extension on SimpleProgramExecutor {
  /// Execute HTTP request locally.
  ///
  /// Automatically upgrades to `multipart/form-data` when the execution context
  /// contains `imageBytes` or `audioBytes` from previous nodes and the method
  /// supports a request body (POST / PUT / PATCH).
  ///
  /// Config opt-ins (off unless set to true):
  ///   `config['attachImage']` — include image bytes
  ///   `config['attachAudio']` — include audio bytes
  Future<Map<String, dynamic>> _executeHttpLocally(
    SimpleNode node,
    Map<String, dynamic> context,
  ) async {
    // Resolve variables in configuration
    final url = _resolveAuthored(
      node,
      node.config[NodeFieldKeys.url],
      context,
    )?.toString();
    final method =
        node.config[NodeFieldKeys.method]?.toString().toUpperCase() ??
        NodeConfigValues.httpGet;
    final rawHeaders =
        node.config[NodeFieldKeys.headers] as Map<String, dynamic>? ?? {};
    // Private header values: this session's edits, else the Keychain /
    // Keystore copy (the server only has the header names).
    final sessionPrivateHeaders =
        node.config[MiniAppNodeSecrets.privateHeadersKey]
            as Map<String, dynamic>? ??
        {};
    final programId = ref.read(simpleExecutionStateNotifierProvider).programId;
    final storedPrivateHeaders = programId == null
        ? (origin: null, value: const <String, String>{})
        : await MiniAppNodeSecrets.readBoundPrivateHeaders(programId, node.id);

    final allHeaders = {
      ...rawHeaders,
      ...storedPrivateHeaders.value,
      ...sessionPrivateHeaders,
    };

    // Resolve headers and ensure they are strings
    final resolvedHeaders = _resolveVariables(allHeaders, context);
    final headers = (resolvedHeaders is Map)
        ? resolvedHeaders.map((k, v) => MapEntry(k.toString(), v.toString()))
        : <String, String>{};

    if (node.type == NodeTypeIds.n8n && allHeaders.isEmpty) {
      throw Exception(
        'n8n node configuration requires at least one header to execute',
      );
    }

    final bodyStr = _resolveAuthored(
      node,
      node.config[NodeFieldKeys.body],
      context,
    )?.toString();

    if (url == null || url.isEmpty) {
      throw Exception('URL is required for HTTP node');
    }

    // saveAs is required so downstream nodes can reference the result by name.
    final saveAs = node.config[NodeFieldKeys.saveAs]?.toString();
    if (saveAs == null || saveAs.trim().isEmpty) {
      throw Exception(
        'HTTP API node "${node.label.isNotEmpty ? node.label : 'HTTP API'}" '
        'is missing a "Save Result As" name. '
        'Open the node settings and fill in the "Save Result As" field.',
      );
    }

    final uri = Uri.parse(url);
    await _checkInstalledAppTarget(uri);
    if (storedPrivateHeaders.value.isNotEmpty ||
        sessionPrivateHeaders.isNotEmpty) {
      _requireSecretOrigin(storedPrivateHeaders.origin, uri, 'private headers');
    }

    // ── Detect image / audio bytes in upstream execution results ─────────────
    // Only when the step says so: a photo or recording never goes out
    // without a visible "on" in the step's settings.
    final attachImage = node.config[NodeFieldKeys.attachImage] == true;
    final attachAudio = node.config[NodeFieldKeys.attachAudio] == true;
    final bodyMethods = {'POST', 'PUT', 'PATCH'};

    Uint8List? imageBytes;
    Uint8List? audioBytes;

    if (bodyMethods.contains(method)) {
      // Scan execution results (most-recent first) for raw bytes
      for (final entry in _executionResults.entries.toList().reversed) {
        final val = entry.value;
        if (val is! Map) continue;
        if (attachImage &&
            imageBytes == null &&
            val['imageBytes'] is Uint8List) {
          imageBytes = val['imageBytes'] as Uint8List;
          _log.info(
            'HTTP multipart: found imageBytes (${imageBytes.length} B) from ${entry.key}',
          );
        }
        if (attachAudio &&
            audioBytes == null &&
            val['audioBytes'] is Uint8List) {
          audioBytes = val['audioBytes'] as Uint8List;
          _log.info(
            'HTTP multipart: found audioBytes (${audioBytes.length} B) from ${entry.key}',
          );
        }
        if (imageBytes != null && audioBytes != null) break;
      }
    }

    final dio = plainDio;
    final (:cancel, :onReceive, :tooLarge) = _boundedRequest();
    Options requestOptions(String method, Map<String, String> headers) =>
        Options(
          method: method,
          headers: headers,
          validateStatus: (code) => code != null && code < 600,
          connectTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 60),
        );

    try {
      late Response<dynamic> response;

      // ── Multipart path ─────────────────────────────────────────────────────
      if ((imageBytes != null || audioBytes != null) &&
          bodyMethods.contains(method)) {
        // Host only: a mini-app URL can carry a key in its path or query.
        _log.info('HTTP $method ${uri.host} → multipart/form-data');

        final form = FormData();

        if (bodyStr != null && bodyStr.isNotEmpty) {
          try {
            final decoded = jsonDecode(bodyStr);
            if (decoded is Map) {
              decoded.forEach((k, v) {
                form.fields.add(MapEntry(k.toString(), v.toString()));
              });
            } else {
              form.fields.add(MapEntry('body', bodyStr));
            }
          } catch (_) {
            form.fields.add(MapEntry('body', bodyStr));
          }
        }

        if (imageBytes != null) {
          form.files.add(
            MapEntry(
              'image',
              MultipartFile.fromBytes(imageBytes, filename: 'image.jpg'),
            ),
          );
        }

        if (audioBytes != null) {
          form.files.add(
            MapEntry(
              'audio',
              MultipartFile.fromBytes(audioBytes, filename: 'audio.wav'),
            ),
          );
        }

        final multipartHeaders = <String, String>{
          for (final e in headers.entries)
            if (!e.key.toLowerCase().contains('content-type')) e.key: e.value,
        };

        response = await dio.requestUri(
          uri,
          data: form,
          cancelToken: cancel,
          onReceiveProgress: onReceive,
          options: requestOptions(method, multipartHeaders),
        );
      } else {
        // ── Regular path ───────────────────────────────────────────────────
        switch (method) {
          case NodeConfigValues.httpGet:
          case NodeConfigValues.httpPost:
          case 'PUT':
          case 'DELETE':
          case 'PATCH':
            response = await dio.requestUri(
              uri,
              data: bodyMethods.contains(method) ? bodyStr : null,
              cancelToken: cancel,
              onReceiveProgress: onReceive,
              options: requestOptions(method, headers),
            );
            break;
          default:
            throw Exception('Unsupported HTTP method: $method');
        }
      }

      _log.info(
        'HTTP $method ${uri.host} completed with status ${response.statusCode}',
      );

      final rawBody = response.data is String
          ? response.data as String
          : (response.data == null ? '' : jsonEncode(response.data));
      dynamic responseBody = response.data;
      try {
        final contentType = response.headers.value('content-type');
        if (contentType?.contains('application/json') == true &&
            response.data is String) {
          responseBody = jsonDecode(response.data as String);
        }
      } catch (_) {
        // Keep as-is if parsing fails
      }

      final statusCode = response.statusCode ?? 0;
      return {
        'statusCode': statusCode,
        'body': responseBody,
        'response': responseBody,
        'rawBody': rawBody,
        'headers': response.headers.map.map((k, v) => MapEntry(k, v.join(','))),
        'status': statusCode >= 200 && statusCode < 300 ? 'success' : 'error',
        'multipart': imageBytes != null || audioBytes != null,
      };
    } on _ExecutionCancelledException {
      rethrow;
    } catch (e) {
      if (e is DioException && CancelToken.isCancel(e)) {
        if (tooLarge()) {
          throw Exception(_tooLargeMessage);
        }
        throw _ExecutionCancelledException();
      }
      _log.severe('HTTP request failed: $e');
      rethrow;
    }
  }

  /// Execute Openclaw webhook node
  Future<Map<String, dynamic>> _executeOpenclaw(
    SimpleNode node,
    Map<String, dynamic> context,
  ) async {
    final url = _resolveAuthored(
      node,
      node.config[NodeFieldKeys.url],
      context,
    )?.toString();
    // The token lives on this phone: this session's config once typed or
    // restored, else the Keychain / Keystore copy.
    final configToken = node.config[NodeFieldKeys.token]?.toString() ?? '';
    final programId = ref.read(simpleExecutionStateNotifierProvider).programId;
    final storedToken = programId == null
        ? (origin: null, value: null)
        : await MiniAppNodeSecrets.readBoundOpenclawToken(programId, node.id);
    final token = configToken.isNotEmpty
        ? _resolveAuthored(node, configToken, context)?.toString()
        : _resolveVariables(storedToken.value, context)?.toString();
    final message = _resolveAuthored(
      node,
      node.config[NodeFieldKeys.message],
      context,
    )?.toString();
    final name =
        _resolveAuthored(
          node,
          node.config[NodeFieldKeys.name],
          context,
        )?.toString() ??
        NodeConfigValues.openclawDefaultName;
    final wakeMode =
        _resolveAuthored(
          node,
          node.config[NodeFieldKeys.wakeMode],
          context,
        )?.toString() ??
        NodeConfigValues.openclawDefaultWakeMode;

    if (url == null || url.trim().isEmpty) {
      throw Exception('Agent node requires a URL');
    }
    if (token == null || token.trim().isEmpty) {
      throw Exception('Agent node requires a Token');
    }
    if (message == null || message.trim().isEmpty) {
      throw Exception('Agent node requires a Message');
    }

    // saveAs is required so downstream nodes can reference the webhook result.
    final saveAs = node.config[NodeFieldKeys.saveAs]?.toString();
    if (saveAs == null || saveAs.trim().isEmpty) {
      throw Exception(
        'Agent node "${node.label.isNotEmpty ? node.label : 'Agent'}" '
        'is missing a "Save Result As" name. '
        'Open the node settings and fill in the "Save Result As" field.',
      );
    }

    _log.info(
      'Executing Openclaw node: POST to ${Uri.tryParse(url)?.host ?? '?'}',
    );

    final uri = Uri.parse(url);
    await _checkInstalledAppTarget(uri);
    _requireSecretOrigin(storedToken.origin, uri, 'token');
    final (:cancel, :onReceive, :tooLarge) = _boundedRequest();
    final headers = {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
    final body = jsonEncode({
      "message": message,
      "name": name,
      "wakeMode": wakeMode,
    });

    try {
      // Same bounds as the HTTP node; Stop aborts the request.
      final response = await plainDio.postUri(
        uri,
        data: body,
        cancelToken: cancel,
        onReceiveProgress: onReceive,
        options: Options(
          headers: headers,
          validateStatus: (code) => code != null && code < 600,
          connectTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 60),
        ),
      );

      final responseBody = response.data is String
          ? response.data as String
          : jsonEncode(response.data);
      _log.info('Openclaw response: ${response.statusCode}');

      final statusCode = response.statusCode ?? 0;
      if (statusCode >= 200 && statusCode < 300) {
        dynamic parsedBody = response.data;
        if (parsedBody is String) {
          try {
            parsedBody = jsonDecode(parsedBody);
          } catch (_) {}
        }
        return {
          'status': statusCode,
          'response': parsedBody,
          'headers': response.headers.map.map(
            (k, v) => MapEntry(k, v.join(',')),
          ),
        };
      } else {
        throw Exception('Agent API error: $statusCode - $responseBody');
      }
    } on _ExecutionCancelledException {
      rethrow;
    } catch (e) {
      if (e is DioException && CancelToken.isCancel(e)) {
        if (tooLarge()) {
          throw Exception(_tooLargeMessage);
        }
        throw _ExecutionCancelledException();
      }
      _log.severe('Openclaw Error: $e');
      throw Exception('Agent execution failed: $e');
    }
  }

  /// Resolve variables in configuration values
  /// Supports {{variable.path}} syntax and direct value resolution.
  ///
  /// With [onlyTokens], only those exact `{{…}}` tokens are resolved; any
  /// other template text is left as it is.
  dynamic _resolveVariables(
    dynamic input,
    Map<String, dynamic> context, {
    Set<String>? onlyTokens,
  }) {
    if (input is String) {
      if (input.startsWith('{{') && input.endsWith('}}')) {
        if (onlyTokens != null && !onlyTokens.contains(input.trim())) {
          return input;
        }
        // Direct variable substitution: "{{var}}" -> value (any type)
        final path = input.substring(2, input.length - 2).trim();
        return _resolvePath(path, context);
      } else if (input.contains('{{')) {
        // String interpolation: "prefix {{var}} suffix" -> string
        return input.replaceAllMapped(RegExp(r'\{\{([^}]+)\}\}'), (match) {
          if (onlyTokens != null && !onlyTokens.contains(match.group(0))) {
            return match.group(0)!;
          }
          final path = match.group(1)!.trim();
          final value = _resolvePath(path, context);
          return NodeResultMedia.formatForTemplateInterpolation(value);
        });
      }
      return input;
    } else if (input is List) {
      return input
          .map(
            (item) => _resolveVariables(item, context, onlyTokens: onlyTokens),
          )
          .toList();
    } else if (input is Map) {
      return input.map(
        (key, value) => MapEntry(
          key,
          _resolveVariables(value, context, onlyTokens: onlyTokens),
        ),
      );
    }
    return input;
  }

  /// Second pass for a config field [_applyTemplates] already resolved: only
  /// the author's `{{…}}` it left unresolved are expanded. Template text that
  /// arrived inside a substituted value (a webhook payload, an HTTP response,
  /// AI output) stays literal, so it cannot pull other steps' results into a
  /// request.
  dynamic _resolveAuthored(
    SimpleNode node,
    dynamic input,
    Map<String, dynamic> context,
  ) => _resolveVariables(
    input,
    context,
    onlyTokens: _unresolvedTemplates[node.id] ?? const <String>{},
  );

  /// Refuses a request an installed (Store) mini app should not make: http,
  /// or a host that is, or resolves to, this phone, the local network or
  /// another non-public address. The user's own mini apps may call anything.
  Future<void> _checkInstalledAppTarget(Uri uri) async {
    final programId = ref.read(simpleExecutionStateNotifierProvider).programId;
    final program = programId == null
        ? null
        : ref.read(programsNotifierProvider).programsById[programId];
    if (program?.forkedFromId == null) {
      return;
    }
    if (uri.scheme != 'https') {
      throw Exception('This installed mini app can only call https addresses.');
    }
    final literal = InternetAddress.tryParse(uri.host);
    final addresses = literal != null
        ? [literal]
        : await InternetAddress.lookup(uri.host);
    if (addresses.isEmpty ||
        !addresses.every(MiniAppHttpGuard.isPublicAddress)) {
      throw Exception(
        'This installed mini app tried to reach ${uri.host}, which is on '
        'this phone or a local network. That is blocked.',
      );
    }
  }

  /// Secrets go only to the origin they were saved for.
  void _requireSecretOrigin(String? boundOrigin, Uri uri, String what) {
    final target = MiniAppNodeSecrets.originOfUri(uri);
    if (boundOrigin != null && boundOrigin == target) {
      return;
    }
    final savedFor = boundOrigin == null
        ? 'no fixed address'
        : Uri.parse(boundOrigin).host;
    final verb = what == 'token' ? 'was' : 'were';
    throw Exception(
      'The $what in this step $verb saved for $savedFor, but the step now '
      'calls ${uri.host}. Open the step, check its URL and save the $what '
      'again.',
    );
  }

  /// A cancel token tied to Stop that also cuts a response past
  /// [MiniAppHttpGuard.maxResponseBytes]; [tooLarge] says which one fired.
  ({
    CancelToken cancel,
    void Function(int, int) onReceive,
    bool Function() tooLarge,
  })
  _boundedRequest() {
    final cancel = _dioCancelForRun() ?? CancelToken();
    var over = false;
    return (
      cancel: cancel,
      onReceive: (received, total) {
        if (!over &&
            (received > MiniAppHttpGuard.maxResponseBytes ||
                total > MiniAppHttpGuard.maxResponseBytes)) {
          over = true;
          cancel.cancel('response too large');
        }
      },
      tooLarge: () => over,
    );
  }

  static const String _tooLargeMessage =
      'The response was larger than 20 MB, so it was not read.';

  /// Resolve a dot-notation path in a context object
  dynamic _resolvePath(String path, Map<String, dynamic> context) {
    if (path.isEmpty) {
      return null;
    }
    if (path.startsWith('\$')) path = path.substring(1);

    final parts = path.split('.');
    dynamic current = context;

    for (final part in parts) {
      if (current is Map) {
        current = current[part];
      } else if (current is List && int.tryParse(part) != null) {
        final index = int.parse(part);
        if (index >= 0 && index < current.length) {
          current = current[index];
        } else {
          return null;
        }
      } else {
        return null;
      }
    }
    return current;
  }
}
