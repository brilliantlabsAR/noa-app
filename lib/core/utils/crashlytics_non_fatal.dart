import 'dart:async';

/// Errors that must not be recorded as Crashlytics **Fatal**.
///
/// The app keeps running; they are layout warnings, expected I/O flaps, or
/// handled model-load timeouts. [main] uses this for both [FlutterError.onError]
/// and [runZonedGuarded].
bool crashlyticsErrorIsNonFatal(Object error) {
  final msg = error.toString();
  if (msg.contains('A RenderFlex overflowed') ||
      msg.contains('RenderFlex overflowed')) {
    return true;
  }
  if (error is TimeoutException ||
      msg.contains('startModel stalled') ||
      msg.contains('Future not completed')) {
    return true;
  }
  // iOS refused AVAudioSession.setActive — call / Siri / LiveKit already
  // owns the session. just_audio play() surfaces this as PlatformException.
  if (msg.contains('560557684') || msg.contains('Session activation failed')) {
    return true;
  }
  if (msg.contains('Map camera movement cancelled') ||
      (msg.contains('camera movement') &&
          (msg.contains('cancelled') || msg.contains('canceled')))) {
    return true;
  }
  if (msg.contains('Failed host lookup') ||
      msg.contains('SocketException') ||
      msg.contains('WebSocketChannelException')) {
    return true;
  }
  // qlip Hugging Face / range-download flaps (HTTP 206 Partial Content).
  if (msg.contains('HF download') ||
      msg.contains('HTTP 206') ||
      (msg.contains('QLIP_SDK_ERROR') && msg.contains('network error'))) {
    return true;
  }
  if (msg.contains('MissingPluginException')) {
    return true;
  }
  // brilliant_ble throws its app-level ack timeout from a Stream.timeout
  // callback, so it surfaces as an unhandled async error. HaloDeviceBus
  // bounds every write itself; the app keeps running.
  if (msg.contains('BrilliantBluetoothException') &&
      msg.contains('Timeout waiting for')) {
    return true;
  }
  // livekit_client internals: performRpc's ack and response timers both
  // complete the same completer, and reconnect touches a closed peer
  // connection. Nothing catches these inside the library; the room recovers.
  if (msg.contains('Future already completed') ||
      msg.contains('peerConnection not found') ||
      msg.contains('peerConnection is null') ||
      msg.contains('Signal request timed out') ||
      (msg.contains('LiveKit Exception') &&
          (msg.contains('TimeoutException') ||
              msg.contains('NegotiationError')))) {
    return true;
  }
  if (msg.contains('LiveKit session cleaned up before completion')) {
    return true;
  }
  return false;
}

/// Plain "the phone is offline" socket errors: not worth a Crashlytics
/// report at all (they were hundreds of events per week). [main] logs them
/// and skips recording.
bool crashlyticsErrorIsOfflineNoise(Object error) {
  final msg = error.toString();
  if (!(msg.contains('SocketException') ||
      msg.contains('WebSocketChannelException') ||
      msg.contains('HttpException'))) {
    return false;
  }
  return msg.contains('Failed host lookup') ||
      msg.contains('No route to host') ||
      msg.contains('Network is unreachable') ||
      msg.contains('Connection reset by peer') ||
      msg.contains('Connection refused') ||
      msg.contains('Connection timed out') ||
      msg.contains('Software caused connection abort') ||
      msg.contains('Bad file descriptor');
}
