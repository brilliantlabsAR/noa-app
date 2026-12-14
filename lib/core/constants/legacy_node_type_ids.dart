/// Legacy node type strings from fl_nodes / VibeCode / stored graphs.
///
/// Prefer [NodeTypeIds] for canonical types. These remain for normalize,
/// executor routing, and ingest repair only.
class LegacyNodeTypeIds {
  LegacyNodeTypeIds._();

  static const String frameDisplay = 'frame_display';
  static const String deviceControlSnake = 'device_control';

  /// Legacy palette ids that implied camera capture.
  static const String addCameraPhoto = 'add_camera_photo';
  static const String cameraInput = 'camera_input';

  /// Legacy palette ids that implied microphone capture.
  static const String audioRecording = 'audio_recording';
  static const String microphoneInput = 'microphone_input';

  /// Legacy speech node aliases (normalize → [NodeTypeIds.tts] / [NodeTypeIds.stt]).
  static const String textToSpeech = 'text_to_speech';
  static const String whisperStt = 'whisper_stt';

  /// Sub-type strings stored as `node.type` before deviceControl unification.
  static const String camera = 'camera';
  static const String microphone = 'microphone';
  static const String imu = 'imu';

  /// All legacy types that route through the device executor path.
  static const List<String> deviceExecutorAliases = [
    camera,
    microphone,
    imu,
    frameDisplay,
  ];

  /// Types that may appear in old graphs and map to device control semantics.
  static const List<String> deviceControlLike = [
    frameDisplay,
    deviceControlSnake,
    ...deviceExecutorAliases,
  ];
}
