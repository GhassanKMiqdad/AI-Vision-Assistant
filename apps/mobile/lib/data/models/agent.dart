import 'api_error.dart';
import 'capabilities.dart';
import 'json.dart';
import 'session.dart';

/// Agent (v1.1, API_SPECIFICATION §6): a tool-using run on one session.

enum AgentRunStatus {
  running('running'),
  completed('completed'),
  stepLimit('step_limit'),
  failed('failed');

  const AgentRunStatus(this.wire);
  final String wire;

  static AgentRunStatus parse(Object? v) =>
      AgentRunStatus.values.firstWhere((s) => s.wire == v, orElse: () => AgentRunStatus.failed);

  bool get isTerminal => this != running;
}

/// `read | analyze | write`. Unknown permissions are kept as raw strings.
abstract final class AgentPermission {
  static const String read = 'read';
  static const String analyze = 'analyze';
  static const String write = 'write';
}

/// `CreateAgentRunRequest { task, language?, allow_write? }`.
class CreateAgentRunRequest {
  const CreateAgentRunRequest({required this.task, this.language, this.allowWrite = false});

  final String task;
  final AvaLanguage? language;

  /// Grants the `write` permission (`set_tags`, `rename_session`) for this run.
  final bool allowWrite;

  Json toJson() => {'task': task, if (language != null) 'language': language!.wire, 'allow_write': allowWrite};
}

class AgentRun {
  const AgentRun({
    required this.id,
    required this.sessionId,
    required this.task,
    required this.language,
    required this.status,
    required this.provider,
    required this.model,
    required this.mode,
    required this.permissions,
    required this.answer,
    required this.error,
    required this.stepCount,
    required this.toolCallCount,
    required this.userMessageId,
    required this.assistantMessageId,
    required this.durationMs,
    required this.createdAt,
    required this.completedAt,
  });

  factory AgentRun.fromJson(Json json) => AgentRun(
    id: json['id'] as String,
    sessionId: json['session_id'] as String,
    task: (json['task'] as String?) ?? '',
    language: AvaLanguage.parse(json['language']),
    status: AgentRunStatus.parse(json['status']),
    provider: (json['provider'] as String?) ?? 'none',
    model: json['model'] as String?,
    mode: ProviderMode.parse(json['mode']),
    permissions: asList(json['permissions'], (e) => e as String),
    answer: json['answer'] as String?,
    error: json['error'] == null ? null : AgentError.fromJson(asJson(json['error'])),
    stepCount: asIntOrNull(json['step_count']) ?? 0,
    toolCallCount: asIntOrNull(json['tool_call_count']) ?? 0,
    userMessageId: json['user_message_id'] as String?,
    assistantMessageId: json['assistant_message_id'] as String?,
    durationMs: asIntOrNull(json['duration_ms']),
    createdAt: asDate(json['created_at']),
    completedAt: asDateOrNull(json['completed_at']),
  );

  final String id;
  final String sessionId;
  final String task;
  final AvaLanguage language;
  final AgentRunStatus status;
  final String provider;
  final String? model;

  /// `live | demo` for runs (never basic: an agent needs a model).
  final ProviderMode mode;
  final List<String> permissions;
  final String? answer;
  final AgentError? error;
  final int stepCount;
  final int toolCallCount;
  final String? userMessageId;
  final String? assistantMessageId;
  final int? durationMs;
  final DateTime createdAt;
  final DateTime? completedAt;

  bool get canWrite => permissions.contains(AgentPermission.write);
  Duration? get duration => durationMs == null ? null : Duration(milliseconds: durationMs!);

  Json toJson() => {
    'id': id,
    'session_id': sessionId,
    'task': task,
    'language': language.wire,
    'status': status.wire,
    'provider': provider,
    'model': model,
    'mode': mode.wire,
    'permissions': permissions,
    'answer': answer,
    'error': error?.toJson(),
    'step_count': stepCount,
    'tool_call_count': toolCallCount,
    'user_message_id': userMessageId,
    'assistant_message_id': assistantMessageId,
    'duration_ms': durationMs,
    'created_at': dateToJson(createdAt),
    'completed_at': completedAt == null ? null : dateToJson(completedAt!),
  };
}

