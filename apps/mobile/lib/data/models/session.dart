import 'analysis.dart';
import 'api_error.dart';
import 'json.dart';

enum MessageRole {
  user,
  assistant;

  static MessageRole parse(Object? v) => v == 'assistant' ? assistant : user;
  String get wire => name;
}

class Message {
  const Message({
    required this.id,
    required this.sessionId,
    required this.role,
    required this.content,
    required this.provider,
    required this.status,
    required this.error,
    required this.createdAt,
    this.groundingAnalysisId,
  });

  factory Message.fromJson(Json json) => Message(
    id: json['id'] as String,
    sessionId: json['session_id'] as String,
    role: MessageRole.parse(json['role']),
    content: (json['content'] as String?) ?? '',
    provider: json['provider'] == null ? null : ProviderRef.fromJson(asJson(json['provider'])),
    status: AnalysisStatus.parse(json['status']),
    error: json['error'] == null ? null : ErrorBody.fromJson(asJson(json['error'])),
    createdAt: asDate(json['created_at']),
    groundingAnalysisId: json['grounding_analysis_id'] as String?,
  );

  final String id;
  final String sessionId;
  final MessageRole role;
  final String content;
  final ProviderRef? provider;
  final AnalysisStatus status;
  final ErrorBody? error;
  final DateTime createdAt;

  /// v1.2: the completed analysis whose summary/text was sent to the model
  /// for this answer, recorded at answer time. `null` for older answers;
  /// never inferred on the client.
  final String? groundingAnalysisId;

  bool get isFailed => status == AnalysisStatus.failed;

  /// Task/answer stored by an agent run (assistant `provider.provider == "agent"`).
  bool get isAgent => provider?.provider == agentProvider;

  static const String agentProvider = 'agent';

  Json toJson() => {
    'id': id,
    'session_id': sessionId,
    'role': role.wire,
    'content': content,
    'provider': provider?.toJson(),
    'status': status.wire,
    'error': error?.toJson(),
    'created_at': dateToJson(createdAt),
    'grounding_analysis_id': groundingAnalysisId,
  };
}

class MessageExchange {
  const MessageExchange({required this.userMessage, required this.assistantMessage});

  factory MessageExchange.fromJson(Json json) => MessageExchange(
    userMessage: Message.fromJson(asJson(json['user_message'])),
    assistantMessage: Message.fromJson(asJson(json['assistant_message'])),
  );

  final Message userMessage;
  final Message assistantMessage;

  Json toJson() => {'user_message': userMessage.toJson(), 'assistant_message': assistantMessage.toJson()};
}

class ImageAsset {
  const ImageAsset({
    required this.mimeType,
    required this.originalMimeType,
    required this.width,
    required this.height,
    required this.sizeBytes,
    required this.pageCount,
    required this.sha256,
    required this.exifStripped,
  });

  factory ImageAsset.fromJson(Json json) => ImageAsset(
    mimeType: json['mime_type'] as String,
    originalMimeType: (json['original_mime_type'] as String?) ?? json['mime_type'] as String,
    width: asInt(json['width']),
    height: asInt(json['height']),
    sizeBytes: asInt(json['size_bytes']),
    pageCount: asIntOrNull(json['page_count']),
    sha256: (json['sha256'] as String?) ?? '',
    exifStripped: (json['exif_stripped'] as bool?) ?? true,
  );

  final String mimeType;
  final String originalMimeType;
  final int width;
  final int height;
  final int sizeBytes;
  final int? pageCount;
  final String sha256;
  final bool exifStripped;

  double get aspectRatio => height == 0 ? 1 : width / height;

  String get orientation => width == height ? 'square' : (width > height ? 'landscape' : 'portrait');

  Json toJson() => {
    'mime_type': mimeType,
    'original_mime_type': originalMimeType,
    'width': width,
    'height': height,
    'size_bytes': sizeBytes,
    'page_count': pageCount,
    'sha256': sha256,
    'exif_stripped': exifStripped,
  };
}

class SessionSummary {
  const SessionSummary({
    required this.id,
    required this.title,
    required this.pinned,
    required this.tags,
    required this.sourceKind,
    required this.previewUrl,
    required this.snippet,
    required this.analysisCount,
    required this.messageCount,
    required this.createdAt,
    required this.updatedAt,
  });

  factory SessionSummary.fromJson(Json json) => SessionSummary(
    id: json['id'] as String,
    title: (json['title'] as String?) ?? '',
    pinned: (json['pinned'] as bool?) ?? false,
    tags: asList(json['tags'], (e) => e as String),
    sourceKind: (json['source_kind'] as String?) ?? 'image',
    previewUrl: (json['preview_url'] as String?) ?? '/api/v1/sessions/${json['id']}/image',
    snippet: json['snippet'] as String?,
    analysisCount: asIntOrNull(json['analysis_count']) ?? 0,
    messageCount: asIntOrNull(json['message_count']) ?? 0,
    createdAt: asDate(json['created_at']),
    updatedAt: asDate(json['updated_at']),
  );

