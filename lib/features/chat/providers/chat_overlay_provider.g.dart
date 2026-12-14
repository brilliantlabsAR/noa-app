// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'chat_overlay_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Provider that manages the global chat overlay state

@ProviderFor(ChatOverlayNotifier)
final chatOverlayNotifierProvider = ChatOverlayNotifierProvider._();

/// Provider that manages the global chat overlay state
final class ChatOverlayNotifierProvider
    extends $NotifierProvider<ChatOverlayNotifier, ChatOverlayData> {
  /// Provider that manages the global chat overlay state
  ChatOverlayNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'chatOverlayNotifierProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$chatOverlayNotifierHash();

  @$internal
  @override
  ChatOverlayNotifier create() => ChatOverlayNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ChatOverlayData value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ChatOverlayData>(value),
    );
  }
}

String _$chatOverlayNotifierHash() =>
    r'187c9f796ba53e839da093b79c23fdfe52ce8408';

/// Provider that manages the global chat overlay state

abstract class _$ChatOverlayNotifier extends $Notifier<ChatOverlayData> {
  ChatOverlayData build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ChatOverlayData, ChatOverlayData>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ChatOverlayData, ChatOverlayData>,
              ChatOverlayData,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Narrow watch for widgets that only render the chat message list.
///
/// Also watches a content fingerprint so streaming upserts rebuild the list
/// even if a buggy path reused the same [List] instance.

@ProviderFor(chatOverlayMessages)
final chatOverlayMessagesProvider = ChatOverlayMessagesProvider._();

/// Narrow watch for widgets that only render the chat message list.
///
/// Also watches a content fingerprint so streaming upserts rebuild the list
/// even if a buggy path reused the same [List] instance.

final class ChatOverlayMessagesProvider
    extends
        $FunctionalProvider<
          List<ChatMessage>,
          List<ChatMessage>,
          List<ChatMessage>
        >
    with $Provider<List<ChatMessage>> {
  /// Narrow watch for widgets that only render the chat message list.
  ///
  /// Also watches a content fingerprint so streaming upserts rebuild the list
  /// even if a buggy path reused the same [List] instance.
  ChatOverlayMessagesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'chatOverlayMessagesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$chatOverlayMessagesHash();

  @$internal
  @override
  $ProviderElement<List<ChatMessage>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  List<ChatMessage> create(Ref ref) {
    return chatOverlayMessages(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<ChatMessage> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<ChatMessage>>(value),
    );
  }
}

String _$chatOverlayMessagesHash() =>
    r'03b9af208b8a8a0614b82b122064bcbef10eb576';

@ProviderFor(chatOverlayUiState)
final chatOverlayUiStateProvider = ChatOverlayUiStateProvider._();

final class ChatOverlayUiStateProvider
    extends
        $FunctionalProvider<
          ChatOverlayState,
          ChatOverlayState,
          ChatOverlayState
        >
    with $Provider<ChatOverlayState> {
  ChatOverlayUiStateProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'chatOverlayUiStateProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$chatOverlayUiStateHash();

  @$internal
  @override
  $ProviderElement<ChatOverlayState> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ChatOverlayState create(Ref ref) {
    return chatOverlayUiState(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ChatOverlayState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ChatOverlayState>(value),
    );
  }
}

String _$chatOverlayUiStateHash() =>
    r'8f81e15e95c2398fa9876b42c842db4db467b001';

@ProviderFor(chatOverlayV3State)
final chatOverlayV3StateProvider = ChatOverlayV3StateProvider._();

final class ChatOverlayV3StateProvider
    extends $FunctionalProvider<GenesisV3State, GenesisV3State, GenesisV3State>
    with $Provider<GenesisV3State> {
  ChatOverlayV3StateProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'chatOverlayV3StateProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$chatOverlayV3StateHash();

  @$internal
  @override
  $ProviderElement<GenesisV3State> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  GenesisV3State create(Ref ref) {
    return chatOverlayV3State(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(GenesisV3State value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<GenesisV3State>(value),
    );
  }
}

String _$chatOverlayV3StateHash() =>
    r'd40e4e8b71b0228b34a8ec45bf6f62a68fcfa8fa';

@ProviderFor(chatOverlayDisplayedEmbryoStage)
final chatOverlayDisplayedEmbryoStageProvider =
    ChatOverlayDisplayedEmbryoStageProvider._();

final class ChatOverlayDisplayedEmbryoStageProvider
    extends $FunctionalProvider<int, int, int>
    with $Provider<int> {
  ChatOverlayDisplayedEmbryoStageProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'chatOverlayDisplayedEmbryoStageProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$chatOverlayDisplayedEmbryoStageHash();

  @$internal
  @override
  $ProviderElement<int> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  int create(Ref ref) {
    return chatOverlayDisplayedEmbryoStage(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(int value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<int>(value),
    );
  }
}

String _$chatOverlayDisplayedEmbryoStageHash() =>
    r'bca27c13c57946a4fb3a4a99400a5064b206290c';

@ProviderFor(chatOverlayShowingQuestionnaire)
final chatOverlayShowingQuestionnaireProvider =
    ChatOverlayShowingQuestionnaireProvider._();

final class ChatOverlayShowingQuestionnaireProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  ChatOverlayShowingQuestionnaireProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'chatOverlayShowingQuestionnaireProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$chatOverlayShowingQuestionnaireHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return chatOverlayShowingQuestionnaire(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$chatOverlayShowingQuestionnaireHash() =>
    r'b5645c005d4777981528496ea9145cdd25ed7e24';

@ProviderFor(chatOverlayPendingGenesisCheck)
final chatOverlayPendingGenesisCheckProvider =
    ChatOverlayPendingGenesisCheckProvider._();

final class ChatOverlayPendingGenesisCheckProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  ChatOverlayPendingGenesisCheckProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'chatOverlayPendingGenesisCheckProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$chatOverlayPendingGenesisCheckHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return chatOverlayPendingGenesisCheck(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$chatOverlayPendingGenesisCheckHash() =>
    r'94420889b28dda6800adcf1457949a861f98299b';

@ProviderFor(chatOverlayCinematicText)
final chatOverlayCinematicTextProvider = ChatOverlayCinematicTextProvider._();

final class ChatOverlayCinematicTextProvider
    extends $FunctionalProvider<String?, String?, String?>
    with $Provider<String?> {
  ChatOverlayCinematicTextProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'chatOverlayCinematicTextProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$chatOverlayCinematicTextHash();

  @$internal
  @override
  $ProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String? create(Ref ref) {
    return chatOverlayCinematicText(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String?>(value),
    );
  }
}

String _$chatOverlayCinematicTextHash() =>
    r'0a3f665941575bd396477cf7c44c0934b3e78f66';

@ProviderFor(chatOverlayIsExpanded)
final chatOverlayIsExpandedProvider = ChatOverlayIsExpandedProvider._();

final class ChatOverlayIsExpandedProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  ChatOverlayIsExpandedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'chatOverlayIsExpandedProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$chatOverlayIsExpandedHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return chatOverlayIsExpanded(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$chatOverlayIsExpandedHash() =>
    r'bf19128cb07aed0b379f090ba8b16c5f4a188c56';
