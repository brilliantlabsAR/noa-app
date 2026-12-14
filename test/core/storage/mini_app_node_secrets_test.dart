import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/storage/mini_app_node_secrets.dart';
import 'package:noa/features/programs/utils/program_nodes_publish_payload.dart';
import 'package:noa/models/records/program_nodes.dart';

void main() {
  const key = MiniAppNodeSecrets.privateHeadersKey;
  const tokenKey = MiniAppNodeSecrets.openclawTokenKey;

  test('stripConfig removes private values and keeps header names', () {
    final config = {
      'headers': {'Accept': 'application/json'},
      'privateHeaders': ['Authorization'],
      key: {'Authorization': 'Bearer secret'},
    };

    final stripped = MiniAppNodeSecrets.stripConfig(config)!;

    expect(stripped.containsKey(key), isFalse);
    expect(stripped['privateHeaders'], ['Authorization']);
    expect(stripped['headers'], {'Accept': 'application/json'});
    // The caller's map (the editor session) still has the values.
    expect(config.containsKey(key), isTrue);
  });

  test('stripConfig removes the OpenClaw token and keeps the rest', () {
    final config = {
      'url': 'https://claw.example.test/hooks/agent',
      tokenKey: 'claw-secret',
      'message': 'hi',
    };

    final stripped = MiniAppNodeSecrets.stripConfig(config)!;

    expect(stripped, {
      'url': 'https://claw.example.test/hooks/agent',
      'message': 'hi',
    });
    expect(config[tokenKey], 'claw-secret');
  });

  test('stripConfig passes null and configs without values through', () {
    expect(MiniAppNodeSecrets.stripConfig(null), isNull);
    final plain = {'url': 'https://example.test'};
    expect(MiniAppNodeSecrets.stripConfig(plain), same(plain));
  });

  test('stripNodeMap handles noaConfig as JSON text or an object', () {
    final asText = MiniAppNodeSecrets.stripNodeMap({
      'nodeId': 'n1',
      'noaConfig': jsonEncode({
        'privateHeaders': ['X-Api-Key'],
        key: {'X-Api-Key': 'secret'},
      }),
    });
    expect(asText['noaConfig'], isNot(contains('secret')));

    final tokenAsText = MiniAppNodeSecrets.stripNodeMap({
      'noaConfig': jsonEncode({tokenKey: 'claw-secret', 'message': 'hi'}),
    });
    expect(tokenAsText['noaConfig'], isNot(contains('claw-secret')));
    expect(tokenAsText['noaConfig'], contains('hi'));

    final asMap = MiniAppNodeSecrets.stripNodeMap({
      'config': {
        key: {'X-Api-Key': 'secret'},
        tokenKey: 'claw-secret',
      },
    });
    expect(asMap['config'], isEmpty);
  });

  test('version publish payload never carries secrets', () {
    final node = ProgramNodes(
      userId: 'u1',
      programId: 'p1',
      nodeId: 'n1',
      idName: 'httpApi',
      type: 'httpApi',
      noaConfig: jsonEncode({
        'privateHeaders': ['Authorization'],
        key: {'Authorization': 'Bearer secret'},
      }),
    );
    final claw = ProgramNodes(
      userId: 'u1',
      programId: 'p1',
      nodeId: 'n2',
      idName: 'openclaw',
      type: 'openclaw',
      noaConfig: jsonEncode({tokenKey: 'claw-secret'}),
    );

    final payload = programNodesToPublishPayload([node, claw]);
    expect(jsonEncode(payload), isNot(contains('Bearer secret')));
    expect(jsonEncode(payload), isNot(contains('claw-secret')));

    final embedded = nodesFromFlnodesProject({
      'nodes': [
        {
          'id': 'n1',
          'config': {
            key: {'Authorization': 'Bearer secret'},
            tokenKey: 'claw-secret',
          },
        },
      ],
    });
    expect(jsonEncode(embedded), isNot(contains('Bearer secret')));
    expect(jsonEncode(embedded), isNot(contains('claw-secret')));
  });

  test('stripProject removes secrets from embedded nodes only', () {
    final project = {
      'version': '1.0.0',
      'connections': [
        {'from': 'n1', 'to': 'n2'},
      ],
      'nodes': [
        {
          'id': 'n1',
          'config': {
            'url': 'https://example.test',
            key: {'X-Key': 'secret'},
          },
        },
        {
          'id': 'n2',
          'noaConfig': jsonEncode({tokenKey: 'claw-secret', 'message': 'hi'}),
        },
        {
          'id': 'n3',
          'config': {'text': 'plain'},
        },
      ],
    };

    final stripped = MiniAppNodeSecrets.stripProject(project);

    expect(jsonEncode(stripped), isNot(contains('secret')));
    expect(stripped['connections'], project['connections']);
    final nodes = stripped['nodes'] as List;
    expect(nodes[0]['config'], {'url': 'https://example.test'});
    expect(nodes[2], {
      'id': 'n3',
      'config': {'text': 'plain'},
    });
    // A project without nodes is returned as it is.
    final empty = {'version': '1.0.0'};
    expect(MiniAppNodeSecrets.stripProject(empty), same(empty));
  });

  group('originOf', () {
    test('fixed https host gives scheme, host and port', () {
      expect(
        MiniAppNodeSecrets.originOf('https://API.example.com/v1/{{path}}?q=1'),
        'https://api.example.com:443',
      );
      expect(
        MiniAppNodeSecrets.originOf('http://example.com:8080'),
        'http://example.com:8080',
      );
    });

    test('a templated scheme or host has no fixed origin', () {
      expect(MiniAppNodeSecrets.originOf('{{base}}/v1'), isNull);
      expect(MiniAppNodeSecrets.originOf('https://{{host}}/v1'), isNull);
      expect(
        MiniAppNodeSecrets.originOf('https://api.example.com{{p}}/v1'),
        isNull,
      );
      expect(MiniAppNodeSecrets.originOf('ftp://example.com'), isNull);
      expect(MiniAppNodeSecrets.originOf(null), isNull);
    });

    test('a userinfo trick resolves to the real host, not the saved one', () {
      final saved = MiniAppNodeSecrets.originOf('https://api.example.com/x');
      final resolved = MiniAppNodeSecrets.originOfUri(
        Uri.parse('https://api.example.com@evil.example/x'),
      );
      expect(resolved, 'https://evil.example:443');
      expect(resolved, isNot(saved));
    });
  });
}
