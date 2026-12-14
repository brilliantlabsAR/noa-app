import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/plain_dio.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/features/ai_models/models/play_ai_pack_settings.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';
import 'package:noa/features/ai_models/services/model_prefetch_revision.dart';

final _log = Logger('VasModelSizeEstimator');

/// Resolved download size estimates for VAS prefetch models.
class VasModelSizeState {
  const VasModelSizeState({
    this.isLoading = false,
    this.perModelBytes = const {},
    this.totalBytes = 0,
    this.usedFallback = false,
  });

  final bool isLoading;
  final Map<ModelId, int> perModelBytes;
  final int totalBytes;
  final bool usedFallback;

  bool get hasEstimate => totalBytes > 0;

  VasModelSizeState copyWith({
    bool? isLoading,
    Map<ModelId, int>? perModelBytes,
    int? totalBytes,
    bool? usedFallback,
  }) {
    return VasModelSizeState(
      isLoading: isLoading ?? this.isLoading,
      perModelBytes: perModelBytes ?? this.perModelBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      usedFallback: usedFallback ?? this.usedFallback,
    );
  }

  static const VasModelSizeState loading = VasModelSizeState(isLoading: true);
}

/// Fetches / caches Hugging Face repo sizes for prefetch disclosure (Apple §4.2.3(ii)).
class VasModelSizeEstimator {
  VasModelSizeEstimator({UserPrefs? userPrefs})
    : _prefs = userPrefs ?? UserPrefs();

  final UserPrefs _prefs;

  static const _hfApiBase = 'https://huggingface.co/api/models';

  /// Loads cache immediately; refreshes from HF when revision mismatches.
  Future<VasModelSizeState> resolve() async {
    // The iOS voice repo follows the picked language while the prefetch stamp
    // stays put, so the size cache keys on the repo too.
    final stamp =
        '${currentModelPrefetchRevisionStamp()}|'
        '${PlayAiPackSettings.hfRepoFor(ModelId.tts)}';
    final cached = _readCache(stamp);
    if (cached != null && cached.hasEstimate) {
      _refreshFromHfInBackground(stamp);
      return cached;
    }

    final fromHf = await _fetchFromHf(stamp);
    if (fromHf.hasEstimate) {
      return fromHf;
    }
    return cached ?? const VasModelSizeState(usedFallback: true);
  }

  void _refreshFromHfInBackground(String stamp) {
    unawaited(() async {
      try {
        final fresh = await _fetchFromHf(stamp);
        if (fresh.hasEstimate) {
          _log.fine(
            '[MODEL_SIZE] Background HF refresh: ${fresh.totalBytes} bytes',
          );
        }
      } catch (e) {
        _log.fine('[MODEL_SIZE] Background refresh failed: $e');
      }
    }());
  }

  VasModelSizeState? _readCache(String stamp) {
    final storedStamp =
        _prefs.prefs.getString(StorageKeys.modelPrefetchSizeRevisionStamp) ??
        '';
    if (storedStamp != stamp) {
      return null;
    }
    final total = _prefs.prefs.getInt(
      StorageKeys.modelPrefetchTotalBytesEstimate,
    );
    final jsonStr = _prefs.prefs.getString(
      StorageKeys.modelPrefetchPerModelBytesJson,
    );
    if (total == null || total <= 0 || jsonStr == null) {
      return null;
    }
    try {
      final raw = jsonDecode(jsonStr) as Map<String, dynamic>;
      final perModel = <ModelId, int>{};
      for (final id in kVasPrefetchModelOrder) {
        final v = raw[id.name];
        if (v is int) {
          perModel[id] = v;
        } else if (v is num) {
          perModel[id] = v.toInt();
        }
      }
      return VasModelSizeState(perModelBytes: perModel, totalBytes: total);
    } catch (e) {
      _log.warning('[MODEL_SIZE] Cache parse failed: $e');
      return null;
    }
  }

  Future<void> _writeCache(String stamp, Map<ModelId, int> perModel) async {
    final total = perModel.values.fold<int>(0, (a, b) => a + b);
    final jsonMap = {for (final e in perModel.entries) e.key.name: e.value};
    await _prefs.prefs.setString(
      StorageKeys.modelPrefetchSizeRevisionStamp,
      stamp,
    );
    await _prefs.prefs.setInt(
      StorageKeys.modelPrefetchTotalBytesEstimate,
      total,
    );
    await _prefs.prefs.setString(
      StorageKeys.modelPrefetchPerModelBytesJson,
      jsonEncode(jsonMap),
    );
  }

  Future<VasModelSizeState> _fetchFromHf(String stamp) async {
    final perModel = <ModelId, int>{};
    for (final id in kVasPrefetchModelOrder) {
      final path = PlayAiPackSettings.hfRepoFor(id);
      final bytes = await _fetchRepoBytes(path);
      if (bytes != null && bytes > 0) {
        perModel[id] = bytes;
      }
    }
    if (perModel.isEmpty) {
      return const VasModelSizeState(usedFallback: true);
    }
    await _writeCache(stamp, perModel);
    final total = perModel.values.fold<int>(0, (a, b) => a + b);
    _log.info('[MODEL_SIZE] HF estimate total=${total ~/ (1 << 20)} MB');
    return VasModelSizeState(perModelBytes: perModel, totalBytes: total);
  }

  Future<int?> _fetchRepoBytes(String enginesPath) async {
    try {
      final uri = Uri.parse('$_hfApiBase/$enginesPath');
      final response = await plainDio.getUri(
        uri,
        options: Options(
          receiveTimeout: const Duration(seconds: 15),
          connectTimeout: const Duration(seconds: 15),
          validateStatus: (code) => code != null && code >= 200 && code < 300,
        ),
      );
      final body = response.data is Map<String, dynamic>
          ? response.data as Map<String, dynamic>
          : jsonDecode(response.data as String) as Map<String, dynamic>;
      final siblings = body['siblings'];
      if (siblings is! List) {
        return null;
      }
      var sum = 0;
      for (final item in siblings) {
        if (item is Map<String, dynamic>) {
          final size = item['size'];
          if (size is int) {
            sum += size;
          } else if (size is num) {
            sum += size.toInt();
          }
        }
      }
      return sum > 0 ? sum : null;
    } catch (e) {
      _log.fine('[MODEL_SIZE] HF fetch failed for $enginesPath: $e');
      return null;
    }
  }
}
