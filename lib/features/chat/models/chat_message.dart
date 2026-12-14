import 'package:noa/core/utils/unique_id.dart';
import 'package:noa/features/programs/providers/ai_suggestions_provider.dart';
import 'package:noa/features/programs/simple/components/node_models.dart';

/// Message types for visual content support
enum MessageType {
  text, // Standard text message
  nodeCard, // Single node card display
  nodeCards, // Multiple node cards (AI suggestions)
  image, // Picture Noa sent for the turn (noa.event `image`)
}

/// Metadata structure for node card messages
class NodeCardMetadata {
  final String? programId;
  final String? targetNodeId;
  final NodeDisplayInfo? nodeInfo;
  final List<AiSuggestion>? suggestions;
  final String? context;

  const NodeCardMetadata({
    this.programId,
    this.targetNodeId,
    this.nodeInfo,
    this.suggestions,
    this.context,
  });

  Map<String, dynamic> toJson() {
    return {
      'programId': programId,
      'targetNodeId': targetNodeId,
      'nodeInfo': nodeInfo != null
          ? {
              'idName': nodeInfo!.idName,
              'displayName': nodeInfo!.displayName,
              'description': nodeInfo!.description,
              'category': nodeInfo!.category.name,
              'tags': nodeInfo!.tags,
              'isAdvanced': nodeInfo!.isAdvanced,
              'isExperimental': nodeInfo!.isExperimental,
            }
          : null,
      'suggestions': suggestions
          ?.map(
            (s) => {
              'id': s.id,
              'programId': s.programId,
              'op': s.op,
              'nodeId': s.nodeId,
              'payload': s.payload,
              'status': s.status,
              'error': s.error,
              'seq': s.seq,
              'correlationId': s.correlationId,
            },
          )
          .toList(),
      'context': context,
    };
  }

  factory NodeCardMetadata.fromJson(Map<String, dynamic> json) {
    List<AiSuggestion>? suggestions;
    if (json['suggestions'] != null) {
      suggestions = (json['suggestions'] as List)
          .map(
            (s) => AiSuggestion(
              id: s['id'] ?? '',
              programId: s['programId'] ?? '',
              userId: '', // Will be populated from message context
              op: s['op'] ?? '',
              status: s['status'] ?? 'proposed',
              nodeId: s['nodeId'],
              payload: s['payload'],
              error: s['error'],
              seq: s['seq'],
              correlationId: s['correlationId'],
            ),
          )
          .toList();
    }

    NodeDisplayInfo? nodeInfo;
    if (json['nodeInfo'] != null) {
      final nodeData = json['nodeInfo'];
      nodeInfo = NodeDisplayRegistry.getNodeInfo(nodeData['idName']);
    }

    return NodeCardMetadata(
      programId: json['programId'],
      targetNodeId: json['targetNodeId'],
      nodeInfo: nodeInfo,
      suggestions: suggestions,
      context: json['context'],
    );
  }
}

/// Unified chat message model for the retro chat system
class ChatMessage {
  final String id;
  final String content;
  final bool isUser;
  final DateTime timestamp;
  final List<String>? suggestions;
  final bool? isTyping;
  final String? sessionId;
  final Map<String, dynamic>? metadata;

  ChatMessage({
    String? id,
    required this.content,
    required this.isUser,
    DateTime? timestamp,
    this.suggestions,
    this.isTyping = false,
    this.sessionId,
    this.metadata,
  }) : id = id ?? generateUniqueId(),
       timestamp = timestamp ?? DateTime.now();

  /// Creates a user message
  factory ChatMessage.user({required String content, String? sessionId}) {
    return ChatMessage(content: content, isUser: true, sessionId: sessionId);
  }

  /// Creates an AI/bot message
  factory ChatMessage.ai({
    required String content,
    List<String>? suggestions,
    String? sessionId,
    Map<String, dynamic>? metadata,
  }) {
    return ChatMessage(
      content: content,
      isUser: false,
      suggestions: suggestions,
      sessionId: sessionId,
      metadata: metadata,
    );
  }

