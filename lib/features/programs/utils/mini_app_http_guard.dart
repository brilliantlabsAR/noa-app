import 'dart:io' show InternetAddress, InternetAddressType;
import 'dart:typed_data';

/// Limits for requests a mini app's HTTP, n8n and OpenClaw steps make.
abstract final class MiniAppHttpGuard {
  MiniAppHttpGuard._();

  /// A response bigger than this is not read (the app would run out of
  /// memory holding it).
  static const int maxResponseBytes = 20 * 1024 * 1024;

  /// Whether [address] is on the public internet: not this phone, the local
  /// network, link-local, carrier-grade NAT, multicast or another reserved
  /// range. Installed (Store) mini apps may only call public addresses.
  static bool isPublicAddress(InternetAddress address) {
    if (address.isLoopback || address.isLinkLocal || address.isMulticast) {
      return false;
    }
    final b = address.rawAddress;
    if (address.type == InternetAddressType.IPv4) {
      final privateOrReserved =
          b[0] == 0 ||
          b[0] == 10 ||
          b[0] == 127 ||
          (b[0] == 100 && b[1] >= 64 && b[1] <= 127) ||
          (b[0] == 169 && b[1] == 254) ||
          (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
          (b[0] == 192 && b[1] == 168) ||
          (b[0] == 192 && b[1] == 0 && b[2] == 0) ||
          (b[0] == 198 && (b[1] == 18 || b[1] == 19)) ||
          b[0] >= 224;
      return !privateOrReserved;
    }
    if (b.every((x) => x == 0)) {
      return false; // ::
    }
    if ((b[0] & 0xfe) == 0xfc) {
      return false; // fc00::/7 unique local
    }
    final ipv4Mapped =
        b.sublist(0, 10).every((x) => x == 0) && b[10] == 0xff && b[11] == 0xff;
    if (ipv4Mapped) {
      return isPublicAddress(
        InternetAddress.fromRawAddress(Uint8List.fromList(b.sublist(12))),
      );
    }
    return true;
  }
}
