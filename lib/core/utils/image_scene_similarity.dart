import 'dart:math';

/// Cosine similarity between two embedding vectors.
///
/// MobileCLIP and Embedding Gemma outputs are L2-normalized; the norm divide
/// is a cheap guard when they are not.
double cosineSimilarity(List<double> a, List<double> b) {
  final n = min(a.length, b.length);
  if (n == 0) {
    return 0;
  }
  double dot = 0;
  double na = 0;
  double nb = 0;
  for (var i = 0; i < n; i++) {
    dot += a[i] * b[i];
    na += a[i] * a[i];
    nb += b[i] * b[i];
  }
  return dot / (sqrt(na) * sqrt(nb) + 1e-12);
}
