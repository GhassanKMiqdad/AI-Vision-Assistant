import 'package:ai_vision_assistant/data/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures.dart';

void main() {
  group('SessionDetail', () {
    test('parses analyses, messages, image asset and derives plate number', () {
      final s = SessionDetail.fromJson(sessionDetailJson());
      expect(s.id, sessionId);
      expect(s.image.width, 1200);
      expect(s.image.orientation, 'landscape');
      expect(s.analyses.single.kind, AnalysisKind.describe);
      expect(s.analyses.single.provider.mode, ProviderMode.live);
      expect(s.messages, hasLength(4));
      expect(s.messages[3].isFailed, isTrue);
      expect(s.messages[3].error!.code, ApiErrorCode.providerError);
      expect(s.plateNumber, inInclusiveRange(0, 999));
      expect(s.plateNumber, SessionDetail.fromJson(sessionDetailJson()).plateNumber, reason: 'stable');
    });

    test('round-trips through toJson', () {
      final a = SessionDetail.fromJson(sessionDetailJson(analyses: [describeAnalysisJson(), basicAnalysisJson()]));
      final b = SessionDetail.fromJson(a.toJson());
      expect(b.toJson(), a.toJson());
    });
  });

  group('Analysis', () {
    test('failed analysis has null result even if the payload sends one', () {
      final a = Analysis.fromJson(failedAnalysisJson());
      expect(a.isFailed, isTrue);
      expect(a.result, isNull);
      expect(a.error!.code, ApiErrorCode.providerTimeout);
      expect(a.error!.requestId, 'req-123');
      expect(a.completedAt, isNull);
      expect(a.durationMs, isNull);
    });

    test('null boxes are preserved as null and never counted as regions', () {
      // A live model may name an object without locating it.
      final json = describeAnalysisJson();
      (json['result'] as Map<String, dynamic>)['objects'] = [
        {'label': 'lamp', 'confidence': null, 'box': null, 'source': 'vlm'},
      ];
      final r = Analysis.fromJson(json).result!;
      expect(r.objects.single.box, isNull);
      expect(r.objects.single.confidence, isNull);
      expect(r.hasRegions, isFalse);

      // Basic mode never carries objects and always needs a stamp.
      final basic = Analysis.fromJson(basicAnalysisJson());
      expect(basic.result!.objects, isEmpty);
      expect(basic.provider.mode, ProviderMode.basic);
      expect(basic.provider.mode.needsStamp, isTrue);
    });

    test('returned boxes are regions; degenerate boxes are not', () {
      final r = Analysis.fromJson(describeAnalysisJson()).result!;
      expect(r.hasRegions, isTrue);
      expect(r.objects.where((o) => o.box != null), hasLength(3));
      expect(const Box(x: 0.2, y: 0.2, w: 0, h: 0.1).isValid, isFalse);
      expect(const Box(x: 0.9, y: 0.2, w: 0.5, h: 0.1).isValid, isFalse);
    });

    test('readable text joins summary, text and document fields', () {
      final json = describeAnalysisJson(language: 'en');
      final result = json['result'] as Map<String, dynamic>;
      result['full_text'] = 'Line one\nLine two';
      result['document'] = {
        'doc_type': 'receipt',
        'fields': [
          {'key': 'Total', 'value': '42.00', 'kind': 'amount', 'confidence': 0.9},
        ],
        'pages': 1,
      };
      final r = Analysis.fromJson(json).result!;
      expect(r.readableText, contains('wooden desk'));
      expect(r.readableText, contains('Line two'));
      expect(r.readableText, contains('Total: 42.00'));
      expect(r.document!.fields.single.kind, 'amount');
    });

    test('missing optional collections parse as empty', () {
      final r = AnalysisResult.fromJson({'summary': null, 'measurements': measurementsJson()});
      expect(r.objects, isEmpty);
      expect(r.textBlocks, isEmpty);
      expect(r.warnings, isEmpty);
      expect(r.quality.notes, isEmpty);
    });
  });

  group('Capabilities', () {
    test('parses basic vision mode and limits', () {
      final c = Capabilities.fromJson(capabilitiesJson(visionMode: 'basic'));
      expect(c.vision.mode, ProviderMode.basic);
      expect(c.vision.model, isNull);
      expect(c.vision.note, isNotNull);
      expect(c.ocr.languages, [AvaLanguage.ar, AvaLanguage.en]);
      expect(c.detection.mode, ProviderMode.unavailable);
      expect(c.limits.maxUploadBytes, 15 * 1024 * 1024);
      expect(c.limits.acceptedMimeTypes, contains('image/webp'));
    });

    test('unknown mode degrades to unavailable', () {
      expect(ProviderMode.parse('quantum'), ProviderMode.unavailable);
    });
  });

  group('Auth + pagination + errors', () {
    test('AuthResponse with refresh token', () {
      final a = AuthResponse.fromJson(authJson());
      expect(a.refreshToken, 'refresh-1');
      expect(a.user.locale, AvaLanguage.ar);
      expect(AuthResponse.fromJson(a.toJson()).accessToken, 'access-1');
    });

    test('RegisterRequest omits empty optionals', () {
      final j = RegisterRequest(email: 'a@b.co', password: 'x' * 10, displayName: '').toJson();
      expect(j.containsKey('display_name'), isFalse);
      expect(j.containsKey('locale'), isFalse);
    });

    test('CursorPage', () {
      final p = CursorPage.fromJson({
        'items': [summaryJson(1), summaryJson(2)],
        'next_cursor': 'abc',
      }, SessionSummary.fromJson);
      expect(p.items, hasLength(2));
      expect(p.hasMore, isTrue);
      expect(p.items[1].sourceKind, 'pdf');
    });

    test('ErrorBody with unknown code', () {
      final e = ErrorBody.fromJson({'code': 'teapot', 'message': 'no', 'request_id': null});
      expect(e.code, ApiErrorCode.unknown);
      expect(ApiErrorCode.fromStatus(413), ApiErrorCode.fileTooLarge);
    });
  });
}