/// `{code, message}` stored on a failed run (codes are the contract's, plus
/// agent-only ones such as `cancelled` or `step_limit`; kept raw).
class AgentError {
  const AgentError({required this.code, required this.message});

  factory AgentError.fromJson(Json json) =>
      AgentError(code: (json['code'] as String?) ?? 'unknown', message: (json['message'] as String?) ?? '');

  final String code;
  final String message;

  ApiErrorCode get apiCode => ApiErrorCode.parse(code);

  Json toJson() => {'code': code, 'message': message};
}

/// One row of the execution log.
class AgentStep {
  const AgentStep({
    required this.seq,
    required this.step,
    required this.type,
    required this.tool,
    required this.data,
    required this.durationMs,
    required this.createdAt,
  });

  factory AgentStep.fromJson(Json json) => AgentStep(
    seq: asInt(json['seq']),
    step: asIntOrNull(json['step']) ?? 0,
    type: (json['type'] as String?) ?? 'unknown',
    tool: json['tool'] as String?,
    data: json['data'] == null ? const {} : asJson(json['data']),
    durationMs: asIntOrNull(json['duration_ms']),
    createdAt: asDate(json['created_at']),
  );

  final int seq;

  /// Model turn this row belongs to.
  final int step;

  /// `model_reply | tool_call | tool_result | tool_error | final | error`.
  final String type;
  final String? tool;
  final Json data;
  final int? durationMs;
  final DateTime createdAt;

  Json toJson() => {
    'seq': seq,
    'step': step,
    'type': type,
    'tool': tool,
    'data': data,
    'duration_ms': durationMs,
    'created_at': dateToJson(createdAt),
  };
}

class AgentRunDetail {
  const AgentRunDetail({required this.run, required this.steps});

  factory AgentRunDetail.fromJson(Json json) => AgentRunDetail(
    run: AgentRun.fromJson(json),
    steps: asList(json['steps'], (e) => AgentStep.fromJson(asJson(e))),
  );

  final AgentRun run;
  final List<AgentStep> steps;
}

// ---- SSE events --------------------------------------------------------------

/// A typed `text/event-stream` event of `POST /sessions/{id}/agent/runs`.
sealed class AgentEvent {
  const AgentEvent();

  /// Maps one SSE frame (`event:` name + decoded `data:` JSON). Unknown event
  /// names return `null` so newer servers never break older clients.
  static AgentEvent? fromFrame(String event, Json data) => switch (event) {
    'run_started' => AgentRunStarted.fromJson(data),
    'model_reply' => AgentModelReply.fromJson(data),
    'tool_call' => AgentToolCall.fromJson(data),
    'tool_result' => AgentToolResult.fromJson(data),
    'tool_error' => AgentToolError.fromJson(data),
    'final' => AgentFinal.fromJson(data),
    'error' => AgentRunFailed.fromJson(data),
    _ => null,
  };

  bool get isTerminal => this is AgentFinal || this is AgentRunFailed;
}

/// `run_started {run, user_message}`.
class AgentRunStarted extends AgentEvent {
  const AgentRunStarted({required this.run, required this.userMessage});

  factory AgentRunStarted.fromJson(Json json) => AgentRunStarted(
    run: AgentRun.fromJson(asJson(json['run'])),
    userMessage: json['user_message'] == null ? null : Message.fromJson(asJson(json['user_message'])),
  );

  final AgentRun run;
  final Message? userMessage;
}

/// `model_reply {step, tool_calls[], content}`: the model finished a turn.
/// `tool_calls` are tool names (the server may also send objects with a
/// `name`; both are accepted).
class AgentModelReply extends AgentEvent {
  const AgentModelReply({required this.step, required this.toolCalls, required this.content});

