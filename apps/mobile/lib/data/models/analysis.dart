import 'dart:math' as math;

import 'api_error.dart';
import 'capabilities.dart';
import 'json.dart';

enum AnalysisKind {
  describe,
  ocr,
  document;

  static AnalysisKind parse(Object? v) => switch (v) {
    'ocr' => AnalysisKind.ocr,
    'document' => AnalysisKind.document,
    _ => AnalysisKind.describe,
  };
  String get wire => name;
}

enum AnalysisStatus {
  completed,
  failed;

  static AnalysisStatus parse(Object? v) => v == 'completed' ? completed : failed;
  String get wire => name;
}

/// `ProviderRef { provider, model, mode }` — mode is never `unavailable` here,
/// but parsing stays total.
class ProviderRef {
  const ProviderRef({required this.provider, required this.model, required this.mode});

  factory ProviderRef.fromJson(Json json) => ProviderRef(
    provider: (json['provider'] as String?) ?? 'none',
    model: json['model'] as String?,
    mode: ProviderMode.parse(json['mode']),
  );

  final String provider;
  final String? model;
  final ProviderMode mode;

  Json toJson() => {'provider': provider, 'model': model, 'mode': mode.wire};
}

/// Normalised 0..1 box, origin top-left of the preview image.
class Box {
  const Box({required this.x, required this.y, required this.w, required this.h});

  factory Box.fromJson(Json json) =>
      Box(x: asDouble(json['x']), y: asDouble(json['y']), w: asDouble(json['w']), h: asDouble(json['h']));

  static Box? fromJsonOrNull(Object? v) => v == null ? null : Box.fromJson(asJson(v));

  final double x;
  final double y;
  final double w;
  final double h;

  /// True when the box is drawable (non-degenerate and inside the image).
  bool get isValid => w > 0 && h > 0 && x >= -0.01 && y >= -0.01 && x + w <= 1.01 && y + h <= 1.01;

  Json toJson() => {'x': x, 'y': y, 'w': w, 'h': h};
}

class DetectedObject {
  const DetectedObject({required this.label, this.confidence, this.box, required this.source});

  factory DetectedObject.fromJson(Json json) => DetectedObject(
    label: json['label'] as String,
    confidence: asDoubleOrNull(json['confidence']),
    box: Box.fromJsonOrNull(json['box']),
    source: (json['source'] as String?) ?? 'vlm',
  );

  final String label;
  final double? confidence;
  final Box? box;

  /// `"vlm" | "detector"`.
  final String source;

  Json toJson() => {'label': label, 'confidence': confidence, 'box': box?.toJson(), 'source': source};
}

class TextBlock {
  const TextBlock({
    required this.text,
    this.confidence,
    this.box,
    this.language,
    required this.lineIndex,
    this.page = 1,
  });

  factory TextBlock.fromJson(Json json) => TextBlock(
    text: json['text'] as String,
    confidence: asDoubleOrNull(json['confidence']),
    box: Box.fromJsonOrNull(json['box']),
    language: json['language'] as String?,
    lineIndex: asIntOrNull(json['line_index']) ?? 0,
    // v1.2: 1-based page; older stored results have none (page 1).
    page: math.max(1, asIntOrNull(json['page']) ?? 1),
  );

  final String text;
  final double? confidence;
  final Box? box;

  /// `"ar" | "en" | "mixed" | null`.
  final String? language;
  final int lineIndex;

  /// 1-based document page; [box] is relative to *that* page's image.
  final int page;

  Json toJson() => {
    'text': text,
    'confidence': confidence,
    'box': box?.toJson(),
    'language': language,
    'line_index': lineIndex,
    'page': page,
  };
}

class DocumentField {
  const DocumentField({required this.key, required this.value, required this.kind, this.confidence});

  factory DocumentField.fromJson(Json json) => DocumentField(
    key: json['key'] as String,
    value: json['value'] as String,
    kind: (json['kind'] as String?) ?? 'text',
    confidence: asDoubleOrNull(json['confidence']),
  );

  final String key;
  final String value;

  /// `date | amount | email | phone | url | number | text`.
  final String kind;
  final double? confidence;

  Json toJson() => {'key': key, 'value': value, 'kind': kind, 'confidence': confidence};
}

