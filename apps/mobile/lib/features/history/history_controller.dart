import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../data/repositories.dart';

/// The filter a page of results was requested with. Snapshotted per request
/// so a late response can be matched against what is on screen (R03).
class HistoryQuery {
  const HistoryQuery({this.text = '', this.pinnedOnly = false});
  final String text;
  final bool pinnedOnly;

  String get normalised => text.trim();
  bool get filtered => normalised.isNotEmpty || pinnedOnly;

  @override
  bool operator ==(Object other) =>
      other is HistoryQuery && other.normalised == normalised && other.pinnedOnly == pinnedOnly;

  @override
  int get hashCode => Object.hash(normalised, pinnedOnly);
}

class HistoryState {
  const HistoryState({
    this.items = const [],
    this.nextCursor,
    this.query = const HistoryQuery(),
    this.loadingMore = false,
    this.loadMoreError,
    this.reloading = false,
  });

  final List<SessionSummary> items;

  /// Cursor for the *current* [query]; cleared whenever the filter changes.
  final String? nextCursor;
  final HistoryQuery query;
  final bool loadingMore;
  final ApiException? loadMoreError;

  /// A new filter was chosen and its first page has not answered yet. The
  /// previous rows stay visible (dimmed) so the screen doesn't jump.
  final bool reloading;

  bool get hasMore => nextCursor != null;
  bool get filtered => query.filtered;
  bool get pinnedOnly => query.pinnedOnly;
  String get text => query.text;

  HistoryState copyWith({
    List<SessionSummary>? items,
    String? Function()? nextCursor,
    HistoryQuery? query,
    bool? loadingMore,
    ApiException? Function()? loadMoreError,
    bool? reloading,
  }) => HistoryState(
    items: items ?? this.items,
    nextCursor: nextCursor == null ? this.nextCursor : nextCursor(),
    query: query ?? this.query,
    loadingMore: loadingMore ?? this.loadingMore,
    loadMoreError: loadMoreError == null ? this.loadMoreError : loadMoreError(),
    reloading: reloading ?? this.reloading,
  );
}

/// Appends [page] to [items], dropping ids already listed.
List<SessionSummary> mergeUnique(List<SessionSummary> items, List<SessionSummary> page) {
  final seen = {for (final s in items) s.id};
  return [
    ...items,
    for (final s in page)
      if (seen.add(s.id)) s,
  ];
}

/// The archive index: cursor pagination, search, pinned filter (R03).
///
/// * Every request snapshots the query and a **generation**; a response for
///   an older generation is ignored, so reordered responses can't show
///   results for a filter that is no longer selected.
/// * Changing the filter resets the cursor; "load more" never mixes pages
///   of two filters.
/// * Duplicate ids across pages are dropped.
/// * Mutations made elsewhere (detail screen, agent) arrive through
///   [SessionChanges] and update the list in place.
class HistoryController extends AsyncNotifier<HistoryState> {
  int _generation = 0;
  HistoryQuery _query = const HistoryQuery();

  SessionRepository get _repo => ref.read(sessionRepositoryProvider);

  @override
  Future<HistoryState> build() async {
    final repo = ref.watch(sessionRepositoryProvider);
    final sub = repo.changes.stream.listen(_onChange);
    ref.onDispose(sub.cancel);
    final gen = ++_generation;
    final q = _query;
    final page = await repo.list(query: q.normalised, pinnedOnly: q.pinnedOnly);
    if (gen != _generation) {
      // A newer request already owns the state; keep whatever it produced.
      return state.value ?? HistoryState(query: q);
    }
    return HistoryState(items: mergeUnique(const [], page.items), nextCursor: page.nextCursor, query: q);
  }

  /// First page for [q]; applied only if still the latest request.
  Future<void> _load(HistoryQuery q, {bool keepOnError = false}) async {
    final gen = ++_generation;
    final previous = state;
    final cur = state.value;
    if (cur != null) {
      state = AsyncData(
        cur.copyWith(query: q, nextCursor: () => null, loadingMore: false, loadMoreError: () => null, reloading: true),
      );
    }
    try {
      final page = await _repo.list(query: q.normalised, pinnedOnly: q.pinnedOnly);
      if (gen != _generation || !ref.mounted) return;
      state = AsyncData(HistoryState(items: mergeUnique(const [], page.items), nextCursor: page.nextCursor, query: q));
    } on ApiException catch (e, st) {
      if (gen != _generation || !ref.mounted) return;
      if (keepOnError && previous.hasValue) {
        state = AsyncData(previous.requireValue.copyWith(reloading: false));
        rethrow;
      }
      state = AsyncError(e, st);
    }
  }

