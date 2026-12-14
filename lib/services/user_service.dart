import 'dart:async';

import 'package:logging/logging.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/models/device_history.dart';

/// Stateless service for user data operations.
///
/// Handles all user-related data operations without state management:
/// - User preference management (language, voice, tune settings, API config)
/// - Device management (pairing, history)
/// - Local preference storage
///
/// This service is used by AppStateManager which handles state management.
/// It does NOT handle authentication - that's handled by API providers.
class UserService {
  final UserPrefs _userPrefs;
  final Logger _logger;

  UserService({UserPrefs? userPrefs})
    : _userPrefs = userPrefs ?? UserPrefs(),
      _logger = Logger('UserService');

  // ============================================================================
  // LANGUAGE & VOICE PREFERENCES
  // ============================================================================

  /// Get the user's language code from local storage
  Future<String> getLanguageCode() async {
    final code = _userPrefs.languageCode;
    return code.isEmpty ? 'en' : code;
  }

  /// Save language code locally
  Future<void> saveLanguageCode(String code) async {
    await _userPrefs.saveLanguageCode(code);
    _logger.fine('Language code saved locally: $code');
  }

  /// Get the user's voice preference from local storage
  Future<String> getVoice() async {
    final voice = _userPrefs.voice;
    return voice.isEmpty ? 'alloy' : voice;
  }

  /// Save voice preference locally
  Future<void> saveVoice(String voice) async {
    await _userPrefs.saveVoice(voice);
    _logger.fine('Voice saved locally: $voice');
  }

  /// Get audio output route preference (e.g., auto, none, bluetooth, speaker)
  Future<String> getAudioOutputRoute() async {
    return _userPrefs.audioOutputRoute;
  }

  /// Save audio output route preference
  Future<void> saveAudioOutputRoute(String route) async {
    await _userPrefs.saveAudioOutputRoute(route);
    _logger.fine('Audio output route saved locally: $route');
  }

  // ============================================================================
  // TUNE SETTINGS
  // ============================================================================

  /// Get tune prompt
  String getTunePrompt() => _userPrefs.tunePrompt;

  /// Save tune prompt
  Future<void> saveTunePrompt(String prompt) async {
    await _userPrefs.saveTunePrompt(prompt);
    _logger.fine('Tune prompt saved');
  }

  /// Get tune temperature
  int getTuneTemperature() => _userPrefs.tuneTemperature;

  /// Save tune temperature
  Future<void> saveTuneTemperature(int temperature) async {
    await _userPrefs.saveTuneTemperature(temperature);
    _logger.fine('Tune temperature saved: $temperature');
  }

  /// Get tune length
  int getTuneLength() => _userPrefs.tuneLength;

  /// Save tune length
  Future<void> saveTuneLength(int length) async {
    await _userPrefs.saveTuneLength(length);
    _logger.fine('Tune length saved: $length');
  }

  // ============================================================================
  // FEATURE FLAGS & PREFERENCES
  // ============================================================================

  /// Get text-to-speech preference
  bool getTextToSpeech() => _userPrefs.textToSpeech;

  /// Save text-to-speech preference
  Future<void> saveTextToSpeech(bool enabled) async {
    await _userPrefs.saveTextToSpeech(enabled);
    _logger.fine('Text-to-speech saved: $enabled');
  }

  /// Get promptless mode preference
  bool getPromptless() => _userPrefs.promptless;

  /// Save promptless mode preference
  Future<void> savePromptless(bool enabled) async {
    await _userPrefs.savePromptless(enabled);
    _logger.fine('Promptless mode saved: $enabled');
  }

  /// Get custom server preference
  bool getCustomServer() => _userPrefs.customServer;

  /// Save custom server preference
  Future<void> saveCustomServer(bool enabled) async {
    await _userPrefs.saveCustomServer(enabled);
    _logger.fine('Custom server saved: $enabled');
  }

  // ============================================================================
  // API CONFIGURATION
  // ============================================================================

  /// Get API endpoint
  String getApiEndpoint() => _userPrefs.apiEndpoint;

  /// Save API endpoint
  Future<void> saveApiEndpoint(String endpoint) async {
    await _userPrefs.saveApiEndpoint(endpoint);
    _logger.fine('API endpoint saved');
  }

  /// Get API header
  String getApiHeader() => _userPrefs.apiHeader;

  /// Save API header
  Future<void> saveApiHeader(String header) async {
    await _userPrefs.saveApiHeader(header);
    _logger.fine('API header saved');
  }

  /// Get API token
  String getApiToken() => _userPrefs.apiToken;

  /// Save API token
  Future<void> saveApiToken(String token) async {
    await _userPrefs.saveApiToken(token);
    _logger.fine('API token saved');
  }

  // ============================================================================
  // DEVICE PAIRING & MANAGEMENT
  // ============================================================================

  /// Get the currently paired device ID
  Future<String?> getPairedDevice() async {
    return await _userPrefs.getPairedDevice();
  }

  /// Set the paired device ID
  Future<void> setPairedDevice(String deviceId) async {
    await _userPrefs.savePairedDevice(deviceId);
    _logger.info('Paired device set: $deviceId');
  }

  /// Remove the paired device
  Future<void> removePairedDevice() async {
    await _userPrefs.removePairedDevice();
    _logger.info('Paired device removed');
  }

  /// Get device history
  Future<List<DeviceHistory>> getDeviceHistory() async {
    return await _userPrefs.getDeviceHistory();
  }

  /// Add or update a device in history
  Future<void> addDeviceHistory(DeviceHistory device) async {
    await _userPrefs.addOrUpdateDevice(device);
    _logger.info(
      'Device added/updated in history: ${device.name} (${device.id})',
    );
  }