class DocumentStructure {
  const DocumentStructure({required this.docType, required this.fields, required this.pages});

  factory DocumentStructure.fromJson(Json json) => DocumentStructure(
    docType: json['doc_type'] as String?,
    fields: asList(json['fields'], (e) => DocumentField.fromJson(asJson(e))),
    pages: asIntOrNull(json['pages']) ?? 1,
  );

  final String? docType;
  final List<DocumentField> fields;
  final int pages;

  Json toJson() => {'doc_type': docType, 'fields': fields.map((f) => f.toJson()).toList(), 'pages': pages};
}

class DominantColor {
  const DominantColor({required this.hex, required this.ratio});
  factory DominantColor.fromJson(Json json) =>
      DominantColor(hex: json['hex'] as String, ratio: asDouble(json['ratio']));
  final String hex;
  final double ratio;
  Json toJson() => {'hex': hex, 'ratio': ratio};
}

class ImageMeasurements {
  const ImageMeasurements({
    required this.width,
    required this.height,
    required this.aspectRatio,
    required this.meanBrightness,
    required this.contrast,
    required this.sharpness,
    required this.dominantColors,
    required this.orientation,
  });

  factory ImageMeasurements.fromJson(Json json) => ImageMeasurements(
    width: asInt(json['width']),
    height: asInt(json['height']),
    aspectRatio: asDouble(json['aspect_ratio']),
    meanBrightness: asDouble(json['mean_brightness']),
    contrast: asDouble(json['contrast']),
    sharpness: asDoubleOrNull(json['sharpness']),
    dominantColors: asList(json['dominant_colors'], (e) => DominantColor.fromJson(asJson(e))),
    orientation: (json['orientation'] as String?) ?? 'landscape',
  );

  final int width;
  final int height;
  final double aspectRatio;
  final double meanBrightness;
  final double contrast;
  final double? sharpness;
  final List<DominantColor> dominantColors;
  final String orientation;

  Json toJson() => {
    'width': width,
    'height': height,
    'aspect_ratio': aspectRatio,
    'mean_brightness': meanBrightness,
    'contrast': contrast,
    'sharpness': sharpness,
    'dominant_colors': dominantColors.map((c) => c.toJson()).toList(),
    'orientation': orientation,
  };
}

class QualityReport {
  const QualityReport({
    required this.ocrMeanConfidence,
    required this.lowLight,
    required this.blurry,
    required this.lowResolution,
    required this.notes,
  });

  factory QualityReport.fromJson(Json json) => QualityReport(
    ocrMeanConfidence: asDoubleOrNull(json['ocr_mean_confidence']),
    lowLight: (json['low_light'] as bool?) ?? false,
    blurry: (json['blurry'] as bool?) ?? false,
    lowResolution: (json['low_resolution'] as bool?) ?? false,
    notes: asList(json['notes'], (e) => e as String),
  );

  static const QualityReport empty = QualityReport(
    ocrMeanConfidence: null,
    lowLight: false,
    blurry: false,
    lowResolution: false,
    notes: [],
  );

  final double? ocrMeanConfidence;
  final bool lowLight;
  final bool blurry;
  final bool lowResolution;
  final List<String> notes;

  Json toJson() => {
    'ocr_mean_confidence': ocrMeanConfidence,
    'low_light': lowLight,
    'blurry': blurry,
    'low_resolution': lowResolution,
    'notes': notes,
  };
}

class AnalysisResult {
  const AnalysisResult({
    required this.summary,
    required this.objects,
    required this.textBlocks,
    required this.fullText,
    required this.document,
    required this.tags,
    required this.measurements,
    required this.quality,
    required this.warnings,
    this.visualPages = const [],
    this.textPages = const [],
  });

  factory AnalysisResult.fromJson(Json json) => AnalysisResult(
    summary: json['summary'] as String?,
    objects: asList(json['objects'], (e) => DetectedObject.fromJson(asJson(e))),
    textBlocks: asList(json['text_blocks'], (e) => TextBlock.fromJson(asJson(e))),
    fullText: json['full_text'] as String?,
    document: json['document'] == null ? null : DocumentStructure.fromJson(asJson(json['document'])),
    tags: asList(json['tags'], (e) => e as String),
    measurements: ImageMeasurements.fromJson(asJson(json['measurements'])),
    quality: json['quality'] == null ? QualityReport.empty : QualityReport.fromJson(asJson(json['quality'])),
    warnings: asList(json['warnings'], (e) => e as String),
    visualPages: asList(json['visual_pages'], asInt),
    textPages: asList(json['text_pages'], asInt),
  );