  Future<void> refresh() => _load(_query, keepOnError: true);

  Future<void> retry() => _load(_query);

  Future<void> search(String text) async {
    final q = HistoryQuery(text: text, pinnedOnly: _query.pinnedOnly);
    if (q == _query) return;
    _query = q;
    await _load(q);
  }

  Future<void> setPinnedOnly(bool v) async {
    if (v == _query.pinnedOnly) return;
    _query = HistoryQuery(text: _query.text, pinnedOnly: v);
    await _load(_query);
  }

  Future<void> loadMore() async {
    final s = state.value;
    if (s == null || !s.hasMore || s.loadingMore || s.reloading) return;
    final gen = _generation;
    final q = s.query;
    final cursor = s.nextCursor;
    state = AsyncData(s.copyWith(loadingMore: true, loadMoreError: () => null));
    try {
      final page = await _repo.list(query: q.normalised, pinnedOnly: q.pinnedOnly, cursor: cursor);
      // The filter changed (or a reload started) while this page was in flight.
      if (gen != _generation || !ref.mounted) return;
      final cur = state.requireValue;
      state = AsyncData(
        cur.copyWith(items: mergeUnique(cur.items, page.items), nextCursor: () => page.nextCursor, loadingMore: false),
      );
    } on ApiException catch (e) {
      if (gen != _generation || !ref.mounted) return;
      final cur = state.requireValue;
      state = AsyncData(cur.copyWith(loadingMore: false, loadMoreError: () => e));
    }
  }

  void _onChange(SessionChange change) {
    final s = state.value;
    if (s == null) return;
    switch (change) {
      case SessionDeleted(:final id):
        state = AsyncData(s.copyWith(items: [for (final i in s.items) if (i.id != id) i]));
      case SessionUpdated(:final summary):
        final i = s.items.indexWhere((e) => e.id == summary.id);
        // Unpinned while viewing "Pinned": it no longer belongs here.
        if (s.query.pinnedOnly && !summary.pinned) {
          if (i >= 0) state = AsyncData(s.copyWith(items: [...s.items]..removeAt(i)));
          return;
        }
        if (i >= 0) {
          state = AsyncData(s.copyWith(items: [...s.items]..[i] = summary));
        } else if (s.query.pinnedOnly && summary.pinned && s.query.normalised.isEmpty) {
          // Pinned elsewhere while viewing "Pinned": show it at the top.
          state = AsyncData(s.copyWith(items: [summary, ...s.items]));
        }
    }
  }

  /// Optimistic delete; restores the row if the server refuses.
  Future<void> delete(String id) async {
    final s = state.value;
    if (s == null) return;
    final index = s.items.indexWhere((e) => e.id == id);
    if (index < 0) return;
    final removed = s.items[index];
    state = AsyncData(s.copyWith(items: [...s.items]..removeAt(index)));
    try {
      await _repo.delete(id);
    } on ApiException {
      final cur = state.value ?? s;
      if (cur.items.any((e) => e.id == id)) rethrow;
      final items = [...cur.items]..insert(index.clamp(0, cur.items.length), removed);
      state = AsyncData(cur.copyWith(items: items));
      rethrow;
    }
  }

  Future<void> togglePin(String id) async {
    final s = state.value;
    if (s == null) return;
    final i = s.items.indexWhere((e) => e.id == id);
    if (i < 0) return;
    final item = s.items[i];
    final next = item.copyWith(pinned: !item.pinned);
    // Through the same path as a detail-screen change (keeps semantics equal).
    _onChange(SessionUpdated(next));
    try {
      await _repo.setPinned(id, next.pinned);
    } on ApiException {
      final cur = state.value ?? s;
      final back = [...cur.items];
      final j = back.indexWhere((e) => e.id == id);
      if (j >= 0) {
        back[j] = item;
      } else {
        back.insert(i.clamp(0, back.length), item);
      }
      state = AsyncData(cur.copyWith(items: back));
      rethrow;
    }
  }

  Future<void> rename(String id, String title) async {
    await _repo.rename(id, title);
  }
}

final historyControllerProvider = AsyncNotifierProvider.autoDispose<HistoryController, HistoryState>(
  HistoryController.new,
);
