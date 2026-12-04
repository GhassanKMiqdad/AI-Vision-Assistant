import 'dart:convert';

// Contract-shaped JSON fixtures (API v1) used across unit, widget and golden
// tests. Boxes match the synthetic still life in test/fixtures/.

const sessionId = '6a1f3c2e-9b7d-4e21-8c55-0d2f3b9a7e10';

Map<String, dynamic> userJson({String locale = 'ar'}) => {
  'id': 'b0b3c4d5-0000-4000-8000-000000000001',
  'email': 'reader@example.org',
  'display_name': 'Reader',
  'locale': locale,
  'created_at': '2026-11-01T08:00:00Z',
};

Map<String, dynamic> authJson({String access = 'access-1', String refresh = 'refresh-1'}) => {
  'user': userJson(),
  'access_token': access,
  'refresh_token': refresh,
  'token_type': 'bearer',
  'expires_in': 900,
};

Map<String, dynamic> capabilitiesJson({String visionMode = 'live', String agentMode = 'unavailable'}) => {
  'agent': {
    'provider': agentMode == 'unavailable' ? 'none' : 'ollama',
    'model': agentMode == 'unavailable' ? null : 'qwen2.5:7b',
    'mode': agentMode,
    'languages': agentMode == 'unavailable' ? <String>[] : ['ar', 'en'],
    'note': agentMode == 'unavailable' ? 'Set AVA_AGENT_MODEL to enable the agent.' : null,
  },
  'vision': {
    'provider': visionMode == 'live' ? 'ollama' : 'basic',
    'model': visionMode == 'live' ? 'qwen2.5vl:7b' : null,
    'mode': visionMode,
    'languages': ['ar', 'en'],
    'note': visionMode == 'live' ? null : 'No vision model configured',
  },
  'ocr': {
    'provider': 'tesseract',
    'model': 'tesseract 5.3 ara+eng',
    'mode': 'live',
    'languages': ['ar', 'en'],
    'note': null,
  },
  'detection': {'provider': 'none', 'model': null, 'mode': 'unavailable', 'languages': [], 'note': null},
  'limits': {
    'max_upload_bytes': 15728640,
    'accepted_mime_types': ['image/jpeg', 'image/png', 'image/webp', 'application/pdf'],
    'max_pdf_pages': 10,
    'max_question_chars': 2000,
  },
};

Map<String, dynamic> measurementsJson() => {
  'width': 1200,
  'height': 900,
  'aspect_ratio': 1.333,
  'mean_brightness': 0.46,
  'contrast': 0.31,
  'sharpness': 0.58,
  'dominant_colors': [
    {'hex': '#8C6446', 'ratio': 0.52},
    {'hex': '#F1EEE6', 'ratio': 0.21},
    {'hex': '#2A2E36', 'ratio': 0.09},
    {'hex': '#5E8C4A', 'ratio': 0.06},
    {'hex': '#B65A3C', 'ratio': 0.05},
  ],
  'orientation': 'landscape',
};

Map<String, dynamic> describeAnalysisJson({String language = 'ar', String id = 'an-1'}) => {
  'id': id,
  'session_id': sessionId,
  'kind': 'describe',
  'status': 'completed',
  'language': language,
  'provider': {'provider': 'ollama', 'model': 'qwen2.5vl:7b', 'mode': 'live'},
  'result': {
    'summary': language == 'ar'
        ? 'مكتب خشبي في ضوء نافذة جانبي: كوب قهوة أبيض ممتلئ، ودفتر مفتوح بأسطر مكتوبة، ونبتة صغيرة في أصيص فخاري، وقلم موضوع قرب الدفتر.'
        : 'A wooden desk in side light from a window: a full white coffee mug, an open notebook with written lines, a small plant in a clay pot, and a pen resting by the notebook.',
    'objects': [
      {
        'label': language == 'ar' ? 'كوب قهوة' : 'Coffee mug',
        'confidence': 0.94,
        'box': {'x': 0.1375, 'y': 0.339, 'w': 0.254, 'h': 0.405},
        'source': 'vlm',
      },
      {
        'label': language == 'ar' ? 'دفتر مفتوح' : 'Open notebook',
        'confidence': 0.91,
        'box': {'x': 0.467, 'y': 0.206, 'w': 0.417, 'h': 0.611},
        'source': 'vlm',
      },
      {
        'label': language == 'ar' ? 'نبتة في أصيص' : 'Potted plant',
        'confidence': 0.83,
        'box': {'x': 0.033, 'y': 0.017, 'w': 0.188, 'h': 0.317},
        'source': 'vlm',
      },
      {'label': language == 'ar' ? 'قلم' : 'Pen', 'confidence': 0.62, 'box': null, 'source': 'vlm'},
    ],
    'text_blocks': [],
    'full_text': null,
    'document': null,
    'tags': ['desk', 'still-life'],
    'measurements': measurementsJson(),
    'quality': {'ocr_mean_confidence': null, 'low_light': false, 'blurry': false, 'low_resolution': false, 'notes': []},
    'warnings': [],
  },
  'error': null,
  'created_at': '2026-11-28T09:30:00Z',
  'completed_at': '2026-11-28T09:30:02Z',
  'duration_ms': 2140,
};

