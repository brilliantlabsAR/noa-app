import 'dart:convert';

/// Single local JSON blob per user (device-local MMKV via [AppStorage]).
///
/// When [getProfile] exposes tutorial / walkthrough progress, merge server
/// fields via [applyServerPatch] and persist — users can resume the correct
/// stage after kill + re-login once the backend is wired.
class OnboardingProgressRecord {
  static const int latestSchemaVersion = 1;

  /// Schema version saved on disk — bump when fields change shape.
  final int schemaVersion;
  final NoaTutorialPersistSlice noaTutorial;
  final PostTabWalkthroughPersistSlice postTabWalkthrough;
  final OnboardingJourneyPersistSlice journey;

  /// Reserved for backend: coarse stage id from getProfile (e.g. `noa_bubble`, `worlds_walkthrough`).
  final String? serverStageKey;

  /// Reserved for optimistic locking / reconciliation with server payloads.
  final int? serverRevision;

  const OnboardingProgressRecord({
    this.schemaVersion = latestSchemaVersion,
    required this.noaTutorial,
    required this.postTabWalkthrough,
    this.journey = const OnboardingJourneyPersistSlice(),
    this.serverStageKey,
    this.serverRevision,
  });

  factory OnboardingProgressRecord.fresh() => OnboardingProgressRecord(
    schemaVersion: latestSchemaVersion,
    noaTutorial: NoaTutorialPersistSlice.fresh(),
    postTabWalkthrough: PostTabWalkthroughPersistSlice.fresh(),
    journey: const OnboardingJourneyPersistSlice(),
  );

  OnboardingProgressRecord copyWith({
    int? schemaVersion,
    NoaTutorialPersistSlice? noaTutorial,
    PostTabWalkthroughPersistSlice? postTabWalkthrough,
    OnboardingJourneyPersistSlice? journey,
    String? serverStageKey,
    bool clearServerStageKey = false,
    int? serverRevision,
    bool clearServerRevision = false,
  }) {
    return OnboardingProgressRecord(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      noaTutorial: noaTutorial ?? this.noaTutorial,
      postTabWalkthrough: postTabWalkthrough ?? this.postTabWalkthrough,
      journey: journey ?? this.journey,
      serverStageKey: clearServerStageKey
          ? null
          : (serverStageKey ?? this.serverStageKey),
      serverRevision: clearServerRevision
          ? null
          : (serverRevision ?? this.serverRevision),
    );
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'noaTutorial': noaTutorial.toJson(),
    'postTabWalkthrough': postTabWalkthrough.toJson(),
    'journey': journey.toJson(),
    if (serverStageKey != null) 'serverStageKey': serverStageKey,
    if (serverRevision != null) 'serverRevision': serverRevision,
  };

  factory OnboardingProgressRecord.fromJson(Map<String, dynamic> json) {
    final v = json['schemaVersion'] as int? ?? 1;
    return OnboardingProgressRecord(
      schemaVersion: v,
      noaTutorial: NoaTutorialPersistSlice.fromJson(
        json['noaTutorial'] as Map<String, dynamic>?,
      ),
      postTabWalkthrough: PostTabWalkthroughPersistSlice.fromJson(
        json['postTabWalkthrough'] as Map<String, dynamic>?,
      ),
      journey: OnboardingJourneyPersistSlice.fromJson(
        json['journey'] as Map<String, dynamic>?,
      ),
      serverStageKey: json['serverStageKey'] as String?,
      serverRevision: json['serverRevision'] as int?,
    );
  }

  static String encode(OnboardingProgressRecord r) => jsonEncode(r.toJson());

  static OnboardingProgressRecord decode(String raw) =>
      OnboardingProgressRecord.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );

  /// Placeholder for getProfile-driven updates. Replace body when API is ready.
  OnboardingProgressRecord applyServerPatch(Map<String, dynamic>? remote) {
    if (remote == null || remote.isEmpty) {
      return this;
    }
    final stage = remote['stage'] as String?;
    final rev = remote['revision'] as int?;
    return copyWith(serverStageKey: stage, serverRevision: rev);
  }
}

// ---------------------------------------------------------------------------
// Noa tutorial slice (indices align with [NoaTutorialStep].index on client)
// ---------------------------------------------------------------------------

class NoaTutorialPersistSlice {
  final int? currentStepIndex;
  final List<int> completedStepIndices;
  final bool isActive;

  /// True after the user has successfully finished the VAS Phase-2 model step
  /// (download / load) at least once — used to avoid rewinding to BLE scan
  /// on relaunch when models are already on disk.
  final bool phase2ModelsEverReady;

