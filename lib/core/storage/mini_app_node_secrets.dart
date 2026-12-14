import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:logging/logging.dart';

final _log = Logger('MiniAppNodeSecrets');

/// A saved secret and the origin (`scheme://host:port`) it was saved for.
typedef BoundSecret<T> = ({String? origin, T value});

/// Mini-app secrets that stay on this phone, in the iOS Keychain / Android
/// Keystore: the values of an HTTP / n8n node's *private* headers (API keys,
/// bearer tokens) and the OpenClaw node's bearer token. The server gets the
/// rest of the node and refuses nodes that carry either.
///
/// Each secret is saved with the origin of the step's URL at the time
/// ([originOf]); the executor sends it only to that origin, so a template or
/// a changed URL cannot redirect it to another host.
///
/// In the editor session the values also sit in the node config
/// ([privateHeadersKey], [openclawTokenKey]); [stripConfig] / [stripNodeMap]
/// remove them from anything sent to the server (node create/update, version
/// publish) or loaded from it.
class MiniAppNodeSecrets {
  MiniAppNodeSecrets._();

  /// Node config key holding `{headerName: value}` for private headers.
  static const String privateHeadersKey = 'localPrivateHeaders';

  /// Node config key of the OpenClaw node's bearer token (no other node type
  /// uses it).
  static const String openclawTokenKey = 'token';

  /// Node config key of the step's URL.
  static const String urlKey = 'url';

  static const List<String> _configKeys = [privateHeadersKey, openclawTokenKey];

  static const String _headersPrefix = 'mini_app_private_headers.';
  static const String _tokenPrefix = 'mini_app_openclaw_token.';

  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(migrateOnAlgorithmChange: true),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  static String _headersKey(String programId, String nodeId) =>
      '$_headersPrefix$programId.$nodeId';

  static String _tokenKey(String programId, String nodeId) =>
      '$_tokenPrefix$programId.$nodeId';

  /// `scheme://host:port` of [url] when its scheme and host are fixed text
  /// (no `{{template}}`) and it is http(s); null otherwise.
  static String? originOf(String? url) {
    final raw = url?.trim() ?? '';
    final schemeEnd = raw.indexOf('://');
    if (schemeEnd <= 0) {
      return null;
    }
    var authorityEnd = raw.length;
    for (final stop in const ['/', '?', '#']) {
      final i = raw.indexOf(stop, schemeEnd + 3);
      if (i >= 0 && i < authorityEnd) {
        authorityEnd = i;
      }
    }
    final head = raw.substring(0, authorityEnd);
    if (head.contains('{{') || head.contains('}}')) {
      return null;
    }
    return originOfUri(Uri.tryParse(head));
  }

  /// `scheme://host:port` of [uri] (default ports filled in), or null when it
  /// is not an http(s) URL with a host.
  static String? originOfUri(Uri? uri) {
    if (uri == null ||
        uri.host.isEmpty ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }
    return '${uri.scheme}://${uri.host.toLowerCase()}:${uri.port}';
  }

  /// [config] without phone-only secrets; null stays null.
  static Map<String, dynamic>? stripConfig(Map<String, dynamic>? config) {
    if (config == null || !_configKeys.any(config.containsKey)) {
      return config;
    }
    return Map<String, dynamic>.from(config)
      ..removeWhere((key, _) => _configKeys.contains(key));
  }

  /// A node map for the server (`noaConfig` as a JSON string or object, or
  /// `config`) without phone-only secrets.
  static Map<String, dynamic> stripNodeMap(Map<String, dynamic> node) {
    final out = Map<String, dynamic>.from(node);
    for (final field in const ['noaConfig', 'config']) {
      final value = out[field];
      if (value is Map) {
        out[field] = stripConfig(Map<String, dynamic>.from(value));
      } else if (value is String && _configKeys.any(value.contains)) {
        try {
          final decoded = jsonDecode(value);
          if (decoded is Map) {
            out[field] = jsonEncode(
              stripConfig(Map<String, dynamic>.from(decoded)),
            );
          }
        } catch (_) {
          // Not JSON: leave it; it cannot hold a parsed config.
        }
      }
    }
    return out;
  }

  /// A flnodes project for the server, its embedded nodes without phone-only
  /// secrets.
  static Map<String, dynamic> stripProject(Map<String, dynamic> project) {
    final nodes = project['nodes'];
    if (nodes is! List) {
      return project;
    }
    return {
      ...project,
      'nodes': [
        for (final node in nodes)
          node is Map ? stripNodeMap(Map<String, dynamic>.from(node)) : node,
      ],
    };
  }

