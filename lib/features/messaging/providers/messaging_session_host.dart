import 'dart:async';

import 'package:noa/core/storage/auth_session_store.dart';
import 'package:noa/providers/quota_provider.dart';
import 'package:noa/services/realtime/realtime_connection_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'messaging_session_host.g.dart';

/// Keeps realtime WebSocket + messaging dedupe active while signed in.
@Riverpod(keepAlive: true)
void messagingSessionHost(Ref ref) {
  if (!AuthSessionStore.isLoggedIn) {
    return;
  }

  ref.read(realtimeConnectionServiceProvider.notifier).resetForLogin();
  // Connect once per login — do not watch connection state (avoids rebuild churn).
  Future.microtask(() {
    if (!ref.mounted) {
      return;
    }
    ref.read(realtimeConnectionServiceProvider.notifier).ensureConnected();
    // Baseline total on open: the socket's own push can be skipped when a
    // connection drops straight away (VPN), and backend charges never reach
    // the agent's attribute.
    unawaited(ref.read(quotaNotifierProvider.notifier).refreshFromServer());
  });
}
