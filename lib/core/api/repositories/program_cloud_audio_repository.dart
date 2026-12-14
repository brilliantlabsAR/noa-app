import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/core/api/program_cloud_audio.dart';
import 'package:noa/core/utils/audio_resampler.dart';

export 'package:noa/core/api/program_cloud_audio.dart';

final _log = Logger('ProgramCloudAudioRepository');

/// MiniApp cloud STT/TTS (`/api/programs/cloud-stt/`, `/api/programs/cloud-tts/`).
class ProgramCloudAudioRepository {
  ProgramCloudAudioRepository({required ApiClient apiClient})
    : _apiClient = apiClient;

  final ApiClient _apiClient;

  static const _receiveTimeout = Duration(seconds: 90);

  Future<CloudSttResult> transcribe({
    required Uint8List audio,
    String? language,
    CancelToken? cancelToken,
  }) async {
    CloudSttTooLargeException.throwIfTooLarge(audio.length);

    final filename = AudioResampler.isWav(audio) ? 'audio.wav' : 'audio.pcm';
    final trimmedLanguage = language?.trim() ?? '';
    final form = FormData.fromMap({
      'audio': MultipartFile.fromBytes(audio, filename: filename),
      if (trimmedLanguage.isNotEmpty) 'language': trimmedLanguage,
    });

    final response = await _apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.programCloudStt,
      data: form,
      fromJson: (json) => json,
      cancelToken: cancelToken,
      options: Options(receiveTimeout: _receiveTimeout),
    );

    switch (response) {
      case ApiSuccess(:final data):
        return CloudSttResult.fromJson(data);
      case ApiError(:final exception):
        _log.warning('Cloud STT failed: $exception');
        throw exception;
    }
  }

  Future<CloudTtsResult> synthesize({
    required String text,
    String? language,
    double speed = 1.0,
    CancelToken? cancelToken,
  }) async {
    final trimmedLanguage = language?.trim() ?? '';
    try {
      final response = await _apiClient.dio.post<List<int>>(
        ApiEndpoints.programCloudTts,
        data: {
          'text': text,
          if (trimmedLanguage.isNotEmpty) 'language': trimmedLanguage,
          'speed': speed,
        },
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: _receiveTimeout,
        ),
      );
      final bytes = response.data;
      if (response.statusCode != 200 || bytes == null || bytes.isEmpty) {
        throw ApiException.server(
          message: 'Cloud TTS returned no audio',
          statusCode: response.statusCode,
        );
      }
      final headers = response.headers;
      return CloudTtsResult(
        wavBytes: Uint8List.fromList(bytes),
        durationMs: int.tryParse(
          headers.value('x-audio-duration-ms') ??
              headers.value('X-Audio-Duration-Ms') ??
              '',
        ),
        language:
            headers.value('x-tts-language') ?? headers.value('X-TTS-Language'),
        provider:
            headers.value('x-tts-provider') ?? headers.value('X-TTS-Provider'),
        model: headers.value('x-tts-model') ?? headers.value('X-TTS-Model'),
      );
    } on DioException catch (e) {
      if (e.error is ApiException) {
        throw e.error as ApiException;
      }
      _log.warning('Cloud TTS failed: $e');
      rethrow;
    }
  }
}

final programCloudAudioRepositoryProvider =
    Provider<ProgramCloudAudioRepository>((ref) {
      return ProgramCloudAudioRepository(
        apiClient: ref.read(apiClientProvider),
      );
    });
