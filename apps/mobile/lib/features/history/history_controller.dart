import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/models.dart';
import '../../data/providers.dart';

class HistoryState {
  const HistoryState({
    this.items = const [],
    this.nextCursor,
    this.query = '',
    this.pinnedOnly = false,
    this.loadingMore = false,
    this.loadMoreError,
  });

  final List<SessionSummary> items;
  final String? nextCursor;
  final String query;
  final bool pinnedOnly;
  final bool loadingMore;
  final ApiException? loadMoreError;

  bool get hasMore => nextCursor != null;
  bool get filtered => query.trim().isNotEmpty || pinnedOnly;

  HistoryState copyWith({
    List<SessionSummary>? items,
    String? Function()? nextCursor,
    String? query,
    bool? pinnedOnly,
    bool? loadingMore,
    ApiException? Function()? loadMoreError,
  }) =>
      HistoryState(
        items: items ?? this.items,
        nextCursor: nextCursor == null ? this.nextCursor : nextCursor(),
        query: query ?? this.query,
        pinnedOnly: pinnedOnly ?? this.pinnedOnly,
        loadingMore: loadingMore ?? this.loadingMore,
        loadMoreError: loadMoreError == null ? this.loadMoreError : loadMoreError(),
      );
}

/// The archive index: cursor pagination, search, pinned filter.
class HistoryController extends AsyncNotifier<HistoryState> {
  String _query = '';
  bool _pinnedOnly = false;

  @override
  Future<HistoryState> build() => _fetch();

  Future<HistoryState> _fetch() async {
    final page = await ref.read(sessionRepositoryProvider).list(query: _query, pinnedOnly: _pinnedOnly);
    return HistoryState(items: page.items, nextCursor: page.nextCursor, query: _query, pinnedOnly: _pinnedOnly);
  }

  Future<void> refresh() async {
    final previous = state;
    try {
      state = AsyncData(await _fetch());
    } on ApiException catch (e, st) {
      state = previous.hasValue ? previous : AsyncError(e, st);
      if (previous.hasValue) rethrow;
    }
  }

  Future<void> _reload() async {
    state = const AsyncLoading<HistoryState>().copyWithPrevious(state);
    state = await AsyncValue.guard(_fetch);
  }

  Future<void> search(String query) async {
    if (query.trim() == _query.trim()) return;
    _query = query;
    await _reload();
  }

  Future<void> setPinnedOnly(bool v) async {
    if (v == _pinnedOnly) return;
    _pinnedOnly = v;
    await _reload();
  }

  Future<void> loadMore() async {
    final s = state.value;
    if (s == null || !s.hasMore || s.loadingMore) return;
    state = AsyncData(s.copyWith(loadingMore: true, loadMoreError: () => null));
    try {
      final page = await ref
          .read(sessionRepositoryProvider)
          .list(query: _query, pinnedOnly: _pinnedOnly, cursor: s.nextCursor);
      final cur = state.value ?? s;
      state = AsyncData(cur.copyWith(
        items: [...cur.items, ...page.items],
        nextCursor: () => page.nextCursor,
        loadingMore: false,
      ));
    } on ApiException catch (e) {
      final cur = state.value ?? s;
      state = AsyncData(cur.copyWith(loadingMore: false, loadMoreError: () => e));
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
      await ref.read(sessionRepositoryProvider).delete(id);
    } on ApiException {
      final cur = state.value ?? s;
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
    final updated = [...s.items]..[i] = item.copyWith(pinned: !item.pinned);
    state = AsyncData(s.copyWith(items: updated));
    try {
      await ref.read(sessionRepositoryProvider).setPinned(id, !item.pinned);
    } on ApiException {
      final cur = state.value ?? s;
      final back = [...cur.items];
      final j = back.indexWhere((e) => e.id == id);
      if (j >= 0) back[j] = item;
      state = AsyncData(cur.copyWith(items: back));
      rethrow;
    }
  }
}

final historyControllerProvider =
    AsyncNotifierProvider.autoDispose<HistoryController, HistoryState>(HistoryController.new);