/// Basic mode: no model ran. Objects without boxes, nothing to draw.
Map<String, dynamic> basicAnalysisJson() => {
  'id': 'an-basic',
  'session_id': sessionId,
  'kind': 'describe',
  'status': 'completed',
  'language': 'en',
  'provider': {'provider': 'basic', 'model': null, 'mode': 'basic'},
  'result': {
    'summary':
        'A landscape image, 1200 × 900 px, mid brightness with warm dominant tones. No vision model is configured.',
    // Basic mode never returns objects (see ai/ava_ai/providers/vision_basic.py).
    'objects': [],
    'text_blocks': [],
    'full_text': null,
    'document': null,
    'tags': [],
    'measurements': measurementsJson(),
    'quality': {'ocr_mean_confidence': null, 'low_light': false, 'blurry': false, 'low_resolution': false, 'notes': []},
    'warnings': ['No vision model configured; this is a measured image report.'],
  },
  'error': null,
  'created_at': '2026-11-28T09:31:00Z',
  'completed_at': '2026-11-28T09:31:00Z',
  'duration_ms': 80,
};

Map<String, dynamic> failedAnalysisJson() => {
  'id': 'an-failed',
  'session_id': sessionId,
  'kind': 'ocr',
  'status': 'failed',
  'language': 'en',
  'provider': {'provider': 'tesseract', 'model': 'tesseract 5.3', 'mode': 'live'},
  // Contract violation on purpose: result must be ignored when failed.
  'result': {'summary': 'should be ignored'},
  'error': {
    'code': 'provider_timeout',
    'message': 'The OCR engine took too long.',
    'details': null,
    'request_id': 'req-123',
  },
  'created_at': '2026-11-28T09:32:00Z',
  'completed_at': null,
  'duration_ms': null,
};

Map<String, dynamic> messageJson({
  required String id,
  required String role,
  required String content,
  String status = 'completed',
  Map<String, dynamic>? provider,
  Map<String, dynamic>? error,
}) => {
  'id': id,
  'session_id': sessionId,
  'role': role,
  'content': content,
  'provider': provider,
  'status': status,
  'error': error,
  'created_at': '2026-11-28T09:40:00Z',
};

List<Map<String, dynamic>> interviewJson({bool arabic = true, bool withFailure = true}) => [
  messageJson(id: 'm1', role: 'user', content: arabic ? 'هل القهوة ما زالت ساخنة؟' : 'Is the coffee still hot?'),
  messageJson(
    id: 'm2',
    role: 'assistant',
    content: arabic
        ? 'لا يمكنني قياس الحرارة من الصورة. لا يظهر بخار فوق الكوب، لذا لا توجد علامة مرئية على أنها ساخنة.'
        : 'I can’t measure temperature from an image. No steam is visible above the mug, so there is no visible sign it is hot.',
    provider: {'provider': 'ollama', 'model': 'qwen2.5vl:7b', 'mode': 'live'},
  ),
  if (withFailure) ...[
    messageJson(
      id: 'm3',
      role: 'user',
      content: arabic ? 'ماذا كُتب في السطر الأول من الدفتر؟' : 'What does the first line of the notebook say?',
    ),
    messageJson(
      id: 'm4',
      role: 'assistant',
      content: '',
      status: 'failed',
      error: {
        'code': 'provider_error',
        'message': arabic ? 'أعاد النموذج ردًا غير صالح.' : 'The model returned a malformed answer.',
        'details': null,
        'request_id': 'req-9f2',
      },
    ),
  ],
];

Map<String, dynamic> sessionDetailJson({
  List<Map<String, dynamic>>? analyses,
  List<Map<String, dynamic>>? messages,
  String title = 'Desk, morning light',
  bool pinned = false,
}) {
  final a = analyses ?? [describeAnalysisJson()];
  final m = messages ?? interviewJson();
  return {
    'id': sessionId,
    'title': title,
    'pinned': pinned,
    'tags': ['desk'],
    'source_kind': 'image',
    'preview_url': '/api/v1/sessions/$sessionId/image',
    'snippet': 'A wooden desk in side light…',
    'analysis_count': a.length,
    'message_count': m.length,
    'created_at': '2026-11-28T09:29:00Z',
    'updated_at': '2026-11-28T09:40:00Z',
    'image': {
      'mime_type': 'image/png',
      'original_mime_type': 'image/jpeg',
      'width': 1200,
      'height': 900,
      'size_bytes': 75631,
      'page_count': null,
      'sha256': 'ab' * 32,
      'exif_stripped': true,
    },
    'analyses': a,
    'messages': m,
  };
}