  factory AgentModelReply.fromJson(Json json) => AgentModelReply(
    step: asIntOrNull(json['step']) ?? 0,
    toolCalls: asList(json['tool_calls'], (e) {
      if (e is Map) return (e['name'] as String?) ?? '';
      return e.toString();
    }),
    content: (json['content'] as String?) ?? '',
  );

  final int step;
  final List<String> toolCalls;
  final String content;
}

/// `tool_call {step, id, name, arguments}`.
class AgentToolCall extends AgentEvent {
  const AgentToolCall({required this.step, required this.id, required this.name, required this.arguments});

  factory AgentToolCall.fromJson(Json json) => AgentToolCall(
    step: asIntOrNull(json['step']) ?? 0,
    id: json['id'] as String,
    name: (json['name'] as String?) ?? '',
    arguments: json['arguments'] is Map ? asJson(json['arguments']) : const {},
  );

  final int step;
  final String id;
  final String name;
  final Json arguments;
}

/// `tool_result {step, id, name, preview, duplicate, duration_ms}`.
class AgentToolResult extends AgentEvent {
  const AgentToolResult({
    required this.step,
    required this.id,
    required this.name,
    required this.preview,
    required this.duplicate,
    required this.durationMs,
  });

  factory AgentToolResult.fromJson(Json json) => AgentToolResult(
    step: asIntOrNull(json['step']) ?? 0,
    id: json['id'] as String,
    name: (json['name'] as String?) ?? '',
    preview: (json['preview'] as String?) ?? '',
    duplicate: (json['duplicate'] as bool?) ?? false,
    durationMs: asIntOrNull(json['duration_ms']),
  );

  final int step;
  final String id;
  final String name;

  /// Clipped observation (≤400 chars) the model saw.
  final String preview;

  /// The same call (same arguments) was already made in this run.
  final bool duplicate;
  final int? durationMs;
}

/// `tool_error {step, id, name, code, message, duration_ms}`.
class AgentToolError extends AgentEvent {
  const AgentToolError({
    required this.step,
    required this.id,
    required this.name,
    required this.code,
    required this.message,
    required this.durationMs,
  });

  factory AgentToolError.fromJson(Json json) => AgentToolError(
    step: asIntOrNull(json['step']) ?? 0,
    id: json['id'] as String,
    name: (json['name'] as String?) ?? '',
    code: (json['code'] as String?) ?? 'unknown',
    message: (json['message'] as String?) ?? '',
    durationMs: asIntOrNull(json['duration_ms']),
  );

  final int step;
  final String id;
  final String name;
  final String code;
  final String message;
  final int? durationMs;
}

/// `final {run, assistant_message}`.
class AgentFinal extends AgentEvent {
  const AgentFinal({required this.run, required this.assistantMessage});

  factory AgentFinal.fromJson(Json json) => AgentFinal(
    run: AgentRun.fromJson(asJson(json['run'])),
    assistantMessage: json['assistant_message'] == null ? null : Message.fromJson(asJson(json['assistant_message'])),
  );

  final AgentRun run;
  final Message? assistantMessage;
}

/// `error {run, assistant_message, code, message}`: the run failed and the
/// failure is stored (the task is never lost).
class AgentRunFailed extends AgentEvent {
  const AgentRunFailed({required this.run, required this.assistantMessage, required this.code, required this.message});

  factory AgentRunFailed.fromJson(Json json) => AgentRunFailed(
    run: AgentRun.fromJson(asJson(json['run'])),
    assistantMessage: json['assistant_message'] == null ? null : Message.fromJson(asJson(json['assistant_message'])),
    code: (json['code'] as String?) ?? 'unknown',
    message: (json['message'] as String?) ?? '',
  );

  final AgentRun run;
  final Message? assistantMessage;
  final String code;
  final String message;
}
