import 'package:flutter/foundation.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:go_router/go_router.dart';
import 'package:noa/core/providers/router_provider.dart';
import 'package:noa/features/overlay/providers/overlay_controllers_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:logging/logging.dart';

part 'modal_layer_provider.freezed.dart';
part 'modal_layer_provider.g.dart';

final _log = Logger('ModalLayer');

/// Modal types supported by the GlobalModalLayer
enum ModalType { bluetooth, permissions, error, loading }

/// Priority levels for modal display enforcement
enum ModalPriority {
  critical, // permissions
  high, // bluetooth
  medium, // error
  low, // loading
}

/// Extension to get priority from modal type
extension ModalTypeExtension on ModalType {
  ModalPriority get priority {
    switch (this) {
      case ModalType.permissions:
        return ModalPriority.critical;
      case ModalType.bluetooth:
        return ModalPriority.high;
      case ModalType.error:
        return ModalPriority.medium;
      case ModalType.loading:
        return ModalPriority.low;
    }
  }
}

/// State for the GlobalModalLayer
@freezed
sealed class ModalLayerState with _$ModalLayerState {
  const factory ModalLayerState({
    /// Currently active modal type (null if no modal shown)
    ModalType? activeModal,

    /// Data payload for the current modal
    @Default({}) Map<String, dynamic> data,

    /// Whether the current modal can be dismissed
    @Default(true) bool dismissible,

    /// Priority of the current modal
    ModalPriority? priority,
  }) = _ModalLayerState;

  const ModalLayerState._();

  /// Check if a modal is currently visible
  bool get hasActiveModal => activeModal != null;

  /// Check if a new modal can interrupt the current one
  bool canInterrupt(ModalPriority newPriority) {
    if (!hasActiveModal) {
      return true;
    }
    if (priority == null) {
      return true;
    }
    return newPriority.index >= priority!.index;
  }
}

/// Provider for managing blocking modals with priority enforcement
@Riverpod(keepAlive: true)
class ModalLayer extends _$ModalLayer {
  GoRouter? _router;

  @override
  ModalLayerState build() {
    // Set up router listener for auto-dismiss on navigation
    _setupRouterListener();

    // Clean up on dispose
    ref.onDispose(() {
      _cleanupRouterListener();
    });

    return const ModalLayerState();
  }

  /// Set up router listener to auto-dismiss modals on navigation
  void _setupRouterListener() {
    try {
      _router = ref.read(goRouterProvider);
      _router?.routeInformationProvider.addListener(_onRouteChanged);
    } catch (e) {
      _log.warning('Failed to set up router listener: $e');
    }
  }

  /// Clean up router listener
  void _cleanupRouterListener() {
    try {
      _router?.routeInformationProvider.removeListener(_onRouteChanged);
    } catch (e) {
      _log.warning('Failed to clean up router listener: $e');
    }
  }

  /// Handle route changes - auto-dismiss dismissible modals
  void _onRouteChanged() {
    if (state.hasActiveModal && state.dismissible) {
      hide();
    }
  }

  /// Show a modal with priority checking
  void _showModal(
    ModalType type, {
    Map<String, dynamic> data = const {},
    bool dismissible = true,
  }) {
    final newPriority = type.priority;

    // Check if the new modal can interrupt the current one
    if (!state.canInterrupt(newPriority)) {
      _log.fine(
        'Cannot show $type modal - '
        'current ${state.activeModal} has higher priority',
      );
      return;
    }

    state = ModalLayerState(
      activeModal: type,
      data: data,
      dismissible: dismissible,
      priority: newPriority,
    );
    _log.fine(
      'State updated to show $type modal, hasActiveModal=${state.hasActiveModal}',
    );

    // Automatically show the OverlayPortal
    ref.read(modalControllerProvider).show();
    _log.fine('Called modalController.show()');
  }

  /// Show bluetooth modal
  void showBluetoothModal({
    Map<String, dynamic> data = const {},
    bool dismissible = true,
  }) {
    _showModal(ModalType.bluetooth, data: data, dismissible: dismissible);
  }

  /// Show error modal
  void showError({
    required String message,
    String? title,
    Map<String, dynamic> additionalData = const {},
    bool dismissible = true,
  }) {
    _showModal(
      ModalType.error,
      data: {'message': message, 'title': title, ...additionalData},
      dismissible: dismissible,
    );
  }

  /// Show loading modal
  void showLoading({
    String? message,
    Map<String, dynamic> data = const {},
    bool dismissible = false,
  }) {
    _showModal(
      ModalType.loading,
      data: {'message': ?message, ...data},
      dismissible: dismissible,
    );
  }

  /// Hide the current modal
  void hide() {
    if (state.hasActiveModal) {
      state = const ModalLayerState();

      // Automatically hide the OverlayPortal
      ref.read(modalControllerProvider).hide();
    }
  }

  /// Force hide - dismisses even non-dismissible modals
  void forceHide() {
    state = const ModalLayerState();

    // Automatically hide the OverlayPortal
    ref.read(modalControllerProvider).hide();
  }

  /// Update modal data without changing the type
  void updateData(Map<String, dynamic> newData) {
    if (state.hasActiveModal) {
      state = state.copyWith(data: newData);
    }
  }

  /// Merge new data into existing modal data
  void mergeData(Map<String, dynamic> additionalData) {
    if (state.hasActiveModal) {
      state = state.copyWith(data: {...state.data, ...additionalData});
    }
  }
}
