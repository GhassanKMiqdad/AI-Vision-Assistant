import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/motion/motion.dart';
import '../../core/routing/router.dart';
import '../../core/theme/ava_theme.dart';
import '../../core/theme/ava_typography.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/glyphs.dart';
import '../../core/widgets/interview_thread.dart' show detectLanguage, directionFor;
import '../../core/widgets/iris_view.dart';
import '../../core/widgets/notices.dart';
import '../../core/widgets/plate_header.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/scaffold.dart';
import '../../core/widgets/sheets.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../session/session_controller.dart';
import 'history_controller.dart';

/// History: search, filter feedback, readable cards with real thumbnails.
class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 320) ref.read(historyControllerProvider.notifier).loadMore();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onSearch(String v) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      ref.read(historyControllerProvider.notifier).search(v);
    });
  }

  void _clearFilters() {
    _debounce?.cancel();
    _search.clear();
    final ctrl = ref.read(historyControllerProvider.notifier);
    unawaited(ctrl.setPinnedOnly(false).then((_) => ctrl.search('')));
    setState(() {});
  }

  String get _origin => ref.read(appConfigProvider).apiOrigin;

  Future<void> _confirmDelete(SessionSummary s) async {
    final l = context.l10n;
    final ok = await showAvaConfirm(
      context,
      title: l.deleteSessionTitle,
      body: l.deleteSessionBody,
      confirm: l.delete,
      cancel: l.cancel,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(historyControllerProvider.notifier).delete(s.id);
      if (mounted) showAvaToast(context, l.plateDeleted);
    } on ApiException catch (e) {
      if (mounted) showAvaToast(context, describeApiError(l, e, origin: _origin));
    }
  }

  Future<void> _actions(SessionSummary s) async {
    final l = context.l10n;
    final title = s.title.isEmpty ? l.untitled : s.title;
    final choice = await showActionSheet(
      context,
      title: title,
      actions: [
        SheetAction('open', l.open, AvaGlyphKind.chevron),
        SheetAction('pin', s.pinned ? l.unpin : l.pin, s.pinned ? AvaGlyphKind.pinned : AvaGlyphKind.pin),
        SheetAction('rename', l.rename, AvaGlyphKind.edit),
        SheetAction('delete', l.delete, AvaGlyphKind.trash, danger: true),
      ],
    );
    if (!mounted) return;
    final ctrl = ref.read(historyControllerProvider.notifier);
    try {
      switch (choice) {
        case 'open':
          await context.push(Routes.session(s.id));
        case 'delete':
          await _confirmDelete(s);
        case 'pin':
          await ctrl.togglePin(s.id);
        case 'rename':
          final t = await showRenameDialog(context, initial: s.title);
          if (t != null && t != s.title) {
            await ctrl.rename(s.id, t);
            if (mounted) showAvaToast(context, l.renamed);
          }
      }
    } on ApiException catch (e) {
      if (mounted) showAvaToast(context, describeApiError(l, e, origin: _origin));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final async = ref.watch(historyControllerProvider);
    final ctrl = ref.read(historyControllerProvider.notifier);
    final s = async.value;
    final pinnedOnly = s?.pinnedOnly ?? false;
    final query = s?.query.normalised ?? '';

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.historyLede, style: ava.text.body.copyWith(color: p.textSecondary)),
        const SizedBox(height: AvaSpace.s4),
        Semantics(
          label: l.searchHint,
          textField: true,
          child: TextField(
            key: const ValueKey('archive-search'),
            controller: _search,
            onChanged: _onSearch,
            textInputAction: TextInputAction.search,
            style: ava.text.body,
            decoration: InputDecoration(
              hintText: l.searchHint,
              filled: true,
              fillColor: p.raised,
              isDense: false,
              contentPadding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s3, vertical: 13),
              prefixIcon: Padding(
                padding: const EdgeInsetsDirectional.only(start: AvaSpace.s3, end: AvaSpace.s2),
                child: Center(
                  widthFactor: 1,
                  child: AvaGlyph(AvaGlyphKind.search, size: 20, color: p.textSecondary),
                ),
              ),
              prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 48),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : GlyphButton(
                      glyph: AvaGlyphKind.close,
                      label: l.clearSearch,
                      color: p.textSecondary,
                      onPressed: () {
                        _search.clear();
                        _onSearch('');
                      },
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AvaRadius.control),
                borderSide: BorderSide(color: p.lineStrong),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AvaRadius.control),
                borderSide: BorderSide(color: p.lineStrong.withValues(alpha: 0.7)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AvaRadius.control),
                borderSide: BorderSide(color: p.ion, width: 2),
              ),
            ),
          ),
        ),
        const SizedBox(height: AvaSpace.s2),
        Semantics(
          container: true,
          label: l.filterLabel,
          child: Wrap(
            spacing: AvaSpace.s2,
            children: [
              AvaChip(
                key: const ValueKey('filter-all'),
                label: l.filterAll,
                selected: !pinnedOnly,
                onTap: () => ctrl.setPinnedOnly(false),
              ),
              AvaChip(
                key: const ValueKey('filter-pinned'),
                label: l.filterPinned,
                glyph: AvaGlyphKind.pin,
                selected: pinnedOnly,
                onTap: () => ctrl.setPinnedOnly(true),
              ),
            ],
          ),
        ),
        if (pinnedOnly || query.isNotEmpty || (s?.reloading ?? false))
          Padding(
            padding: const EdgeInsetsDirectional.only(top: AvaSpace.s1),
            child: Semantics(
              liveRegion: true,
              child: Row(
                key: const ValueKey('filter-feedback'),
                children: [
                  if (s?.reloading ?? false) ...[
                    const IrisView(state: IrisState.analysing, size: 16),
                    const SizedBox(width: AvaSpace.s2),
                  ],
                  Expanded(
                    child: Text(
                      (s?.reloading ?? false)
                          ? l.historyUpdating
                          : [
                              if (query.isNotEmpty) l.filterShowingSearch(query),
                              if (pinnedOnly) l.filterShowingPinned,
                            ].join(' · '),
                      style: ava.text.small.copyWith(color: p.textPrimary),
                    ),
                  ),
                  if (pinnedOnly || query.isNotEmpty)
                    AvaButton.quiet(key: const ValueKey('filter-clear'), label: l.filterClear, onPressed: _clearFilters),
                ],
              ),
            ),
          ),
      ],
    );

    Widget body;
    if (async.isLoading && !async.hasValue) {
      body = SliverToBoxAdapter(child: StateNotice(kind: NoticeKind.loading, compact: true, title: l.archiveLoading));
    } else if (async.hasError && !async.hasValue) {
      final e = async.error;
      body = SliverToBoxAdapter(
        child: StateNotice(
          kind: NoticeKind.error,
          title: l.archiveFailed,
          body: e is ApiException ? describeApiError(l, e, origin: _origin) : l.errGeneric,
          actionLabel: l.tryAgain,
          onAction: () => ref.invalidate(historyControllerProvider),
        ),
      );
    } else {
      final st = async.requireValue;
      if (st.items.isEmpty) {
        body = SliverToBoxAdapter(
          child: st.filtered
              ? StateNotice(
                  kind: NoticeKind.empty,
                  title: l.archiveNoMatchTitle,
                  body: l.archiveNoMatchBody,
                  actionLabel: l.filterClear,
                  onAction: _clearFilters,
                )
              : StateNotice(
                  kind: NoticeKind.empty,
                  title: l.archiveEmptyTitle,
                  body: l.archiveEmptyBody,
                  actionLabel: l.actionCapture,
                  onAction: () => context.go(Routes.workspace),
                ),
        );
      } else {
        body = SliverList.builder(
          itemCount: st.items.length + 1,
          itemBuilder: (context, i) {
            if (i == st.items.length) return _LoadMore(state: st, onLoadMore: ctrl.loadMore, origin: _origin);
            final item = st.items[i];
            return Padding(
              padding: const EdgeInsetsDirectional.only(bottom: AvaSpace.s3),
              child: Dismissible(
                key: ValueKey('row-${item.id}'),
                direction: DismissDirection.endToStart,
                confirmDismiss: (_) async {
                  await _confirmDelete(item);
                  return false;
                },
                background: Container(
                  decoration: BoxDecoration(
                    color: p.dangerSubtle,
                    borderRadius: BorderRadius.circular(AvaRadius.card),
                  ),
                  alignment: AlignmentDirectional.centerEnd,
                  padding: const EdgeInsetsDirectional.only(end: AvaSpace.s5),
                  child: AvaGlyph(AvaGlyphKind.trash, color: p.danger),
                ),
                child: AnimatedOpacity(
                  duration: context.motion(AvaDurations.quick),
                  opacity: st.reloading ? 0.55 : 1,
                  child: HistoryCard(
                    summary: item,
                    onOpen: () => context.push(Routes.session(item.id)),
                    onMenu: () => _actions(item),
                  ),
                ),
              ),
            );
          },
        );
      }
    }

    return AvaScaffold(
      topBar: AvaTopBar(
        title: Padding(
          padding: const EdgeInsetsDirectional.only(start: AvaSpace.s2),
          child: TopBarTitle(l.navArchive),
        ),
      ),
      body: RefreshIndicator(
        color: p.lumen,
        backgroundColor: p.raised,
        strokeWidth: 1.5,
        onRefresh: () async {
          try {
            await ctrl.refresh();
          } on ApiException catch (e) {
            if (context.mounted) showAvaToast(context, describeApiError(l, e, origin: _origin));
          }
        },
        child: LayoutBuilder(
          builder: (context, c) {
            final gutter = c.maxWidth >= AvaBreakpoint.medium ? AvaLayout.gutterMedium : AvaLayout.gutterCompact;
            // Centre a reading-width column on tablets.
            final side = c.maxWidth > AvaLayout.readingMax + 2 * gutter ? (c.maxWidth - AvaLayout.readingMax) / 2 : gutter;
            return CustomScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: EdgeInsetsDirectional.fromSTEB(side, AvaSpace.s4, side, AvaSpace.s4),
                  sliver: SliverToBoxAdapter(child: header),
                ),
                SliverPadding(
                  padding: EdgeInsetsDirectional.fromSTEB(side, 0, side, AvaSpace.s5),
                  sliver: body,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// One session in the list: true thumbnail (`variant=thumb`), title,
/// snippet, source badge, counts, and the contextual menu.
class HistoryCard extends ConsumerWidget {
  const HistoryCard({super.key, required this.summary, required this.onOpen, required this.onMenu});
  final SessionSummary summary;
  final VoidCallback onOpen;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final title = summary.title.isEmpty ? l.untitled : summary.title;
    final thumb = ref.watch(sessionThumbProvider(summary.id));
    final tLang = detectLanguage(title);
    final snippet = summary.snippet;
    final sLang = snippet == null ? 'en' : detectLanguage(snippet);
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(AvaRadius.card),
        border: Border.all(color: summary.pinned ? p.ion.withValues(alpha: 0.5) : p.hairline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: AvaPressable(
              key: ValueKey('open-${summary.id}'),
              onTap: onOpen,
              onLongPress: onMenu,
              semanticLabel: l.openPlate(title),
              radius: AvaRadius.card,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s3, AvaSpace.s3, AvaSpace.s1, AvaSpace.s3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AvaRadius.control),
                      child: SizedBox.square(
                        dimension: 76,
                        child: ColoredBox(
                          color: p.sunken,
                          child: thumb.when(
                            data: (b) => Hero(
                              tag: 'plate-image-${summary.id}',
                              child: Image.memory(b, fit: BoxFit.cover, cacheWidth: 228, gaplessPlayback: true),
                            ),
                            loading: () => const SizedBox.expand(),
                            error: (_, _) => Center(
                              child: AvaGlyph(
                                summary.isPdf ? AvaGlyphKind.document : AvaGlyphKind.library,
                                size: 22,
                                color: p.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AvaSpace.s3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textDirection: directionFor(tLang),
                            style: ava.forContent(tLang).bodyL.weight(600).copyWith(height: 1.3),
                          ),
                          if (snippet != null && snippet.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              snippet,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textDirection: directionFor(sLang),
                              style: ava.forContent(sLang).small,
                            ),
                          ],
                          const SizedBox(height: AvaSpace.s2),
                          Wrap(
                            spacing: AvaSpace.s2,
                            runSpacing: AvaSpace.s1,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _Badge(
                                glyph: summary.isPdf ? AvaGlyphKind.document : AvaGlyphKind.library,
                                label: summary.isPdf ? l.sourcePdf : l.sourceImage,
                              ),
                              if (summary.pinned)
                                _Badge(glyph: AvaGlyphKind.pinned, label: l.filterPinned, accent: true),
                              Text(
                                formatStamp(summary.updatedAt),
                                textDirection: TextDirection.ltr,
                                style: ava.text.data.copyWith(color: p.textSecondary),
                              ),
                            ],
                          ),
                          const SizedBox(height: AvaSpace.s1),
                          Text(
                            '${l.readingsCount(summary.analysisCount)} · ${l.questionsCount((summary.messageCount + 1) ~/ 2)}',
                            style: ava.text.small,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          GlyphButton(
            key: ValueKey('menu-${summary.id}'),
            glyph: AvaGlyphKind.more,
            label: l.actionsFor(title),
            onPressed: onMenu,
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.glyph, required this.label, this.accent = false});
  final AvaGlyphKind glyph;
  final String label;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s2, vertical: 2),
      decoration: BoxDecoration(
        color: accent ? p.ionSubtle : p.sunken,
        borderRadius: BorderRadius.circular(AvaRadius.round),
        border: Border.all(color: accent ? p.ion.withValues(alpha: 0.6) : p.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AvaGlyph(glyph, size: 14, color: accent ? p.ion : p.textSecondary),
          const SizedBox(width: AvaSpace.s1),
          Text(label, style: ava.text.label.copyWith(color: p.textPrimary, fontSize: 13)),
        ],
      ),
    );
  }
}

class _LoadMore extends StatelessWidget {
  const _LoadMore({required this.state, required this.onLoadMore, required this.origin});
  final HistoryState state;
  final VoidCallback onLoadMore;
  final String origin;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    if (!state.hasMore) {
      return Padding(
        padding: const EdgeInsetsDirectional.all(AvaSpace.s5),
        child: Center(child: Text(l.endOfList(state.items.length), style: ava.text.small)),
      );
    }
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: AvaSpace.s4),
      child: Column(
        children: [
          if (state.loadMoreError != null) ...[
            AvaMessage(tone: MessageTone.danger, text: describeApiError(l, state.loadMoreError!, origin: origin)),
            const SizedBox(height: AvaSpace.s2),
          ],
          if (state.loadingMore)
            const IrisView(state: IrisState.analysing, size: 28)
          else
            AvaButton.secondary(key: const ValueKey('load-more'), label: l.loadMore, onPressed: onLoadMore),
        ],
      ),
    );
  }
}
