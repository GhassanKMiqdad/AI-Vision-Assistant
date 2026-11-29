import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/motion/motion.dart';
import '../../core/routing/router.dart';
import '../../core/theme/ava_theme.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/glyphs.dart';
import '../../core/widgets/iris_view.dart';
import '../../core/widgets/notices.dart';
import '../../core/widgets/plate_header.dart';
import '../../core/widgets/primitives.dart';
import '../../core/widgets/scaffold.dart';
import '../../core/widgets/viewfinder.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../session/session_controller.dart';
import 'history_controller.dart';

/// The archive index. One hero moment: the index itself.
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
    final ava = AvaTheme.of(context);
    final choice = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: l.cancel,
      barrierColor: ava.palette.scrim,
      transitionDuration: context.motion(AvaDurations.base),
      pageBuilder: (context, _, _) => _ActionSheet(
        title: s.title.isEmpty ? l.untitled : s.title,
        actions: [
          ('pin', s.pinned ? l.unpin : l.pin, s.pinned ? AvaGlyphKind.pinned : AvaGlyphKind.pin, false),
          ('delete', l.delete, AvaGlyphKind.trash, true),
        ],
        cancel: l.cancel,
      ),
      transitionBuilder: (context, a, _, child) => FadeTransition(opacity: a, child: child),
    );
    if (!mounted) return;
    if (choice == 'delete') await _confirmDelete(s);
    if (choice == 'pin') {
      try {
        await ref.read(historyControllerProvider.notifier).togglePin(s.id);
      } on ApiException catch (e) {
        if (mounted) showAvaToast(context, describeApiError(l, e, origin: _origin));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final async = ref.watch(historyControllerProvider);
    final ctrl = ref.read(historyControllerProvider.notifier);
    final pinnedOnly = async.value?.pinnedOnly ?? false;

    final header = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s5, AvaSpace.s5, AvaSpace.s5, AvaSpace.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(l.navArchive, style: ava.text.displayL)),
          const SizedBox(height: AvaSpace.s1),
          Text(l.archiveLede, style: ava.text.small),
          const SizedBox(height: AvaSpace.s5),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(bottom: 12, end: AvaSpace.s2),
                child: AvaGlyph(AvaGlyphKind.search, size: 18, color: p.textSecondary),
              ),
              Expanded(
                child: Semantics(
                  label: l.searchHint,
                  child: TextField(
                    key: const ValueKey('archive-search'),
                    controller: _search,
                    onChanged: _onSearch,
                    textInputAction: TextInputAction.search,
                    style: ava.text.bodyL,
                    decoration: InputDecoration(
                      hintText: l.searchHint,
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
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AvaSpace.s3),
          AvaSegmented<bool>(
            semanticLabel: l.filterPinned,
            value: pinnedOnly,
            options: [(false, l.filterAll), (true, l.filterPinned)],
            onChanged: ctrl.setPinnedOnly,
          ),
        ],
      ),
    );

    Widget body;
    if (async.isLoading && !async.hasValue) {
      body = SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsetsDirectional.all(AvaSpace.s5),
          child: StateNotice(kind: NoticeKind.loading, compact: true, title: l.archiveLoading),
        ),
      );
    } else if (async.hasError && !async.hasValue) {
      final e = async.error;
      body = SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsetsDirectional.all(AvaSpace.s5),
          child: StateNotice(
            kind: NoticeKind.error,
            title: l.archiveFailed,
            body: e is ApiException ? describeApiError(l, e, origin: _origin) : l.errGeneric,
            actionLabel: l.tryAgain,
            onAction: () => ref.invalidate(historyControllerProvider),
          ),
        ),
      );
    } else {
      final s = async.requireValue;
      if (s.items.isEmpty) {
        body = SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsetsDirectional.all(AvaSpace.s5),
            child: s.filtered
                ? StateNotice(kind: NoticeKind.empty, title: l.archiveNoMatchTitle, body: l.archiveNoMatchBody)
                : StateNotice(
                    kind: NoticeKind.empty,
                    title: l.archiveEmptyTitle,
                    body: l.archiveEmptyBody,
                    actionLabel: l.actionCapture,
                    onAction: () => context.go(Routes.workspace),
                  ),
          ),
        );
      } else {
        body = SliverList.builder(
          itemCount: s.items.length + 1,
          itemBuilder: (context, i) {
            if (i == s.items.length) {
              return _LoadMore(state: s, onLoadMore: ctrl.loadMore, origin: _origin);
            }
            final item = s.items[i];
            return Dismissible(
              key: ValueKey('row-${item.id}'),
              direction: DismissDirection.endToStart,
              confirmDismiss: (_) async {
                await _confirmDelete(item);
                return false;
              },
              background: Container(
                color: p.danger.withValues(alpha: 0.14),
                alignment: AlignmentDirectional.centerEnd,
                padding: const EdgeInsetsDirectional.only(end: AvaSpace.s5),
                child: AvaGlyph(AvaGlyphKind.trash, color: p.danger),
              ),
              child: _ArchiveRow(
                summary: item,
                onOpen: () => context.push(Routes.session(item.id)),
                onMenu: () => _actions(item),
              ),
            );
          },
        );
      }
    }

    return AvaScaffold(
      topBar: AvaTopBar(
        leading: const BackGlyphButton(),
        title: TopBarTitle(l.navArchive),
        actions: [
          GlyphButton(
            glyph: AvaGlyphKind.settings,
            label: l.navSettings,
            onPressed: () => context.push(Routes.settings),
          ),
        ],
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
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: header),
            const SliverToBoxAdapter(child: HairlineDivider()),
            body,
          ],
        ),
      ),
    );
  }
}

