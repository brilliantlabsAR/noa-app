import 'dart:math' as math;
import 'dart:typed_data';

/// Magnitude above which a decoded component is treated as structurally wrong
/// rather than merely unusual. Normalised text/image embeddings sit well under
/// 1.0; values this large mean the bytes were not read as the dtype the model
/// actually produced.
const double _implausibleComponentMagnitude = 1e4;

/// Outcome of validating a decoded embedding before it is stored or published.
///
/// Size validation alone cannot tell a healthy vector from one full of NaN or
/// Inf, and a non-finite component survives base64 round-trips unchanged — so
/// an unchecked vector reaches the backend and fails validation there instead.
class EmbeddingCheck {
  const EmbeddingCheck({
    required this.dim,
    required this.nonFiniteCount,
    required this.firstNonFiniteIndex,
    required this.l2Norm,
    required this.maxAbsComponent,
  });

  final int dim;

  /// Components that are NaN or +/- Inf.
  final int nonFiniteCount;

  /// Index of the first bad component, or -1 when every component is finite.
  final int firstNonFiniteIndex;

  /// L2 norm over the finite components only.
  final double l2Norm;

  /// Largest absolute finite component.
  final double maxAbsComponent;

  bool get isEmpty => dim == 0;

  bool get hasNonFinite => nonFiniteCount > 0;

  /// True when every component is finite and the vector carries signal.
  bool get isUsable => dim > 0 && nonFiniteCount == 0 && l2Norm > 0;

  /// Whether the magnitudes look like a dtype or stride mismatch rather than a
  /// bad inference — useful for telling a decode bug from a model bug.
  bool get looksLikeDecodeMismatch =>
      maxAbsComponent > _implausibleComponentMagnitude;

  /// One-line reason a vector was rejected, shaped for a log message.
  ///
  /// Distinguishes the three failures that look identical at the call site:
  /// the model emitted garbage, the buffer was decoded wrong, or inference
  /// produced nothing at all.
  String get diagnosis {
    if (dim == 0) {
      return 'empty vector';
    }
    if (nonFiniteCount == dim) {
      return 'all $dim components non-finite — model output, not decoding';
    }
    if (nonFiniteCount > 0) {
      return '$nonFiniteCount/$dim components non-finite '
          '(first at index $firstNonFiniteIndex, '
          'maxAbs=${maxAbsComponent.toStringAsFixed(3)})';
    }
    if (looksLikeDecodeMismatch) {
      return 'implausible magnitudes (maxAbs=${maxAbsComponent.toStringAsExponential(2)}, '
          'dim=$dim) — check dtype and endianness, not the model';
    }
    if (l2Norm == 0) {
      return 'all $dim components zero — inference produced no signal';
    }
    return 'ok';
  }

  /// Compact form for dev-tools rows.
  String get summary =>
      'dim=$dim norm=${l2Norm.toStringAsFixed(3)} bad=$nonFiniteCount';
}

/// Validates a decoded embedding. Pure — safe to call on every vector.
EmbeddingCheck checkEmbedding(List<double> embedding) {
  if (embedding.isEmpty) {
    return const EmbeddingCheck(
      dim: 0,
      nonFiniteCount: 0,
      firstNonFiniteIndex: -1,
      l2Norm: 0,
      maxAbsComponent: 0,
    );
  }

  var nonFinite = 0;
  var firstBad = -1;
  var sumSquares = 0.0;
  var maxAbs = 0.0;

  for (var i = 0; i < embedding.length; i++) {
    final value = embedding[i];
    if (!value.isFinite) {
      nonFinite++;
      if (firstBad < 0) {
        firstBad = i;
      }
      continue;
    }
    sumSquares += value * value;
    final abs = value.abs();
    if (abs > maxAbs) {
      maxAbs = abs;
    }
  }

  return EmbeddingCheck(
    dim: embedding.length,
    nonFiniteCount: nonFinite,
    firstNonFiniteIndex: firstBad,
    l2Norm: math.sqrt(sumSquares),
    maxAbsComponent: maxAbs,
  );
}

/// What actually left the device for one embedding: the first components and
/// a CRC-32 over the exact float32 little-endian bytes that were base64'd.
///
/// Logged beside `Sent caption` (with embedding) so the receiving side can decode its
/// copy and compare (`zlib.crc32(base64.b64decode(b64)) & 0xffffffff`,
/// `struct.unpack('<4f', raw[:16])`). A CRC mismatch is transport, a matching
/// CRC with a bad vector is the model.
class EmbeddingWireFingerprint {
  const EmbeddingWireFingerprint({
    required this.head,
    required this.crc32,
    required this.byteLength,
  });

  /// First components as decoded from the wire bytes (little-endian float32).
  final List<double> head;

  /// IEEE CRC-32 of [byteLength] bytes, unsigned.
  final int crc32;

  final int byteLength;

  String get crc32Hex => crc32.toRadixString(16).padLeft(8, '0');

  /// `[0.0123, -0.0456, 0.0789, 0.0012]`
  String get headLabel =>
      '[${head.map((v) => v.toStringAsFixed(4)).join(', ')}]';

  /// One log-line form: `crc32=1a2b3c4d bytes=3072 head=[…]`.
  String get logLabel => 'crc32=$crc32Hex bytes=$byteLength head=$headLabel';
}

/// Fingerprints the float32 LE payload [bytes] exactly as sent.
EmbeddingWireFingerprint fingerprintEmbeddingBytes(
  Uint8List bytes, {
  int headLength = 4,
}) {
  final bd = ByteData.sublistView(bytes);
  final count = math.min(headLength, bytes.length ~/ 4);
  final head = List<double>.generate(
    count,
    (i) => bd.getFloat32(i * 4, Endian.little),
    growable: false,
  );
  return EmbeddingWireFingerprint(
    head: head,
    crc32: crc32Of(bytes),
    byteLength: bytes.length,
  );
}

/// IEEE 802.3 CRC-32 (same polynomial as zlib / `zlib.crc32`), unsigned.
int crc32Of(Uint8List bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      if ((crc & 1) != 0) {
        crc = (crc >>> 1) ^ 0xEDB88320;
      } else {
        crc = crc >>> 1;
      }
    }
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}
