import 'dart:convert';

import 'package:livekit_client/livekit_client.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/controllers/livekit/livekit_agent_identity.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/services/livekit_tools_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'livekit_tools_controller.g.dart';

final _logTools = Logger('LiveKitToolsController');

/// App-defined RPC error code for `request_photo` (1001–1999 are LiveKit's).
const int _photoUnavailableRpcCode = 2001;

/// RPC code for a call from anyone other than the agent.
const int _callerNotAllowedRpcCode = 2003;

/// [handler] answers only the agent: another participant in the room must
/// not take Halo photos, run mini apps or write to the display.
RpcRequestHandler _agentOnly(
  Room room,
  String method,
  RpcRequestHandler handler,
) {
  return (RpcInvocationData data) async {
    if (!isLiveKitAgentIdentity(room, data.callerIdentity)) {
      _logTools.warning('RPC $method refused: caller is not the agent');
      throw RpcError(
        code: _callerNotAllowedRpcCode,
        message: 'caller not allowed',
      );
    }
    return handler(data);
  };
}

/// Manages registration and cleanup of LiveKit RPC tools.
@Riverpod(keepAlive: true)
class LivekitToolsController extends _$LivekitToolsController {
  final Set<String> _registered = <String>{};

  @override
  Set<String> build() => <String>{};

  /// Attach to a LiveKit room and register RPC tools.
  Future<void> attachToRoom(Room room) async {
    final service = ref.read(livekitToolsServiceProvider.notifier);

    // Register vibe_code tool
    if (!_registered.contains('vibe_code')) {
      room.registerRpcMethod(
        'vibe_code',
        _agentOnly(room, 'vibe_code', (RpcInvocationData data) async {
          return processVibeCode(data.payload);
        }),
      );
      _registered.add('vibe_code');
      state = {...state, 'vibe_code'};
    }

    // Register discover_mini_apps tool
    if (!_registered.contains('discover_mini_apps')) {
      room.registerRpcMethod(
        'discover_mini_apps',
        _agentOnly(room, 'discover_mini_apps', (RpcInvocationData data) {
          return service.discoverMiniApps();
        }),
      );
      _registered.add('discover_mini_apps');
      state = {...state, 'discover_mini_apps'};
    }

    // Register run_mini_app tool
    if (!_registered.contains('run_mini_app')) {
      room.registerRpcMethod(
        'run_mini_app',
        _agentOnly(room, 'run_mini_app', (RpcInvocationData data) async {
          final overlay = ref.read(chatOverlayNotifierProvider.notifier);
          // Keep an open chat open: the run shows as a status chip in it.
          overlay.beginBackgroundToolSession(collapseOpenChat: false);
          try {
            return await service.runMiniApp(data.payload);
          } finally {
            overlay.endBackgroundToolSession();
          }
        }),
      );
      _registered.add('run_mini_app');
      state = {...state, 'run_mini_app'};
    }

    // Register display_text tool
    if (!_registered.contains('display_text')) {
      room.registerRpcMethod(
        'display_text',
        _agentOnly(room, 'display_text', (RpcInvocationData data) async {
          final raw = data.payload;
          _logTools.info('RPC display_text: ${raw.replaceAll("\n", " ")}');

          String text = raw;
          int x = 1;
          int y = 24;
          // ignore: unused_local_variable
          String? emoji;
          int durationMs = 1500;
          try {
            final m = json.decode(raw);
            if (m is Map<String, dynamic>) {
              text = (m['text'] ?? text).toString();
              if (m['x'] != null) x = int.tryParse(m['x'].toString()) ?? x;
              if (m['y'] != null) y = int.tryParse(m['y'].toString()) ?? y;
              if (m['emoji'] != null) emoji = m['emoji'].toString();
              if (m['durationMs'] != null) {
                durationMs =
                    int.tryParse(m['durationMs'].toString()) ?? durationMs;
              }
            }
          } catch (_) {}

          final device = ref.read(deviceControllerProvider).device;
          if (device == null) return 'NO_DEVICE';

          try {
            await ref
                .read(displayControllerProvider.notifier)
                .sendRasterizedText(text);
            return 'OK';
          } catch (e) {
            _logTools.warning('display_text failed: $e');
            return 'ERROR';
          }
        }),
      );
      _registered.add('display_text');
      state = {...state, 'display_text'};
    }

    // Register request_photo tool
    if (!_registered.contains('request_photo')) {
      room.registerRpcMethod(
        'request_photo',
        _agentOnly(room, 'request_photo', (RpcInvocationData data) async {
          _logTools.info('RPC request_photo');
          // The agent treats ANY normal reply as "photo coming" and then waits
          // 10 s for the image bytes, whatever the payload says. Only a thrown
          // RpcError ends its wait at once, so every no-photo case must throw.
          String? failure;
          if (ref.read(deviceControllerProvider).device == null) {
            failure = 'no Halo camera in this session';
          } else {
            try {
              failure = await ref
                  .read(liveKitControllerProvider.notifier)
                  .requestPhotoNow();
            } catch (e) {
              failure = 'capture failed: $e';
            }
          }
          if (failure != null) {
            _logTools.warning('request_photo failed: $failure');
            throw RpcError(code: _photoUnavailableRpcCode, message: failure);
          }
          return 'OK';
        }),
      );
      _registered.add('request_photo');
      state = {...state, 'request_photo'};
    }
  }

  /// Internal logic for processing vibe_code payloads.
  Future<String> processVibeCode(String raw) async {
    final overlay = ref.read(chatOverlayNotifierProvider.notifier);
    overlay.beginBackgroundToolSession();
    overlay.beginMiniappBuildSuppression();
    try {
      final result = await ref
          .read(livekitToolsServiceProvider.notifier)
          .processVibeCode(raw);
      if (result != 'OK') {
        overlay.endMiniappBuildSuppression();
      }
      return result;
    } catch (e) {
      overlay.endMiniappBuildSuppression();
      rethrow;
    } finally {
      overlay.endBackgroundToolSession();
    }
  }

  /// Manual trigger for vibe_code.
  Future<String> triggerVibeCode(String payload) => processVibeCode(payload);

  void disposeForRoom() {
    _registered.clear();
    state = <String>{};
  }
}
