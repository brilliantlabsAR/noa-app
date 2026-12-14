import 'dart:convert';
import 'dart:typed_data';

import 'package:freezed_annotation/freezed_annotation.dart';

part 'avatar_source.freezed.dart';
part 'avatar_source.g.dart';

/// JSON converter for Uint8List
class Uint8ListConverter implements JsonConverter<Uint8List, String> {
  const Uint8ListConverter();

  @override
  Uint8List fromJson(String json) {
    return base64Decode(json);
  }

  @override
  String toJson(Uint8List object) {
    return base64Encode(object);
  }
}

/// Represents different sources for avatar images/layers
@freezed
sealed class AvatarSource with _$AvatarSource {
  /// Avatar sourced from remote storage bucket/file ids (legacy)
  const factory AvatarSource.storageFile({
    required String bucketId,
    required String fileId,
  }) = StorageFileAvatarSource;

  /// Avatar sourced from a URL
  const factory AvatarSource.url(String url) = UrlAvatarSource;

  /// Avatar sourced from raw bytes (e.g., captured image, downloaded data)
  const factory AvatarSource.bytes(@Uint8ListConverter() Uint8List bytes) =
      BytesAvatarSource;

  /// Avatar sourced from local assets
  const factory AvatarSource.asset(String assetPath) = AssetAvatarSource;

  factory AvatarSource.fromJson(Map<String, dynamic> json) =>
      _$AvatarSourceFromJson(json);
}

/// Extension methods for AvatarSource
extension AvatarSourceExt on AvatarSource {
  /// Get a string representation for debugging/logging
  String get debugInfo {
    return when(
      storageFile: (bucketId, fileId) =>
          'Storage: bucket=$bucketId, file=$fileId',
      url: (url) => 'URL: $url',
      bytes: (bytes) => 'Bytes: ${bytes.length} bytes',
      asset: (assetPath) => 'Asset: $assetPath',
    );
  }

  /// Check if this source is network-based (requires internet)
  bool get isNetworkSource {
    return map(
      storageFile: (_) => true,
      url: (_) => true,
      bytes: (_) => false,
      asset: (_) => false,
    );
  }

  /// Check if this source is locally available
  bool get isLocalSource {
    return map(
      storageFile: (_) => false,
      url: (_) => false,
      bytes: (_) => true,
      asset: (_) => true,
    );
  }

  /// Get a unique cache key for this source
  String get cacheKey {
    return map(
      storageFile: (s) => 'storage_${s.bucketId}_${s.fileId}',
      url: (s) => 'url_${s.url.hashCode}',
      bytes: (s) => 'bytes_${s.bytes.hashCode}',
      asset: (s) => 'asset_${s.assetPath}',
    );
  }
}
