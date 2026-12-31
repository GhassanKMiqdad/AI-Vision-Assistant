/// Small, strict JSON helpers shared by the DTOs.
///
/// The DTOs mirror `docs/architecture/API_SPECIFICATION.md` (contract v1).
/// Parsing is tolerant of *missing optional* fields but never invents data:
/// absent collections become empty, absent nullable values stay `null`.
library;

typedef Json = Map<String, dynamic>;

Json asJson(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return value.cast<String, dynamic>();
  throw FormatException('Expected a JSON object, got ${value.runtimeType}');
}

List<T> asList<T>(Object? value, T Function(Object? e) map) {
  if (value == null) return const [];
  if (value is! List) {
    throw FormatException('Expected a JSON array, got ${value.runtimeType}');
  }
  return List<T>.unmodifiable(value.map(map));
}

double? asDoubleOrNull(Object? v) => v == null ? null : (v as num).toDouble();
double asDouble(Object? v) => (v as num).toDouble();
int asInt(Object? v) => (v as num).toInt();
int? asIntOrNull(Object? v) => v == null ? null : (v as num).toInt();

DateTime asDate(Object? v) => DateTime.parse(v as String).toUtc();
DateTime? asDateOrNull(Object? v) => v == null ? null : asDate(v);

String dateToJson(DateTime d) => d.toUtc().toIso8601String();

/// Content / UI language. Contract: `"ar" | "en"`, default `ar`.
enum AvaLanguage {
  ar,
  en;

  static AvaLanguage parse(Object? v) => v == 'en' ? AvaLanguage.en : AvaLanguage.ar;
  static AvaLanguage? parseOrNull(Object? v) => v == null ? null : parse(v);

  String get wire => name;
  bool get isRtl => this == AvaLanguage.ar;
}