class _ArchiveRow extends ConsumerWidget {
  const _ArchiveRow({required this.summary, required this.onOpen, required this.onMenu});
  final SessionSummary summary;
  final VoidCallback onOpen;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    final title = summary.title.isEmpty ? l.untitled : summary.title;
    final thumb = ref.watch(sessionImageProvider(summary.id));
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.hairline)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: AvaPressable(
              onTap: onOpen,
              onLongPress: onMenu,
              semanticLabel: l.openPlate(title),
              radius: 0,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s5, AvaSpace.s4, AvaSpace.s3, AvaSpace.s4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox.square(
                      dimension: 72,
                      child: Viewfinder(
                        inset: 6,
                        bracket: 8,
                        cropMarks: false,
                        child: ColoredBox(
                          color: p.sunken,
                          child: thumb.when(
                            data: (b) => Hero(
                              tag: 'plate-image-${summary.id}',
                              child: Image.memory(b, fit: BoxFit.cover, cacheWidth: 180, gaplessPlayback: true),
                            ),
                            loading: () => const SizedBox.expand(),
                            error: (_, _) =>
                                Center(child: AvaGlyph(AvaGlyphKind.library, size: 18, color: p.textTertiary)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AvaSpace.s4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: AvaSpace.s3,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (summary.pinned) AvaGlyph(AvaGlyphKind.pinned, size: 12, color: p.ion),
                              Text(
                                l.plateNumber(formatPlateNumber(summary.plateNumber)),
                                style: ava.text.data.copyWith(color: p.textPrimary),
                              ),
                              Text(
                                formatStamp(summary.updatedAt),
                                style: ava.text.data.copyWith(color: p.textTertiary),
                              ),
                            ],
                          ),
                          const SizedBox(height: AvaSpace.s1),
                          Text(
                            title,
                            style: ava.text.title.copyWith(
                              fontFamily: ava.text.displayM.fontFamily,
                              fontFamilyFallback: ava.text.displayM.fontFamilyFallback,
                              fontWeight: ava.text.displayM.fontWeight,
                              fontVariations: ava.text.displayM.fontVariations,
                              fontSize: ava.text.title.fontSize! * (ava.text.isArabic ? 0.95 : 1.12),
                            ),
                          ),
                          if (summary.snippet != null && summary.snippet!.isNotEmpty) ...[
                            const SizedBox(height: AvaSpace.s1),
                            Text(summary.snippet!, maxLines: 2, overflow: TextOverflow.ellipsis, style: ava.text.small),
                          ],
                          const SizedBox(height: AvaSpace.s2),
                          Text(
                            '${l.readingsCount(summary.analysisCount)} · ${l.questionsCount((summary.messageCount + 1) ~/ 2)} · ${ltr(summary.sourceKind.toUpperCase())}',
                            style: ava.text.data.copyWith(color: p.textTertiary, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(top: AvaSpace.s3, end: AvaSpace.s2),
            child: GlyphButton(glyph: AvaGlyphKind.more, label: l.actionsFor(title), onPressed: onMenu),
          ),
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
        padding: const EdgeInsetsDirectional.all(AvaSpace.s6),
        child: Center(
          child: Text('—  ${state.items.length}  —', style: ava.text.data.copyWith(color: ava.palette.textTertiary)),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsetsDirectional.all(AvaSpace.s5),
      child: Column(
        children: [
          if (state.loadMoreError != null)
            Text(
              describeApiError(l, state.loadMoreError!, origin: origin),
              style: ava.text.small.copyWith(color: ava.palette.danger),
            ),
          if (state.loadingMore)
            const IrisView(state: IrisState.analysing, size: 28)
          else
            AvaButton.quiet(label: l.loadMore, onPressed: onLoadMore),
        ],
      ),
    );
  }
}

class _ActionSheet extends StatelessWidget {
  const _ActionSheet({required this.title, required this.actions, required this.cancel});
  final String title;
  final List<(String, String, AvaGlyphKind, bool)> actions;
  final String cancel;

  @override
  Widget build(BuildContext context) {
    final ava = AvaTheme.of(context);
    final p = ava.palette;
    return Align(
      alignment: Alignment.bottomCenter,
      child: SafeArea(
        child: Container(
          margin: const EdgeInsetsDirectional.all(AvaSpace.s3),
          constraints: const BoxConstraints(maxWidth: 520),
          decoration: BoxDecoration(
            color: p.raised,
            border: Border.all(color: p.hairline),
            borderRadius: BorderRadius.circular(AvaRadius.instrument),
          ),
          child: Semantics(
            scopesRoute: true,
            namesRoute: true,
            label: title,
            explicitChildNodes: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(AvaSpace.s5, AvaSpace.s4, AvaSpace.s5, AvaSpace.s3),
                  child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: ava.text.title),
                ),
                const HairlineDivider(),
                for (final (id, label, glyph, danger) in actions)
                  AvaPressable(
                    onTap: () => Navigator.of(context).pop(id),
                    semanticLabel: label,
                    excludeChildSemantics: true,
                    radius: 0,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.symmetric(horizontal: AvaSpace.s5, vertical: AvaSpace.s4),
                      child: Row(
                        children: [
                          AvaGlyph(glyph, color: danger ? p.danger : p.textPrimary),
                          const SizedBox(width: AvaSpace.s4),
                          Expanded(
                            child: Text(label, style: ava.text.body.copyWith(color: danger ? p.danger : p.textPrimary)),
                          ),
                        ],
                      ),
                    ),
                  ),
                const HairlineDivider(),
                AvaPressable(
                  onTap: () => Navigator.of(context).pop(),
                  semanticLabel: cancel,
                  excludeChildSemantics: true,
                  radius: 0,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.all(AvaSpace.s4),
                    child: Center(
                      child: Text(cancel, style: ava.text.label.copyWith(color: p.textSecondary)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
