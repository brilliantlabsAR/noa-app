import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where an install from the store has got to. Install is one server copy
/// then one fetch of the steps, so these real stages drive the progress bar
/// (there is no byte count to show a true percent).
enum StoreInstallStage {
  /// The server is copying the app into the user's library.
  adding,

  /// Copied; the phone is fetching its steps.
  fetchingSteps,

  /// In the library.
  done;

  /// How full the progress bar should be at this stage.
  double get progress => switch (this) {
    StoreInstallStage.adding => 0.6,
    StoreInstallStage.fetchingSteps => 0.9,
    StoreInstallStage.done => 1.0,
  };

  String get label => switch (this) {
    StoreInstallStage.adding => 'Adding…',
    StoreInstallStage.fetchingSteps => 'Getting steps…',
    StoreInstallStage.done => 'Added',
  };
}

/// Installs in progress, by store program id.
class StoreInstallNotifier extends Notifier<Map<String, StoreInstallStage>> {
  @override
  Map<String, StoreInstallStage> build() => const {};

  void set(String storeProgramId, StoreInstallStage stage) {
    state = {...state, storeProgramId: stage};
  }

  void clear(String storeProgramId) {
    if (!state.containsKey(storeProgramId)) {
      return;
    }
    state = Map.of(state)..remove(storeProgramId);
  }
}

final storeInstallProvider =
    NotifierProvider<StoreInstallNotifier, Map<String, StoreInstallStage>>(
      StoreInstallNotifier.new,
    );

/// The library copy just installed, so Library can point it out once.
class RecentlyInstalledNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String programId) {
    state = programId;
  }

  void clear() {
    state = null;
  }
}

final recentlyInstalledProgramProvider =
    NotifierProvider<RecentlyInstalledNotifier, String?>(
      RecentlyInstalledNotifier.new,
    );
