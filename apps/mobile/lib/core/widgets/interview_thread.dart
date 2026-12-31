import 'package:flutter/widgets.dart';

import '../../data/models/models.dart';
import '../l10n/l10n.dart';
import '../theme/ava_theme.dart';
import '../theme/tokens.g.dart';
import 'glyphs.dart';
import 'iris_view.dart';
import 'notices.dart';
import 'primitives.dart';

final RegExp _arabic = RegExp(r'[؀-ۿݐ-ݿࢠ-ࣿﭐ-﷿ﹰ-﻿]');

/// Script detection for typesetting content in its own voice.
String detectLanguage(String text) => _arabic.hasMatch(text) ? 'ar' : 'en';

TextDirection directionFor(String language) => language == 'ar' ? TextDirection.rtl : TextDirection.ltr;

/// One printed exchange: a question and its answer (or failure / pending).
class InterviewEntry {
  const InterviewEntry({
    required this.index,
    required this.question,
    this.answer,
    this.pending = false,
    this.questionId,
  });

  final int index;
  final String question;
  final Message? answer;
  final bool pending;

  /// Id of the stored question message, when there is one.
  final String? questionId;

  /// Asked of the agent rather than in plain Q&A.
  bool get isAgent => answer?.isAgent ?? false;
}

/// Pairs messages (oldest → newest) into entries and appends a pending one.
/// Messages in [exclude] are skipped (e.g. a run still shown live).
List<InterviewEntry> buildInterview(
  List<Message> messages, {
  String? pendingQuestion,
  Set<String> exclude = const {},
}) {
  final out = <InterviewEntry>[];
  Message? openQuestion;
  for (final m in messages) {
    if (exclude.contains(m.id)) continue;
    if (m.role == MessageRole.user) {
      if (openQuestion != null) {
        out.add(InterviewEntry(index: out.length + 1, question: openQuestion.content, questionId: openQuestion.id));
      }
      openQuestion = m;
    } else {
      out.add(
        InterviewEntry(
          index: out.length + 1,
          question: openQuestion?.content ?? '',
          questionId: openQuestion?.id,
          answer: m,
        ),
      );
      openQuestion = null;
    }
  }
  if (openQuestion != null) {
    out.add(InterviewEntry(index: out.length + 1, question: openQuestion.content, questionId: openQuestion.id));
  }
  if (pendingQuestion != null) {
    out.add(InterviewEntry(index: out.length + 1, question: pendingQuestion, pending: true));
  }
  return out;
}

/// Interview-style conversation, not chat bubbles. The human voice is set in
/// display serif with a running `Q1` index in the margin; the machine voice
/// in reading sans, marked by the iris glyph and followed by provenance.
class InterviewThread extends StatelessWidget {
  const InterviewThread({
    super.key,
    required this.entries,
    required this.onRetry,
    required this.origin,
    this.onRetryAgent,
    this.agentTrace,
    this.agentFooter,
    this.answerActions,
    this.showEmpty = true,
  });

  final List<InterviewEntry> entries;
  final ValueChanged<String> onRetry;
  final String origin;

  /// Retry for a failed *agent* answer (re-runs the task as an agent run).
  final ValueChanged<String>? onRetryAgent;

  /// Printed between an agent task and its answer (the step trace).
  final Widget? Function(BuildContext context, InterviewEntry entry)? agentTrace;

  /// Replaces the provenance line under an agent answer (stamp + log).
  final Widget Function(BuildContext context, InterviewEntry entry)? agentFooter;

  /// Actions printed under a completed answer (copy, listen, grounding).
  final Widget? Function(BuildContext context, InterviewEntry entry)? answerActions;

  /// Show the "no questions yet" line when there are no entries.
  final bool showEmpty;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final l = context.l10n;
    if (entries.isEmpty) {
      if (!showEmpty) return const SizedBox.shrink();
      return Text(l.interviewEmpty, style: ava.text.body.copyWith(color: ava.palette.textSecondary));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (final e in entries) _Entry(entry: e, thread: this)],
    );
  }
}

