import 'dart:math';

/// Client-side unique id (hex timestamp + random suffix).
String generateUniqueId() {
  final random = Random.secure();
  final timestamp = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
  final suffix = random.nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0');
  return '$timestamp$suffix';
}