  /// Creates a typing indicator message
  factory ChatMessage.typing() {
    return ChatMessage(content: '', isUser: false, isTyping: true);
  }

  /// Creates a single node card message
  factory ChatMessage.nodeCard({
    required NodeDisplayInfo nodeInfo,
    String? programId,
    String? targetNodeId,
    String? context,
    String? sessionId,
  }) {
    final nodeCardMetadata = NodeCardMetadata(
      programId: programId,
      targetNodeId: targetNodeId,
      nodeInfo: nodeInfo,
      context: context,
    );

    return ChatMessage(
      content: 'Node: ${nodeInfo.displayName}',
      isUser: false,
      sessionId: sessionId,
      metadata: {
        'messageType': MessageType.nodeCard.name,
        'nodeCard': nodeCardMetadata.toJson(),
      },
    );
  }

  /// Creates a multiple node cards message from AI suggestions
  factory ChatMessage.nodeSuggestions({
    required List<AiSuggestion> suggestions,
    String? programId,
    String? targetNodeId,
    String? context,
    String? sessionId,
  }) {
    final nodeCardMetadata = NodeCardMetadata(
      programId: programId,
      targetNodeId: targetNodeId,
      suggestions: suggestions,
      context: context,
    );

    final nodeCount = suggestions.length;
    final content = nodeCount == 1
        ? '1 node suggestion'
        : '$nodeCount node suggestions';

    return ChatMessage(
      content: content,
      isUser: false,
      sessionId: sessionId,
      metadata: {
        'messageType': MessageType.nodeCards.name,
        'nodeCard': nodeCardMetadata.toJson(),
      },
    );
  }

  /// A picture from Noa. [content] is the caption so text-only readers of
  /// the list (logs, the collapsed bubble) still have something to show.
  factory ChatMessage.image({
    required String url,
    String? caption,
    String? source,
    String? sourceUrl,
    String? title,
    int? width,
    int? height,
    bool pending = false,
  }) {
    final text = caption?.trim() ?? '';
    return ChatMessage(
      content: text,
      isUser: false,
      metadata: {
        'messageType': MessageType.image.name,
        imageUrlKey: url,
        if (pending) imagePendingKey: true,
        if (width != null && height != null) ...{
          imageWidthKey: width,
          imageHeightKey: height,
        },
        if (source != null && source.isNotEmpty) imageSourceKey: source,
        if (sourceUrl != null && sourceUrl.isNotEmpty)
          imageSourceUrlKey: sourceUrl,
        if (title != null && title.isNotEmpty) imageTitleKey: title,
      },
    );
  }

  static const String imageUrlKey = 'imageUrl';
  static const String imageSourceKey = 'imageSource';
  static const String imageSourceUrlKey = 'imageSourceUrl';
  static const String imageTitleKey = 'imageTitle';
  static const String imagePendingKey = 'imagePending';
  static const String imageWidthKey = 'imageWidth';
  static const String imageHeightKey = 'imageHeight';

  /// Height / width of an [isImage] message's picture when the sender knew
  /// its size, else null.
  double? get imageAspectRatio {
    final w = metadata?[imageWidthKey];
    final h = metadata?[imageHeightKey];
    if (w is! num || h is! num || w <= 0 || h <= 0) {
      return null;
    }
    return h / w;
  }

  /// An [isImage] message still downloading: its row shows a placeholder.
  bool get isImagePending => metadata?[imagePendingKey] == true;

  /// Credit for an [isImage] message (a domain, e.g. "bbc.com").
  String? get imageSource => metadata?[imageSourceKey]?.toString();

  /// Page the credit opens.
  String? get imageSourceUrl => metadata?[imageSourceUrlKey]?.toString();

  /// Accessibility label of an [isImage] message.
  String? get imageTitle => metadata?[imageTitleKey]?.toString();

