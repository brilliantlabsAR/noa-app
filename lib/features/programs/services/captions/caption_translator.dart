import 'dart:async';

import 'package:logging/logging.dart';
import 'package:noa/core/utils/quota_api_error.dart';

/// One finished sentence and its translation.
class CaptionTranslation {
  CaptionTranslation(this.seq, this.source);

  final int seq;
  final String source;
  String? translation;

  /// The translation failed (network, quota): the source is shown instead.
  bool failed = false;

  bool get settled => translation != null || failed;
}

/// Translates finished sentences one by one and keeps them in spoken order:
/// a translation that comes back early waits until every older sentence
/// has settled, so Halo never shows sentence 3 above sentence 2.
class CaptionTranslator {
  CaptionTranslator({required this.translate, required this.onChanged});

  static final _log = Logger('LiveTranslator');

  /// Translates [text]; [seq] is the sentence number (for the server log).
  final Future<String> Function(String text, int seq) translate;
  final void Function() onChanged;

  final List<CaptionTranslation> entries = [];
  int _seq = 0;

  /// The daily limit was reached: later sentences are not sent.
  bool quotaReached = false;

  /// The most one request carries (the translate endpoint's limit).
  static const int maxChars = 1000;

  void add(String source) {
    var text = source.trim();
    while (text.isNotEmpty) {
      var cut = text.length;
      if (cut > maxChars) {
        // A long run without a sentence end: split at the last space.
        final space = text.lastIndexOf(' ', maxChars);
        cut = space > 0 ? space : maxChars;
      }
      final entry = CaptionTranslation(++_seq, text.substring(0, cut).trim());
      entries.add(entry);
      unawaited(_run(entry));
      text = text.substring(cut).trim();
    }
  }

  /// Entries in order up to and including the first one still waiting.
  List<CaptionTranslation> get inOrder {
    final out = <CaptionTranslation>[];
    for (final entry in entries) {
      out.add(entry);
      if (!entry.settled) {
        break;
      }
    }
    return out;
  }

  /// Settled translations in spoken order, for the step's output.
  String get translatedText => entries
      .where((e) => e.settled)
      .map((e) => e.translation ?? e.source)
      .join(' ');

  Future<void> _run(CaptionTranslation entry) async {
    if (quotaReached) {
      entry.failed = true;
      onChanged();
      return;
    }
    try {
      final text = (await translate(entry.source, entry.seq)).trim();
      if (text.isEmpty) {
        entry.failed = true;
      } else {
        entry.translation = text;
      }
    } catch (e) {
      if (isQuotaExceededApiError(e)) {
        quotaReached = true;
      }
      _log.warning('[LiveTranslator] sentence ${entry.seq} failed: $e');
      entry.failed = true;
    }
    onChanged();
  }
}
