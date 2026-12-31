import 'dart:async';
import 'dart:convert';

import '../models/models.dart';

/// One dispatched Server-Sent Events frame.
class SseFrame {
  const SseFrame({required this.event, required this.data, this.id});

  /// `event:` field; `message` when the frame has none (per the SSE spec).
  final String event;

  /// All `data:` lines joined with `\n`.
  final String data;
  final String? id;

  @override
  String toString() => 'SseFrame($event, $data)';
}

/// Incremental `text/event-stream` parser (WHATWG HTML §9.2.6, the subset the
/// API uses). Feed it decoded text in arbitrary chunks; it returns the frames
/// completed by each chunk.
///
/// * Lines end with `\n`, `\r\n` or `\r`, and a terminator may be split
///   across chunks (a trailing `\r` waits for the next chunk).
/// * A blank line dispatches the frame; frames without `data:` are dropped.
/// * Lines starting with `:` are comments (`: keep-alive`) and are ignored.
/// * `field: value` strips exactly one leading space from the value.
class SseParser {
  final StringBuffer _line = StringBuffer();
  bool _pendingCr = false;

  String? _event;
  final List<String> _data = [];
  String? _id;

  List<SseFrame> add(String chunk) {
    final out = <SseFrame>[];
    for (var i = 0; i < chunk.length; i++) {
      final c = chunk.codeUnitAt(i);
      if (_pendingCr) {
        _pendingCr = false;
        if (c == 0x0A) continue; // the \n of a \r\n split across chunks
      }
      if (c == 0x0D) {
        _pendingCr = true;
        _endLine(out);
      } else if (c == 0x0A) {
        _endLine(out);
      } else {
        _line.writeCharCode(c);
      }
    }
    return out;
  }

  /// End of stream. An unterminated trailing frame is discarded, as the spec
  /// requires (it may be a truncated payload).
  List<SseFrame> close() {
    _line.clear();
    _reset();
    return const [];
  }

  void _endLine(List<SseFrame> out) {
    final line = _line.toString();
    _line.clear();
    if (line.isEmpty) {
      if (_data.isNotEmpty) out.add(SseFrame(event: _event ?? 'message', data: _data.join('\n'), id: _id));
      _reset();
      return;
    }
    if (line.startsWith(':')) return; // comment / keep-alive
    final colon = line.indexOf(':');
    final field = colon < 0 ? line : line.substring(0, colon);
    var value = colon < 0 ? '' : line.substring(colon + 1);
    if (value.startsWith(' ')) value = value.substring(1);
    switch (field) {
      case 'event':
        _event = value;
      case 'data':
        _data.add(value);
      case 'id':
        _id = value;
      default:
        break; // `retry` and unknown fields are irrelevant here
    }
  }

  void _reset() {
    _event = null;
    _data.clear();
  }
}

/// `Stream<String>` → `Stream<SseFrame>`.
class SseDecoder extends StreamTransformerBase<String, SseFrame> {
  const SseDecoder();

  @override
  Stream<SseFrame> bind(Stream<String> stream) {
    final parser = SseParser();
    return stream.transform(
      StreamTransformer<String, SseFrame>.fromHandlers(
        handleData: (chunk, sink) {
          for (final f in parser.add(chunk)) {
            sink.add(f);
          }
        },
        handleDone: (sink) {
          for (final f in parser.close()) {
            sink.add(f);
          }
          sink.close();
        },
      ),
    );
  }
}

/// Raw response bytes → typed agent events. UTF-8 is decoded with a chunked
/// decoder, so multi-byte characters (Arabic) split across network chunks
/// survive. Frames whose `data` is not a JSON object, and unknown event
/// names, are skipped.
Stream<AgentEvent> decodeAgentEvents(Stream<List<int>> bytes) async* {
  await for (final frame in bytes.cast<List<int>>().transform(utf8.decoder).transform(const SseDecoder())) {
    final Object? decoded;
    try {
      decoded = jsonDecode(frame.data);
    } on FormatException {
      continue;
    }
    if (decoded is! Map) continue;
    final AgentEvent? event;
    try {
      event = AgentEvent.fromFrame(frame.event, asJson(decoded));
    } on Object {
      continue; // a malformed payload is skipped, never fatal
    }
    if (event != null) yield event;
  }
}

/// Fails a byte stream that goes silent for [limit] between chunks (no data,
/// not even a keep-alive comment) with [onStall]'s error. The watchdog arms
/// on the first chunk (the server sends `run_started` right after the
/// headers). Call [stop] when the consumer finishes early (cancel, terminal
/// event) so the timer never outlives the stream.
class StallGuard {
  StallGuard(this.limit, this.onStall);
  final Duration limit;
  final Object Function() onStall;
  Timer? _timer;

  Stream<List<int>> bind(Stream<List<int>> source) => source.cast<List<int>>().transform(
    StreamTransformer<List<int>, List<int>>.fromHandlers(
      handleData: (data, sink) {
        _timer?.cancel();
        _timer = Timer(limit, () {
          sink.addError(onStall());
          sink.close();
        });
        sink.add(data);
      },
      handleError: (e, st, sink) {
        stop();
        sink.addError(e, st);
      },
      handleDone: (sink) {
        stop();
        sink.close();
      },
    ),
  );

  void stop() {
    _timer?.cancel();
    _timer = null;
  }
}