Map<String, dynamic> summaryJson(int i, {bool pinned = false, String? title, String? snippet}) => {
  'id': '${(0x1a2b3 + i * 7919).toRadixString(16).padLeft(8, '0')}-0000-4000-8000-${i.toString().padLeft(12, '0')}',
  'title': title ?? 'Plate $i',
  'pinned': pinned,
  'tags': <String>[],
  'source_kind': i == 2 ? 'pdf' : 'image',
  'preview_url': '/api/v1/sessions/x/image',
  'snippet': snippet,
  'analysis_count': 1 + i % 3,
  'message_count': i % 4,
  'created_at': '2026-11-2${i % 8}T09:00:00Z',
  'updated_at': '2026-11-2${i % 8}T10:1${i % 6}:00Z',
};

// ---- agent (v1.1) ---------------------------------------------------------------

const agentRunId = '9c1e7a52-4b0d-4f3a-a7c2-5e8f1d2b6a90';
const agentUserMessageId = 'a1000000-0000-4000-8000-000000000001';
const agentAnswerId = 'a1000000-0000-4000-8000-000000000002';

Map<String, dynamic> agentRunJson({
  String status = 'running',
  String language = 'en',
  bool allowWrite = true,
  String? answer,
  Map<String, dynamic>? error,
  int steps = 0,
  int tools = 0,
  int? durationMs,
  String? assistantMessageId,
}) => {
  'id': agentRunId,
  'session_id': sessionId,
  'task': agentTask(language),
  'language': language,
  'status': status,
  'provider': 'ollama',
  'model': 'qwen2.5:7b',
  'mode': 'live',
  'permissions': ['analyze', 'read', if (allowWrite) 'write'],
  'answer': answer,
  'error': error,
  'step_count': steps,
  'tool_call_count': tools,
  'user_message_id': agentUserMessageId,
  'assistant_message_id': assistantMessageId,
  'duration_ms': durationMs,
  'created_at': '2026-11-28T09:50:00Z',
  'completed_at': status == 'running' ? null : '2026-11-28T09:50:06Z',
};

String agentTask(String language) => language == 'ar'
    ? 'اقرأ السطر الأول في الدفتر، ثم أضف وسومًا مناسبة لهذه اللوحة.'
    : 'Read the first line in the notebook, then tag this plate.';

String agentAnswer(String language) => language == 'ar'
    ? 'السطر الأول في الدفتر: «الاثنين — الاتصال بصانع الإطارات». أضفت الوسمين #مكتب و#دفتر. لم أستطع وصف المشهد نفسه لأنه لا يوجد نموذج رؤية مهيّأ.'
    : 'The notebook’s first line reads “Monday — call the framer”. I tagged this plate #desk and #notebook. I couldn’t describe the scene itself: no vision model is configured.';

Map<String, dynamic> agentAnswerMessageJson({String language = 'en', bool failed = false}) => messageJson(
  id: agentAnswerId,
  role: 'assistant',
  content: failed
      ? (language == 'ar' ? 'تعذّر على الوكيل إكمال هذا الطلب.' : 'The agent could not finish this request.')
      : agentAnswer(language),
  status: failed ? 'failed' : 'completed',
  provider: {'provider': 'agent', 'model': 'qwen2.5:7b', 'mode': 'live'},
  error: failed ? {'code': 'provider_error', 'message': 'The model returned malformed output.', 'details': null, 'request_id': null} : null,
);

Map<String, dynamic> agentTaskMessageJson({String language = 'en'}) =>
    messageJson(id: agentUserMessageId, role: 'user', content: agentTask(language));

/// One SSE frame as the server writes it.
String sse(String event, Map<String, dynamic> data) => 'event: $event\ndata: ${jsonEncode(data)}\n\n';