  final String? summary;
  final List<DetectedObject> objects;
  final List<TextBlock> textBlocks;
  final String? fullText;
  final DocumentStructure? document;
  final List<String> tags;
  final ImageMeasurements measurements;
  final QualityReport quality;
  final List<String> warnings;

  /// v1.2: pages whose *image* a model actually saw (empty in basic mode).
  final List<int> visualPages;

  /// v1.2: pages whose text was read (OCR or an embedded text layer).
  final List<int> textPages;

  /// Text blocks on one page, in reading order.
  List<TextBlock> blocksOnPage(int page) => [for (final b in textBlocks) if (b.page == page) b];

  /// Pages that carry at least one text block.
  List<int> get pagesWithText => {for (final b in textBlocks) b.page}.toList()..sort();

  /// Only regions the model actually returned. We never draw boxes it didn't.
  bool get hasRegions => objects.any((o) => o.box?.isValid ?? false) || textBlocks.any((t) => t.box?.isValid ?? false);

  /// The text a reader would copy, share or hear, in reading order.
  String get readableText {
    final parts = <String>[
      if (summary != null && summary!.trim().isNotEmpty) summary!.trim(),
      if (fullText != null && fullText!.trim().isNotEmpty)
        fullText!.trim()
      else if (textBlocks.isNotEmpty)
        textBlocks.map((b) => b.text).join('\n'),
      if (document != null) ...document!.fields.map((f) => '${f.key}: ${f.value}'),
    ];
    return parts.join('\n\n');
  }

  Json toJson() => {
    'summary': summary,
    'objects': objects.map((o) => o.toJson()).toList(),
    'text_blocks': textBlocks.map((t) => t.toJson()).toList(),
    'full_text': fullText,
    'document': document?.toJson(),
    'tags': tags,
    'measurements': measurements.toJson(),
    'quality': quality.toJson(),
    'warnings': warnings,
    'visual_pages': visualPages,
    'text_pages': textPages,
  };
}

class Analysis {
  const Analysis({
    required this.id,
    required this.sessionId,
    required this.kind,
    required this.status,
    required this.language,
    required this.provider,
    required this.result,
    required this.error,
    required this.createdAt,
    required this.completedAt,
    required this.durationMs,
  });

  factory Analysis.fromJson(Json json) {
    final status = AnalysisStatus.parse(json['status']);
    return Analysis(
      id: json['id'] as String,
      sessionId: json['session_id'] as String,
      kind: AnalysisKind.parse(json['kind']),
      status: status,
      language: AvaLanguage.parse(json['language']),
      provider: ProviderRef.fromJson(asJson(json['provider'])),
      // Contract: result is null iff status == failed. Enforce it.
      result: status == AnalysisStatus.failed || json['result'] == null
          ? null
          : AnalysisResult.fromJson(asJson(json['result'])),
      error: json['error'] == null ? null : ErrorBody.fromJson(asJson(json['error'])),
      createdAt: asDate(json['created_at']),
      completedAt: asDateOrNull(json['completed_at']),
      durationMs: asIntOrNull(json['duration_ms']),
    );
  }

  final String id;
  final String sessionId;
  final AnalysisKind kind;
  final AnalysisStatus status;
  final AvaLanguage language;
  final ProviderRef provider;
  final AnalysisResult? result;
  final ErrorBody? error;
  final DateTime createdAt;
  final DateTime? completedAt;
  final int? durationMs;

  bool get isFailed => status == AnalysisStatus.failed;

  Json toJson() => {
    'id': id,
    'session_id': sessionId,
    'kind': kind.wire,
    'status': status.wire,
    'language': language.wire,
    'provider': provider.toJson(),
    'result': result?.toJson(),
    'error': error?.toJson(),
    'created_at': dateToJson(createdAt),
    'completed_at': completedAt == null ? null : dateToJson(completedAt!),
    'duration_ms': durationMs,
  };
}
