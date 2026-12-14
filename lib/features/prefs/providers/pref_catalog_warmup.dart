import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/prefs/providers/pref_catalog_provider.dart';

final _log = Logger('PrefCatalogWarmup');

/// Loads agents once per login / cold start.
Future<void> warmPrefCatalog(Ref ref) async {
  _log.info('Warming pref catalog (agents)');
  try {
    await ref.read(prefCatalogProvider.notifier).ensureLoaded();
    _log.info('Pref catalog warm-up complete');
  } catch (e) {
    _log.warning('Pref catalog warm-up failed (non-fatal): $e');
  }
}
