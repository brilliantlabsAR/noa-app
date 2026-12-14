import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reactive flag for Halo ↔ Phone mode transitions (UI + guards).
class DeviceModeSwitchInProgress extends Notifier<bool> {
  @override
  bool build() => false;

  void setInProgress(bool inProgress) {
    state = inProgress;
  }
}

final deviceModeSwitchInProgressProvider =
    NotifierProvider<DeviceModeSwitchInProgress, bool>(
      DeviceModeSwitchInProgress.new,
    );

/// Global mutex for LiveKit/VAS during mode switch (no [Ref] required).
bool _deviceModeSwitchInProgress = false;

bool isDeviceModeSwitchInProgress() => _deviceModeSwitchInProgress;

void setDeviceModeSwitchInProgress(bool inProgress) {
  _deviceModeSwitchInProgress = inProgress;
}