  /// Halo scan/pair failures — kill/relaunch keeps the phone-mode escape.
  final int haloConnectFailCount;

  const NoaTutorialPersistSlice({
    this.currentStepIndex,
    this.completedStepIndices = const [],
    this.isActive = false,
    this.phase2ModelsEverReady = false,
    this.haloConnectFailCount = 0,
  });

  factory NoaTutorialPersistSlice.fresh() => const NoaTutorialPersistSlice();

  Map<String, dynamic> toJson() => {
    'currentStep': currentStepIndex,
    'completed': completedStepIndices,
    'isActive': isActive,
    'phase2ModelsEverReady': phase2ModelsEverReady,
    'haloConnectFailCount': haloConnectFailCount,
  };

  factory NoaTutorialPersistSlice.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const NoaTutorialPersistSlice();
    }
    final completed =
        (json['completed'] as List<dynamic>?)
            ?.map((e) => e as int)
            .where((e) => e >= 0)
            .toList() ??
        [];
    return NoaTutorialPersistSlice(
      currentStepIndex: json['currentStep'] as int?,
      completedStepIndices: completed,
      isActive: json['isActive'] as bool? ?? false,
      phase2ModelsEverReady: json['phase2ModelsEverReady'] as bool? ?? false,
      haloConnectFailCount: json['haloConnectFailCount'] as int? ?? 0,
    );
  }
}

// ---------------------------------------------------------------------------
// Post-tab (Worlds / MiniApps) slice — [flowIndex] matches enum .index in provider
// ---------------------------------------------------------------------------

class PostTabWalkthroughPersistSlice {
  final bool worldCoachDone;
  final bool miniCoachDone;
  final bool worldInviteCleared;
  final bool miniInviteCleared;

  /// Post-hatch Attributes coach finished (or skipped).
  final bool attributesCoachDone;
  final int? flowIndex;

  const PostTabWalkthroughPersistSlice({
    this.worldCoachDone = false,
    this.miniCoachDone = false,
    this.worldInviteCleared = false,
    this.miniInviteCleared = false,
    this.attributesCoachDone = false,
    this.flowIndex,
  });

  factory PostTabWalkthroughPersistSlice.fresh() =>
      const PostTabWalkthroughPersistSlice();

  Map<String, dynamic> toJson() => {
    'worldCoachDone': worldCoachDone,
    'miniCoachDone': miniCoachDone,
    'worldInviteCleared': worldInviteCleared,
    'miniInviteCleared': miniInviteCleared,
    'attributesCoachDone': attributesCoachDone,
    if (flowIndex != null) 'flowIndex': flowIndex,
  };

  factory PostTabWalkthroughPersistSlice.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const PostTabWalkthroughPersistSlice();
    }
    return PostTabWalkthroughPersistSlice(
      worldCoachDone: json['worldCoachDone'] as bool? ?? false,
      miniCoachDone: json['miniCoachDone'] as bool? ?? false,
      worldInviteCleared: json['worldInviteCleared'] as bool? ?? false,
      miniInviteCleared: json['miniInviteCleared'] as bool? ?? false,
      attributesCoachDone: json['attributesCoachDone'] as bool? ?? false,
      flowIndex: json['flowIndex'] as int?,
    );
  }
}

class OnboardingJourneyPersistSlice {
  final String track;
  final String step;
  final List<String> skipped;
  final Map<String, int> attempts;
  final bool openSettingsCompleted;

  const OnboardingJourneyPersistSlice({
    this.track = 'undecided',
    this.step = 'haveHalo',
    this.skipped = const [],
    this.attempts = const {},
    this.openSettingsCompleted = false,
  });

  Map<String, dynamic> toJson() => {
    'track': track,
    'step': step,
    'skipped': skipped,
    'attempts': attempts,
    'openSettingsCompleted': openSettingsCompleted,
  };

  factory OnboardingJourneyPersistSlice.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const OnboardingJourneyPersistSlice();
    }
    final rawAttempts = json['attempts'];
    final attempts = <String, int>{};
    if (rawAttempts is Map) {
      for (final entry in rawAttempts.entries) {
        final value = entry.value;
        if (value is int) {
          attempts[entry.key.toString()] = value;
        }
      }
    }
    return OnboardingJourneyPersistSlice(
      track: json['track'] as String? ?? 'undecided',
      step: json['step'] as String? ?? 'haveHalo',
      skipped:
          (json['skipped'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      attempts: attempts,
      openSettingsCompleted: json['openSettingsCompleted'] as bool? ?? false,
    );
  }
}
