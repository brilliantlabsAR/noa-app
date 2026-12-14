// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'home_notification_stack.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Collapse helper for callers that still invoke [collapse] before opening
/// overlays (Genesis / PvP). The home bubble is chat-only — it does not expand
/// into an inbox list ([ChatOverlayNotifier.expandOverlay] owns chat expand).

@ProviderFor(NotificationStackExpanded)
final notificationStackExpandedProvider = NotificationStackExpandedProvider._();

/// Collapse helper for callers that still invoke [collapse] before opening
/// overlays (Genesis / PvP). The home bubble is chat-only — it does not expand
/// into an inbox list ([ChatOverlayNotifier.expandOverlay] owns chat expand).
final class NotificationStackExpandedProvider
    extends $NotifierProvider<NotificationStackExpanded, bool> {
  /// Collapse helper for callers that still invoke [collapse] before opening
  /// overlays (Genesis / PvP). The home bubble is chat-only — it does not expand
  /// into an inbox list ([ChatOverlayNotifier.expandOverlay] owns chat expand).
  NotificationStackExpandedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'notificationStackExpandedProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$notificationStackExpandedHash();

  @$internal
  @override
  NotificationStackExpanded create() => NotificationStackExpanded();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$notificationStackExpandedHash() =>
    r'358e23b59cf8076718834b019eaa18f2fdd160aa';

/// Collapse helper for callers that still invoke [collapse] before opening
/// overlays (Genesis / PvP). The home bubble is chat-only — it does not expand
/// into an inbox list ([ChatOverlayNotifier.expandOverlay] owns chat expand).

abstract class _$NotificationStackExpanded extends $Notifier<bool> {
  bool build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<bool, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool, bool>,
              bool,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Item shown in the collapsed home bubble (tutorial or genesis).

@ProviderFor(collapsedBubbleDisplayItem)
final collapsedBubbleDisplayItemProvider =
    CollapsedBubbleDisplayItemProvider._();

/// Item shown in the collapsed home bubble (tutorial or genesis).

final class CollapsedBubbleDisplayItemProvider
    extends $FunctionalProvider<StackItem?, StackItem?, StackItem?>
    with $Provider<StackItem?> {
  /// Item shown in the collapsed home bubble (tutorial or genesis).
  CollapsedBubbleDisplayItemProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'collapsedBubbleDisplayItemProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$collapsedBubbleDisplayItemHash();

  @$internal
  @override
  $ProviderElement<StackItem?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  StackItem? create(Ref ref) {
    return collapsedBubbleDisplayItem(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(StackItem? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<StackItem?>(value),
    );
  }
}

String _$collapsedBubbleDisplayItemHash() =>
    r'1b510735e3a816bc2f3400a9f687a936c6c04580';

/// Pre-computed stack items for the collapsed chat / onboarding bubble.

@ProviderFor(notificationStackItems)
final notificationStackItemsProvider = NotificationStackItemsProvider._();

/// Pre-computed stack items for the collapsed chat / onboarding bubble.

final class NotificationStackItemsProvider
    extends
        $FunctionalProvider<List<StackItem>, List<StackItem>, List<StackItem>>
    with $Provider<List<StackItem>> {
  /// Pre-computed stack items for the collapsed chat / onboarding bubble.
  NotificationStackItemsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'notificationStackItemsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$notificationStackItemsHash();

  @$internal
  @override
  $ProviderElement<List<StackItem>> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  List<StackItem> create(Ref ref) {
    return notificationStackItems(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<StackItem> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<StackItem>>(value),
    );
  }
}

String _$notificationStackItemsHash() =>
    r'd4b2a33e629a501e1a4bfaa855de84cd4eaf5f91';