  bool get isImage => messageType == MessageType.image;

  /// URL of an [isImage] message, else null.
  String? get imageUrl {
    if (!isImage) {
      return null;
    }
    return metadata?[imageUrlKey]?.toString();
  }

  /// Convert from the old MessageEntity format
  factory ChatMessage.fromMessageEntity(MessageEntity entity) {
    return ChatMessage(
      content: entity.message,
      isUser: entity.chatMessageType == ChatMessageType.sent,
      timestamp: entity.dateTime ?? DateTime.now(),
    );
  }

  /// Convert to the old MessageEntity format for compatibility
  MessageEntity toMessageEntity() {
    return MessageEntity(
      dateTime: timestamp,
      chatMessageType: isUser ? ChatMessageType.sent : ChatMessageType.received,
      message: content,
    );
  }

  ChatMessage copyWith({
    String? id,
    String? content,
    bool? isUser,
    DateTime? timestamp,
    List<String>? suggestions,
    bool? isTyping,
    String? sessionId,
    Map<String, dynamic>? metadata,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      content: content ?? this.content,
      isUser: isUser ?? this.isUser,
      timestamp: timestamp ?? this.timestamp,
      suggestions: suggestions ?? this.suggestions,
      isTyping: isTyping ?? this.isTyping,
      sessionId: sessionId ?? this.sessionId,
      metadata: metadata ?? this.metadata,
    );
  }

  /// Get the message type, defaults to text for backward compatibility
  MessageType get messageType {
    if (metadata == null) {
      return MessageType.text;
    }

    final typeString = metadata!['messageType'] as String?;
    if (typeString == null) {
      return MessageType.text;
    }

    return MessageType.values.firstWhere(
      (type) => type.name == typeString,
      orElse: () => MessageType.text,
    );
  }

  /// Check if this is a node card message (single or multiple)
  bool get isNodeCardMessage {
    final type = messageType;
    return type == MessageType.nodeCard || type == MessageType.nodeCards;
  }

  /// Check if this is a single node card message
  bool get isSingleNodeCard => messageType == MessageType.nodeCard;

  /// Check if this is a multiple node cards message
  bool get isMultipleNodeCards => messageType == MessageType.nodeCards;

  /// Extract node card metadata if available
  NodeCardMetadata? get nodeCardMetadata {
    if (!isNodeCardMessage || metadata == null) {
      return null;
    }

    final nodeCardData = metadata!['nodeCard'];
    if (nodeCardData == null) {
      return null;
    }

    try {
      return NodeCardMetadata.fromJson(nodeCardData as Map<String, dynamic>);
    } catch (e) {
      return null;
    }
  }

  /// Get the single node info if this is a single node card message
  NodeDisplayInfo? get singleNodeInfo {
    if (!isSingleNodeCard) {
      return null;
    }
    return nodeCardMetadata?.nodeInfo;
  }

  /// Get the AI suggestions if this is a multiple node cards message
  List<AiSuggestion>? get aiSuggestions {
    if (!isMultipleNodeCards) {
      return null;
    }
    return nodeCardMetadata?.suggestions;
  }

  /// Get the program ID associated with this node card message
  String? get programId => nodeCardMetadata?.programId;

  /// Get the target node ID for this node card message
  String? get targetNodeId => nodeCardMetadata?.targetNodeId;

  /// Get the context for this node card message
  String? get nodeContext => nodeCardMetadata?.context;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is ChatMessage && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}

/// Legacy enum for compatibility
enum ChatMessageType { sent, received }

/// Legacy class for compatibility with existing code
class MessageEntity {
  final DateTime? dateTime;
  final ChatMessageType chatMessageType;
  final String message;

  MessageEntity({
    required this.dateTime,
    required this.chatMessageType,
    required this.message,
  });

  /// Convert to the new ChatMessage format
  ChatMessage toChatMessage() {
    return ChatMessage.fromMessageEntity(this);
  }
}