  /// Saved private header values for [nodeId] of [programId]; empty when
  /// none or unreadable.
  static Future<Map<String, String>> readPrivateHeaders(
    String programId,
    String nodeId,
  ) async => (await readBoundPrivateHeaders(programId, nodeId)).value;

  /// Saved private header values and the origin they were saved for.
  static Future<BoundSecret<Map<String, String>>> readBoundPrivateHeaders(
    String programId,
    String nodeId,
  ) async {
    try {
      final raw = await _storage.read(key: _headersKey(programId, nodeId));
      if (raw == null || raw.isEmpty) {
        return (origin: null, value: const <String, String>{});
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return (origin: null, value: const <String, String>{});
      }
      final values = decoded['values'];
      if (values is Map) {
        return (
          origin: decoded['origin']?.toString(),
          value: values.map((k, v) => MapEntry(k.toString(), v.toString())),
        );
      }
      // Saved before origins were kept: values only, bound to nothing.
      return (
        origin: null,
        value: decoded.map((k, v) => MapEntry(k.toString(), v.toString())),
      );
    } catch (e) {
      _log.warning('Could not read private header values: $e');
      return (origin: null, value: const <String, String>{});
    }
  }

  /// Saves [values] for [nodeId] of [programId], bound to the origin of
  /// [url]; empty deletes them.
  static Future<void> writePrivateHeaders(
    String programId,
    String nodeId,
    Map<String, String> values, {
    String? url,
  }) async {
    try {
      if (values.isEmpty) {
        await _storage.delete(key: _headersKey(programId, nodeId));
        return;
      }
      await _storage.write(
        key: _headersKey(programId, nodeId),
        value: jsonEncode({'origin': originOf(url), 'values': values}),
      );
    } catch (e) {
      _log.warning('Could not save private header values: $e');
    }
  }

  /// Saved OpenClaw token for [nodeId] of [programId]; null when none or
  /// unreadable.
  static Future<String?> readOpenclawToken(
    String programId,
    String nodeId,
  ) async => (await readBoundOpenclawToken(programId, nodeId)).value;

  /// Saved OpenClaw token and the origin it was saved for.
  static Future<BoundSecret<String?>> readBoundOpenclawToken(
    String programId,
    String nodeId,
  ) async {
    try {
      final raw = await _storage.read(key: _tokenKey(programId, nodeId));
      if (raw == null || raw.isEmpty) {
        return (origin: null, value: null);
      }
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map && decoded['token'] is String) {
          final token = decoded['token'] as String;
          return (
            origin: decoded['origin']?.toString(),
            value: token.isEmpty ? null : token,
          );
        }
      } on FormatException {
        // Saved before origins were kept: the token alone.
      }
      return (origin: null, value: raw);
    } catch (e) {
      _log.warning('Could not read OpenClaw token: $e');
      return (origin: null, value: null);
    }
  }

  /// Keeps the secrets in a node config the user just saved on this phone,
  /// bound to the config's current URL:
  /// - the OpenClaw token, when [config] has [openclawTokenKey] (empty
  ///   deletes it);
  /// - private header values, when [config] has [privateHeadersKey] (the
  ///   headers editor saved them this session).
  static Future<void> keepOnPhone(
    String programId,
    String nodeId,
    Map<String, dynamic>? config,
  ) async {
    if (config == null) {
      return;
    }
    final url = config[urlKey]?.toString();
    if (config.containsKey(openclawTokenKey)) {
      final token = config[openclawTokenKey]?.toString().trim() ?? '';
      try {
        if (token.isEmpty) {
          await _storage.delete(key: _tokenKey(programId, nodeId));
        } else {
          await _storage.write(
            key: _tokenKey(programId, nodeId),
            value: jsonEncode({'origin': originOf(url), 'token': token}),
          );
        }
      } catch (e) {
        _log.warning('Could not save OpenClaw token: $e');
      }
    }
    final session = config[privateHeadersKey];
    if (session is Map) {
      await writePrivateHeaders(programId, nodeId, {
        for (final e in session.entries) e.key.toString(): e.value.toString(),
      }, url: url);
    }
  }

  /// Deletes every mini-app secret on this phone (logout, account deletion).
  static Future<void> deleteAll() async {
    try {
      final all = await _storage.readAll();
      for (final key in all.keys) {
        if (key.startsWith(_headersPrefix) || key.startsWith(_tokenPrefix)) {
          await _storage.delete(key: key);
        }
      }
    } catch (e) {
      _log.warning('Could not delete mini-app secrets: $e');
    }
  }
}