  final String id;
  final String title;
  final bool pinned;
  final List<String> tags;

  /// `"image" | "pdf"`.
  final String sourceKind;
  final String previewUrl;
  final String? snippet;
  final int analysisCount;
  final int messageCount;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isPdf => sourceKind == 'pdf';

  /// Atlas catalogue number derived deterministically from the id, so the
  /// same session always prints as the same plate (`PL. 417`).
  int get plateNumber => plateNumberFor(id);

  SessionSummary copyWith({bool? pinned, String? title, List<String>? tags}) => SessionSummary(
    id: id,
    title: title ?? this.title,
    pinned: pinned ?? this.pinned,
    tags: tags ?? this.tags,
    sourceKind: sourceKind,
    previewUrl: previewUrl,
    snippet: snippet,
    analysisCount: analysisCount,
    messageCount: messageCount,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  Json toJson() => {
    'id': id,
    'title': title,
    'pinned': pinned,
    'tags': tags,
    'source_kind': sourceKind,
    'preview_url': previewUrl,
    'snippet': snippet,
    'analysis_count': analysisCount,
    'message_count': messageCount,
    'created_at': dateToJson(createdAt),
    'updated_at': dateToJson(updatedAt),
  };
}

int plateNumberFor(String id) {
  final hex = id.replaceAll('-', '');
  final head = hex.length >= 5 ? hex.substring(0, 5) : hex.padRight(5, '0');
  return (int.tryParse(head, radix: 16) ?? 0) % 1000;
}

class SessionDetail extends SessionSummary {
  const SessionDetail({
    required super.id,
    required super.title,
    required super.pinned,
    required super.tags,
    required super.sourceKind,
    required super.previewUrl,
    required super.snippet,
    required super.analysisCount,
    required super.messageCount,
    required super.createdAt,
    required super.updatedAt,
    required this.image,
    required this.analyses,
    required this.messages,
  });

  factory SessionDetail.fromJson(Json json) {
    final s = SessionSummary.fromJson(json);
    return SessionDetail(
      id: s.id,
      title: s.title,
      pinned: s.pinned,
      tags: s.tags,
      sourceKind: s.sourceKind,
      previewUrl: s.previewUrl,
      snippet: s.snippet,
      analysisCount: s.analysisCount,
      messageCount: s.messageCount,
      createdAt: s.createdAt,
      updatedAt: s.updatedAt,
      image: ImageAsset.fromJson(asJson(json['image'])),
      analyses: asList(json['analyses'], (e) => Analysis.fromJson(asJson(e))),
      messages: asList(json['messages'], (e) => Message.fromJson(asJson(e))),
    );
  }

  final ImageAsset image;
  final List<Analysis> analyses;
  final List<Message> messages;

  /// Pages of the source (1 for images).
  int get pageCount => image.pageCount ?? 1;

  Analysis? analysisById(String id) {
    for (final a in analyses) {
      if (a.id == id) return a;
    }
    return null;
  }

  /// Just the summary fields (for list updates after a detail mutation).
  SessionSummary toSummary() => SessionSummary(
    id: id,
    title: title,
    pinned: pinned,
    tags: tags,
    sourceKind: sourceKind,
    previewUrl: previewUrl,
    snippet: snippet,
    analysisCount: analysisCount,
    messageCount: messageCount,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  SessionDetail copyWithDetail({List<Analysis>? analyses, List<Message>? messages, bool? pinned, String? title}) =>
      SessionDetail(
        id: id,
        title: title ?? this.title,
        pinned: pinned ?? this.pinned,
        tags: tags,
        sourceKind: sourceKind,
        previewUrl: previewUrl,
        snippet: snippet,
        analysisCount: (analyses ?? this.analyses).length,
        messageCount: (messages ?? this.messages).length,
        createdAt: createdAt,
        updatedAt: updatedAt,
        image: image,
        analyses: analyses ?? this.analyses,
        messages: messages ?? this.messages,
      );

  @override
  Json toJson() => {
    ...super.toJson(),
    'image': image.toJson(),
    'analyses': analyses.map((a) => a.toJson()).toList(),
    'messages': messages.map((m) => m.toJson()).toList(),
  };
}

class CursorPage<T> {
  const CursorPage({required this.items, required this.nextCursor});

  factory CursorPage.fromJson(Json json, T Function(Json) item) =>
      CursorPage(items: asList(json['items'], (e) => item(asJson(e))), nextCursor: json['next_cursor'] as String?);

  final List<T> items;
  final String? nextCursor;
  bool get hasMore => nextCursor != null;
}
