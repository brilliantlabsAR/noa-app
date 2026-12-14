import 'package:flutter/foundation.dart';

class NoaUser {
  // Core identity fields
  late String email;
  String? username; // New - nullable for existing users
  String? fullName; // New - nullable for existing users
  Map<String, dynamic>? statsJson; // New - nullable for existing users
  List<String>? deviceIds; // New - list of registered device IDs for anti-theft

  // NOA API fields
  late String plan;
  late String languageCode;
  late String voice;

  // Additional tune/preference properties
  late String tunePrompt;
  late int tuneTemperature;
  late int tuneLength;
  late bool textToSpeech;
  late bool promptless;
  late bool customServer;
  late String apiEndpoint;
  late String apiHeader;
  late String apiToken;

  // Profile-owned fields
  String? profileUserId;
  bool emailVerified; // Email verification status
  String? phone; // Phone number
  bool phoneVerified; // Phone verification status
  List<String> labels; // API labels array
  bool isActive; // Account status
  DateTime? registrationDate; // Registration timestamp

  // Sync metadata fields
  DateTime? lastNoaSync; // Last successful sync with NOA API
  DateTime? lastProfileSyncAt;
  bool hasPendingChanges; // Has changes needing sync

  NoaUser({
    String? email,
    this.username,
    this.fullName,
    this.statsJson,
    this.deviceIds,
    String? plan,
    String? languageCode,
    String? voice,
    String? tunePrompt,
    int? tuneTemperature,
    int? tuneLength,
    bool? textToSpeech,
    bool? promptless,
    bool? customServer,
    String? apiEndpoint,
    String? apiHeader,
    String? apiToken,
    // API fields
    this.profileUserId,
    bool? emailVerified,
    this.phone,
    bool? phoneVerified,
    List<String>? labels,
    bool? isActive,
    this.registrationDate,
    // Sync metadata
    this.lastNoaSync,
    this.lastProfileSyncAt,
    bool? hasPendingChanges,
  }) : emailVerified = emailVerified ?? false,
       phoneVerified = phoneVerified ?? false,
       labels = labels ?? [],
       isActive = isActive ?? true,
       hasPendingChanges = hasPendingChanges ?? false {
    this.email = email ?? "Not logged in";
    this.plan = plan ?? "";
    this.languageCode = languageCode ?? "Not set";
    this.voice = voice ?? "Not set";
    this.tunePrompt = tunePrompt ?? "";
    this.tuneTemperature = tuneTemperature ?? 50;
    this.tuneLength = tuneLength ?? 2;
    this.textToSpeech = textToSpeech ?? false;
    this.promptless = promptless ?? false;
    this.customServer = customServer ?? false;
    this.apiEndpoint = apiEndpoint ?? "";
    this.apiHeader = apiHeader ?? "";
    this.apiToken = apiToken ?? "";
  }

  /// Check if fully authenticated with the Django API profile.
  bool get isFullyAuthenticated =>
      email.isNotEmpty && profileUserId != null && lastNoaSync != null;

  /// Check if profile data needs refresh (>5 minutes old).
  bool get needsRefresh {
    final now = DateTime.now();
    return lastNoaSync == null ||
        now.difference(lastNoaSync!) > const Duration(minutes: 5);
  }

  /// Create a copy of this NoaUser with modified fields
  NoaUser copyWith({
    String? email,
    String? username,
    String? fullName,
    Map<String, dynamic>? statsJson,
    List<String>? deviceIds,
    String? plan,
    String? languageCode,
    String? voice,
    String? tunePrompt,
    int? tuneTemperature,
    int? tuneLength,
    bool? textToSpeech,
    bool? promptless,
    bool? customServer,
    String? apiEndpoint,
    String? apiHeader,
    String? apiToken,
    String? profileUserId,
    bool? emailVerified,
    String? phone,
    bool? phoneVerified,
    List<String>? labels,
    bool? isActive,
    DateTime? registrationDate,
    DateTime? lastNoaSync,
    DateTime? lastProfileSyncAt,
    bool? hasPendingChanges,
  }) {
    return NoaUser(
      email: email ?? this.email,
      username: username ?? this.username,
      fullName: fullName ?? this.fullName,
      statsJson: statsJson ?? this.statsJson,
      deviceIds: deviceIds ?? this.deviceIds,
      plan: plan ?? this.plan,
      languageCode: languageCode ?? this.languageCode,
      voice: voice ?? this.voice,
      tunePrompt: tunePrompt ?? this.tunePrompt,
      tuneTemperature: tuneTemperature ?? this.tuneTemperature,
      tuneLength: tuneLength ?? this.tuneLength,
      textToSpeech: textToSpeech ?? this.textToSpeech,
      promptless: promptless ?? this.promptless,
      customServer: customServer ?? this.customServer,
      apiEndpoint: apiEndpoint ?? this.apiEndpoint,
      apiHeader: apiHeader ?? this.apiHeader,
      apiToken: apiToken ?? this.apiToken,
      profileUserId: profileUserId ?? this.profileUserId,
      emailVerified: emailVerified ?? this.emailVerified,
      phone: phone ?? this.phone,
      phoneVerified: phoneVerified ?? this.phoneVerified,
      labels: labels ?? this.labels,
      isActive: isActive ?? this.isActive,
      registrationDate: registrationDate ?? this.registrationDate,
      lastNoaSync: lastNoaSync ?? this.lastNoaSync,
      lastProfileSyncAt: lastProfileSyncAt ?? this.lastProfileSyncAt,
      hasPendingChanges: hasPendingChanges ?? this.hasPendingChanges,
    );
  }
}

// Noa messaging class
enum NoaRole {
  system('system'),
  user('user'),
  noa('noa');

  const NoaRole(this.value);
  final String value;
}

class ConnectionDetails {
  final String serverUrl;
  final String roomName;
  final String participantName;
  final String participantToken;
  final String agentName;

  ConnectionDetails({
    required this.serverUrl,
    required this.roomName,
    required this.participantName,
    required this.participantToken,
    this.agentName = '',
  });

  factory ConnectionDetails.fromJson(Map<String, dynamic> json) {
    return ConnectionDetails(
      serverUrl: json['serverUrl'],
      roomName: json['roomName'],
      participantName: json['participantName'],
      participantToken: json['participantToken'],
      agentName: json['agentName'] as String? ?? '',
    );
  }
}

class NoaMessage {
  String message;
  NoaRole from;
  DateTime time;
  Uint8List? image;
  bool exclude = false;
  bool topicChanged = false;

  NoaMessage({
    required this.message,
    required this.from,
    required this.time,
    this.image,
    this.exclude = false,
    this.topicChanged = false,
  });

  Map<String, dynamic> toJson() {
    return {
      "role": from == NoaRole.noa ? "assistant" : "user",
      "content": message,
    };
  }
}
