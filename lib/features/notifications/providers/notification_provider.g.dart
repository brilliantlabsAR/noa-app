// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'notification_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(notificationService)
final notificationServiceProvider = NotificationServiceProvider._();

final class NotificationServiceProvider
    extends
        $FunctionalProvider<
          NotificationService,
          NotificationService,
          NotificationService
        >
    with $Provider<NotificationService> {
  NotificationServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'notificationServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$notificationServiceHash();

  @$internal
  @override
  $ProviderElement<NotificationService> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  NotificationService create(Ref ref) {
    return notificationService(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(NotificationService value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<NotificationService>(value),
    );
  }
}

String _$notificationServiceHash() =>
    r'd676e718dbc8102566f2b4005442da52ee8fa0ce';

/// Session-local in-app notification rows fed by WS / FCM only — there is no
/// inbox screen and no `GET /api/notifications/`; game and chat flows read
/// [items] for challenge / invite state.

@ProviderFor(NotificationsList)
final notificationsListProvider = NotificationsListProvider._();

/// Session-local in-app notification rows fed by WS / FCM only — there is no
/// inbox screen and no `GET /api/notifications/`; game and chat flows read
/// [items] for challenge / invite state.
final class NotificationsListProvider
    extends $NotifierProvider<NotificationsList, NotificationsListState> {
  /// Session-local in-app notification rows fed by WS / FCM only — there is no
  /// inbox screen and no `GET /api/notifications/`; game and chat flows read
  /// [items] for challenge / invite state.
  NotificationsListProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'notificationsListProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$notificationsListHash();

  @$internal
  @override
  NotificationsList create() => NotificationsList();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(NotificationsListState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<NotificationsListState>(value),
    );
  }
}

String _$notificationsListHash() => r'3883d013a43c9ba30e812090dd71d6167707783d';

/// Session-local in-app notification rows fed by WS / FCM only — there is no
/// inbox screen and no `GET /api/notifications/`; game and chat flows read
/// [items] for challenge / invite state.

abstract class _$NotificationsList extends $Notifier<NotificationsListState> {
  NotificationsListState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<NotificationsListState, NotificationsListState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<NotificationsListState, NotificationsListState>,
              NotificationsListState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

@ProviderFor(LocallyDismissedNotifications)
final locallyDismissedNotificationsProvider =
    LocallyDismissedNotificationsProvider._();

final class LocallyDismissedNotificationsProvider
    extends $NotifierProvider<LocallyDismissedNotifications, Set<String>> {
  LocallyDismissedNotificationsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'locallyDismissedNotificationsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$locallyDismissedNotificationsHash();

  @$internal
  @override
  LocallyDismissedNotifications create() => LocallyDismissedNotifications();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Set<String> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Set<String>>(value),
    );
  }
}

String _$locallyDismissedNotificationsHash() =>
    r'a1e141ba2c4479ab28a837c99e3c5a24679bde3c';

abstract class _$LocallyDismissedNotifications extends $Notifier<Set<String>> {
  Set<String> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<Set<String>, Set<String>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<Set<String>, Set<String>>,
              Set<String>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
