/// Transport that delivered an [AppMessage] to the client.
enum AppMessageChannel {
  /// Live WebSocket frame while the app process is running.
  websocket,

  /// `FirebaseMessaging.onMessage` while app is foreground/background.
  fcmForeground,

  /// Notification tap — cold start, background tap, or local OS banner tap.
  fcmTap,
}
