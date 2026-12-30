/// All domain enums for the node system.
///
/// These are separate from string constants so callers can use exhaustive
/// switch expressions and get compile-time safety for new variants.
library;

import 'package:noa/core/utils/program_config_migrate.dart';

/// Device categories for device control nodes
enum DeviceCategory {
  display('display'),
  camera('camera'),
  microphone('microphone'),
  imu('imu'),
  battery('battery'),
  connectivity('connectivity'),
  location('location');

  const DeviceCategory(this.value);
  final String value;

  static DeviceCategory? fromString(String? value) {
    if (value == null) {
      return null;
    }
    return DeviceCategory.values.firstWhere(
      (e) => e.value == value,
      orElse: () => DeviceCategory.display,
    );
  }
}

/// Display actions for device control nodes
enum DisplayAction {
  showText('showText'),
  showRichText('showRichText'),
  clear('clear');

  const DisplayAction(this.value);
  final String value;

  static DisplayAction? fromString(String? value) {
    if (value == null) {
      return null;
    }
    final normalized = ProgramConfigMigrate.legacyValues[value] ?? value;
    return DisplayAction.values.firstWhere(
      (e) => e.value == normalized,
      orElse: () => DisplayAction.showText,
    );
  }
}

/// Camera actions for device control nodes
/// Halo / Frame photo quality. Stored by name; the capture message sends its
/// index (0 = VERY_LOW .. 4 = VERY_HIGH, see `DevicePhotoDefaults`).
enum CameraQuality {
  veryLow('VERY_LOW'),
  low('LOW'),
  medium('MEDIUM'),
  high('HIGH'),
  veryHigh('VERY_HIGH');

  const CameraQuality(this.value);
  final String value;
}

enum CameraAction {
  capture('capture'),
  autoExpose('autoExpose');

  const CameraAction(this.value);
  final String value;

  static CameraAction? fromString(String? value) {
    if (value == null) {
      return null;
    }
    final normalized = ProgramConfigMigrate.legacyValues[value] ?? value;
    return CameraAction.values.firstWhere(
      (e) => e.value == normalized,
      orElse: () => CameraAction.capture,
    );
  }
}

/// Capture formats for camera actions
enum CaptureFormat {
  jpeg('jpeg'),
  raw('raw');

  const CaptureFormat(this.value);
  final String value;

  static CaptureFormat? fromString(String? value) {
    if (value == null) {
      return null;
    }
    return CaptureFormat.values.firstWhere(
      (e) => e.value == value,
      orElse: () => CaptureFormat.jpeg,
    );
  }
}

/// Audio actions for device control nodes
enum AudioAction {
  record('record'),
  play('play'),
  stop('stop');

  const AudioAction(this.value);
  final String value;

  static AudioAction? fromString(String? value) {
    if (value == null) {
      return null;
    }
    return AudioAction.values.firstWhere(
      (e) => e.value == value,
      orElse: () => AudioAction.record,
    );
  }
}

/// HTTP methods for API nodes
enum HttpMethod {
  get('GET'),
  post('POST'),
  put('PUT'),
  delete('DELETE'),
  patch('PATCH');

  const HttpMethod(this.value);
  final String value;

  static HttpMethod? fromString(String? value) {
    if (value == null) {
      return null;
    }
    return HttpMethod.values.firstWhere(
      (e) => e.value == value.toUpperCase(),
      orElse: () => HttpMethod.get,
    );
  }
}

/// Response types for HTTP API nodes
enum ResponseType {
  json('json'),
  text('text'),
  bytes('bytes');

  const ResponseType(this.value);
  final String value;

  static ResponseType? fromString(String? value) {
    if (value == null) {
      return null;
    }
    return ResponseType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => ResponseType.json,
    );
  }
}

/// AI image detail levels
enum ImageDetail {
  low('low'),
  high('high');

  const ImageDetail(this.value);
  final String value;

  static ImageDetail? fromString(String? value) {
    if (value == null) {
      return null;
    }
    return ImageDetail.values.firstWhere(
      (e) => e.value == value,
      orElse: () => ImageDetail.high,
    );
  }
}

/// Whisper model options for transcribe nodes
enum WhisperModel {
  whisperLargeV3('whisper-large-v3'),
  whisperLargeV3Turbo('whisper-large-v3-turbo');

  const WhisperModel(this.value);
  final String value;

  static WhisperModel? fromString(String? value) {
    if (value == null) {
      return null;
    }
    return WhisperModel.values.firstWhere(
      (e) => e.value == value,
      orElse: () => WhisperModel.whisperLargeV3Turbo,
    );
  }
}

/// Utility tool names for AI tool nodes
enum UtilityToolName {
  translateText('translateText'),
  describeImage('describeImage'),
  analyzeScene('analyzeScene'),
  extractText('extractText'),
  summarizeText('summarizeText'),
  generateResponse('generateResponse'),
  searchKnowledge('searchKnowledge'),
  calculateRoute('calculateRoute'),
  identifyObject('identifyObject'),
  convertUnits('convertUnits');

  const UtilityToolName(this.value);
  final String value;

  static UtilityToolName? fromString(String? value) {
    if (value == null) {
      return null;
    }
    return UtilityToolName.values.firstWhere(
      (e) => e.value == value,
      orElse: () => UtilityToolName.generateResponse,
    );
  }
}

/// Destination mode for save_file nodes.
///
/// [share] opens the system share sheet (View Media–style) so the user picks
/// Files / Drive / etc. Legacy sandbox values remain for older graphs but the
/// executor always shares to the phone.
enum DeviceDirectory {
  share('share'),
  documents('documents'),
  downloads('downloads'),
  temp('temp');

  const DeviceDirectory(this.value);
  final String value;
}

/// File format values for save_file nodes
/// What a Pick File step asks for.
enum PickFileKind {
  image('image'),
  text('text');

  const PickFileKind(this.value);
  final String value;
}

/// How a Teleprompter step moves through its text.
enum TeleprompterMode {
  /// On-device speech recognition follows the reader's voice.
  voice('voice'),

  /// Scrolls by itself at a set words-per-minute.
  pace('pace'),

  /// One line per Halo button press.
  tap('tap');

  const TeleprompterMode(this.value);
  final String value;

  static TeleprompterMode fromValue(Object? value) {
    for (final mode in values) {
      if (mode.value == value) {
        return mode;
      }
    }
    return voice;
  }
}

/// What a Teleprompter step leaves on Halo when the text ends.
enum TeleprompterEnd {
  clear('clear'),
  keep('keep');

  const TeleprompterEnd(this.value);
  final String value;
}

/// Where a Live Translator step translates.
enum TranslationEngine {
  /// The phone when it has the language pair, else the cloud.
  auto('auto'),

  /// On the phone only.
  device('device'),

  /// Noa's cloud (uses the daily quota).
  cloud('cloud');

  const TranslationEngine(this.value);
  final String value;

  static TranslationEngine fromValue(Object? value) {
    for (final engine in values) {
      if (engine.value == value) {
        return engine;
      }
    }
    return auto;
  }
}

enum FileFormat {
  bytes('bytes'),
  jpeg('jpeg'),
  png('png'),
  wav('wav'),
  txt('txt'),
  json('json');

  const FileFormat(this.value);
  final String value;
}