/// The steps of the scripted run, in server order (no terminal event).
List<String> agentScriptFrames({String language = 'en', bool withError = true}) {
  final ar = language == 'ar';
  return [
    sse('run_started', {'run': agentRunJson(language: language), 'user_message': agentTaskMessageJson(language: language)}),
    ': keep-alive\n\n',
    sse('model_reply', {'step': 1, 'tool_calls': ['read_text', 'zoom_and_read'], 'content': ''}),
    sse('tool_call', {'step': 1, 'id': 'c1', 'name': 'read_text', 'arguments': <String, dynamic>{}}),
    sse('tool_result', {
      'step': 1,
      'id': 'c1',
      'name': 'read_text',
      'preview': ar ? '3 أسطر · «الاثنين — الاتصال بصانع الإطارات» …' : '3 lines · “Monday — call the framer” · “Fri: order paper” …',
      'duplicate': false,
      'duration_ms': 812,
    }),
    sse('tool_call', {
      'step': 1,
      'id': 'c2',
      'name': 'zoom_and_read',
      'arguments': {'x': 0.467, 'y': 0.206, 'w': 0.417, 'h': 0.2},
    }),
    sse('tool_result', {
      'step': 1,
      'id': 'c2',
      'name': 'zoom_and_read',
      'preview': ar ? '«الاثنين — الاتصال بصانع الإطارات»' : '“Monday — call the framer”',
      'duplicate': false,
      'duration_ms': 1430,
    }),
    sse('model_reply', {'step': 2, 'tool_calls': ['describe_image', 'set_tags'], 'content': ''}),
    sse('tool_call', {'step': 2, 'id': 'c3', 'name': 'describe_image', 'arguments': <String, dynamic>{}}),
    if (withError)
      sse('tool_error', {
        'step': 2,
        'id': 'c3',
        'name': 'describe_image',
        'code': 'provider_unavailable',
        'message': ar ? 'لا يوجد نموذج رؤية مهيّأ.' : 'No vision model is configured.',
        'duration_ms': 34,
      })
    else
      sse('tool_result', {'step': 2, 'id': 'c3', 'name': 'describe_image', 'preview': 'A desk.', 'duplicate': false, 'duration_ms': 34}),
    sse('tool_call', {
      'step': 2,
      'id': 'c4',
      'name': 'set_tags',
      'arguments': {
        'tags': ar ? ['مكتب', 'دفتر'] : ['desk', 'notebook'],
      },
    }),
  ];
}

/// Frames that finish the script after [agentScriptFrames].
List<String> agentFinishFrames({String language = 'en'}) => [
  sse('tool_result', {
    'step': 2,
    'id': 'c4',
    'name': 'set_tags',
    'preview': language == 'ar' ? '{"tags": ["مكتب", "دفتر"]}' : '{"tags": ["desk", "notebook"]}',
    'duplicate': false,
    'duration_ms': 21,
  }),
  sse('model_reply', {'step': 3, 'tool_calls': <String>[], 'content': agentAnswer(language)}),
  sse('final', {
    'run': agentRunJson(
      language: language,
      status: 'completed',
      answer: agentAnswer(language),
      steps: 3,
      tools: 4,
      durationMs: 6240,
      assistantMessageId: agentAnswerId,
    ),
    'assistant_message': agentAnswerMessageJson(language: language),
  }),
];

Map<String, dynamic> agentRunDetailJson({String language = 'en'}) => {
  ...agentRunJson(
    language: language,
    status: 'completed',
    answer: agentAnswer(language),
    steps: 3,
    tools: 4,
    durationMs: 6240,
    assistantMessageId: agentAnswerId,
  ),
  'steps': [
    {'seq': 1, 'step': 1, 'type': 'model_reply', 'tool': null, 'data': {'content': '', 'tool_calls': ['read_text']}, 'duration_ms': 2100, 'created_at': '2026-11-28T09:50:02Z'},
    {'seq': 2, 'step': 1, 'type': 'tool_call', 'tool': 'read_text', 'data': {'id': 'c1', 'name': 'read_text', 'arguments': <String, dynamic>{}}, 'duration_ms': null, 'created_at': '2026-11-28T09:50:02Z'},
    {'seq': 3, 'step': 1, 'type': 'tool_result', 'tool': 'read_text', 'data': {'id': 'c1', 'name': 'read_text', 'observation': '3 lines', 'duplicate': false}, 'duration_ms': 812, 'created_at': '2026-11-28T09:50:03Z'},
    {'seq': 4, 'step': 2, 'type': 'tool_call', 'tool': 'describe_image', 'data': {'id': 'c3', 'name': 'describe_image', 'arguments': <String, dynamic>{}}, 'duration_ms': null, 'created_at': '2026-11-28T09:50:04Z'},
    {'seq': 5, 'step': 2, 'type': 'tool_error', 'tool': 'describe_image', 'data': {'id': 'c3', 'name': 'describe_image', 'code': 'provider_unavailable', 'message': 'No vision model is configured.'}, 'duration_ms': 34, 'created_at': '2026-11-28T09:50:04Z'},
    {'seq': 6, 'step': 3, 'type': 'final', 'tool': null, 'data': {'answer': agentAnswer(language)}, 'duration_ms': null, 'created_at': '2026-11-28T09:50:06Z'},
  ],
};