  /// Remove a device from history
  Future<void> removeDeviceFromHistory(String deviceId) async {
    await _userPrefs.removeDevice(deviceId);
    _logger.info('Device removed from history: $deviceId');
  }

  /// Clear all device history
  Future<void> clearDeviceHistory() async {
    await _userPrefs.clearDeviceHistory();
    _logger.info('Device history cleared');
  }

  /// Get last connected device
  Future<String?> getLastConnectedDevice() async {
    return await _userPrefs.getLastConnectedDevice();
  }

  /// Save last connected device
  Future<void> saveLastConnectedDevice(String deviceId) async {
    await _userPrefs.saveLastConnectedDevice(deviceId);
    _logger.fine('Last connected device saved: $deviceId');
  }

  // ============================================================================
  // DEVICE ID STORAGE (LOCAL)
  // ============================================================================

  /// Get registered device IDs from local storage
  Future<List<String>> getRegisteredDeviceIds() async {
    try {
      final storage = AppStorage.instance;
      final raw = storage.getJsonList(StorageKeys.userDeviceIds);
      return raw?.cast<String>() ?? [];
    } catch (error) {
      _logger.warning('Error getting registered device IDs: $error');
      return [];
    }
  }

  /// Save registered device IDs to local storage
  Future<void> saveRegisteredDeviceIds(List<String> deviceIds) async {
    try {
      final storage = AppStorage.instance;
      await storage.setJsonList(StorageKeys.userDeviceIds, deviceIds);
      _logger.fine('Registered device IDs saved locally');
    } catch (error) {
      _logger.warning('Error saving registered device IDs: $error');
    }
  }

  /// Add a device ID to local storage
  Future<void> addRegisteredDeviceId(String deviceId) async {
    final deviceIds = await getRegisteredDeviceIds();
    if (!deviceIds.contains(deviceId)) {
      deviceIds.add(deviceId);
      await saveRegisteredDeviceIds(deviceIds);
      _logger.info('Device ID added to local storage: $deviceId');
    }
  }

  /// Remove a device ID from local storage
  Future<void> removeRegisteredDeviceId(String deviceId) async {
    final deviceIds = await getRegisteredDeviceIds();
    if (deviceIds.contains(deviceId)) {
      deviceIds.remove(deviceId);
      await saveRegisteredDeviceIds(deviceIds);
      _logger.info('Device ID removed from local storage: $deviceId');
    }
  }

  /// Load additional user preferences from local storage
  Future<Map<String, dynamic>> loadLocalPreferences() async {
    try {
      final storage = AppStorage.instance;

      return {
        'tunePrompt':
            storage.getString(StorageKeys.userTunePrompt) ?? getTunePrompt(),
        'tuneTemperature':
            storage.getInt(StorageKeys.userTuneTemperature) ??
            getTuneTemperature(),
        'tuneLength':
            storage.getInt(StorageKeys.userTuneLength) ?? getTuneLength(),
        'textToSpeech':
            storage.getBool(StorageKeys.userTextToSpeech) ?? getTextToSpeech(),
        'promptless':
            storage.getBool(StorageKeys.userPromptless) ?? getPromptless(),
        'customServer':
            storage.getBool(StorageKeys.userCustomServer) ?? getCustomServer(),
        'apiEndpoint':
            storage.getString(StorageKeys.userApiEndpoint) ?? getApiEndpoint(),
        'apiHeader':
            storage.getString(StorageKeys.userApiHeader) ?? getApiHeader(),
        'apiToken':
            storage.getString(StorageKeys.userApiToken) ?? getApiToken(),
      };
    } catch (error) {
      _logger.warning('Error loading local preferences: $error');
      return {};
    }
  }

  /// Save user preferences to local storage
  Future<void> saveLocalPreferences(Map<String, dynamic> preferences) async {
    try {
      final storage = AppStorage.instance;

      if (preferences.containsKey('tunePrompt')) {
        await storage.setString(
          StorageKeys.userTunePrompt,
          preferences['tunePrompt'] as String,
        );
      }
      if (preferences.containsKey('tuneTemperature')) {
        await storage.setInt(
          StorageKeys.userTuneTemperature,
          preferences['tuneTemperature'] as int,
        );
      }
      if (preferences.containsKey('tuneLength')) {
        await storage.setInt(
          StorageKeys.userTuneLength,
          preferences['tuneLength'] as int,
        );
      }
      if (preferences.containsKey('textToSpeech')) {
        await storage.setBool(
          StorageKeys.userTextToSpeech,
          preferences['textToSpeech'] as bool,
        );
      }
      if (preferences.containsKey('promptless')) {
        await storage.setBool(
          StorageKeys.userPromptless,
          preferences['promptless'] as bool,
        );
      }
      if (preferences.containsKey('customServer')) {
        await storage.setBool(
          StorageKeys.userCustomServer,
          preferences['customServer'] as bool,
        );
      }
      if (preferences.containsKey('apiEndpoint')) {
        await storage.setString(
          StorageKeys.userApiEndpoint,
          preferences['apiEndpoint'] as String,
        );
      }
      // apiHeader / apiToken are credentials: never kept in MMKV. The
      // profile from the server holds them.

      _logger.fine('Local preferences saved');
    } catch (error) {
      _logger.warning('Error saving local preferences: $error');
    }
  }

  // ============================================================================
  // UTILITY METHODS
  // ============================================================================

  /// Get formatted tune prompt (includes length instructions)
  String getFormattedTunePrompt() => _userPrefs.getTunePrompt();

  /// Export all user preferences as JSON
  Map<String, dynamic> exportPreferences() => _userPrefs.toJson();

  /// Clear all user preferences (for logout/account deletion)
  Future<void> clearAllPreferences() async {
    await _userPrefs.clear();
    _logger.info('All user preferences cleared');
  }
}
