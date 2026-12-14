/// Named labels for [DisplayController] FIFO transactions.
///
/// Kept in one place so stress-test logs and queue traces stay grep-friendly.
abstract final class DisplayTransactionLabels {
  static const setBaseLayout = 'setBaseLayout';
  static const activateSpeechLayout = 'activateSpeechLayout';
  static const enterIdleState = 'enterIdleState';
  static const enterConversingState = 'enterConversingState';
  static const startSpeechWave = 'startSpeechWave';
  static const stopSpeechWave = 'stopSpeechWave';
  static const sendRasterizedImage = 'sendRasterizedImage';
  static const sendRasterizedText = 'sendRasterizedText';
  static const sendPersistentText = 'sendPersistentText';
  static const clearImageDisplay = 'clearImageDisplay';
  static const hardRecover = 'hardRecover';
  static const forceResyncDisplay = 'forceResyncDisplay';
  static const killSpeechWaveForOverlay = 'killSpeechWaveForOverlay';
}