/// Width of the interview's margin column (indices, iris glyph, trace rail).
const double kInterviewMargin = 44;
const double _margin = kInterviewMargin;

class _Entry extends StatelessWidget {
  const _Entry({required this.entry, required this.thread});
  final InterviewEntry entry;
  final InterviewThread thread;

  String get origin => thread.origin;

  void onRetry(String question) {
    final agentRetry = thread.onRetryAgent;
    if (entry.isAgent && agentRetry != null) return agentRetry(question);
    thread.onRetry(question);
  }

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final l = context.l10n;
    final qLang = detectLanguage(entry.question);
    final qType = ava.forContent(qLang);
    final answer = entry.answer;

    return Container(
      padding: const EdgeInsetsDirectional.only(top: AvaSpace.s5, bottom: AvaSpace.s5),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            label: l.questionSemantics(entry.index, entry.question),
            excludeSemantics: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _margin,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(top: 10),
                    child: Text(l.questionIndex(entry.index), style: ava.text.data.copyWith(color: p.ion)),
                  ),
                ),
                Expanded(
                  child: Text(
                    entry.question,
                    textDirection: directionFor(qLang),
                    style: qType.displayM.copyWith(fontSize: qType.displayM.fontSize! * 0.74),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AvaSpace.s4),
          if (entry.isAgent) ?thread.agentTrace?.call(context, entry),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: _margin,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(top: 4),
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: entry.pending
                        ? const IrisView(state: IrisState.analysing, size: 18)
                        : IrisGlyph(size: 16, color: answer?.isFailed ?? false ? p.danger : p.iris),
                  ),
                ),
              ),
              Expanded(child: _answer(context, answer)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _answer(BuildContext context, Message? answer) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final l = context.l10n;
    if (entry.pending) {
      return Semantics(
        liveRegion: true,
        child: Text(l.answerPending, style: ava.text.body.copyWith(color: p.textSecondary)),
      );
    }
    if (answer == null || answer.isFailed) {
      final reason = describeErrorBody(l, answer?.error, origin: origin);
      return Container(
        key: ValueKey('answer-failed-${entry.index}'),
        decoration: BoxDecoration(
          color: p.dangerSubtle,
          border: BorderDirectional(start: BorderSide(color: p.danger, width: 3)),
        ),
        padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s3, AvaSpace.s2, AvaSpace.s3, AvaSpace.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(l.answerFailed(reason), style: ava.text.body.copyWith(color: p.textPrimary)),
            ),
            if (answer?.error?.requestId != null)
              Text(l.requestId(answer!.error!.requestId!), style: ava.text.data.copyWith(color: p.textTertiary)),
            const SizedBox(height: AvaSpace.s2),
            AvaButton.secondary(
              key: ValueKey('retry-${entry.index}'),
              label: l.retry,
              glyph: AvaGlyphKind.retry,
              onPressed: () => onRetry(entry.question),
            ),
            if (entry.isAgent && thread.agentFooter != null) ...[
              const SizedBox(height: AvaSpace.s2),
              thread.agentFooter!(context, entry),
            ],
          ],
        ),
      );
    }
    final aLang = detectLanguage(answer.content);
    return Semantics(
      container: true,
      label: l.answerSemantics(entry.index),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(answer.content, textDirection: directionFor(aLang), style: ava.forContent(aLang).bodyL),
          if (entry.isAgent && thread.agentFooter != null) ...[
            const SizedBox(height: AvaSpace.s3),
            thread.agentFooter!(context, entry),
          ] else if (answer.provider != null) ...[
            const SizedBox(height: AvaSpace.s3),
            ProvenanceLine(provider: answer.provider!, at: answer.createdAt),
          ],
          ?thread.answerActions?.call(context, entry),
        ],
      ),
    );
  }
}
