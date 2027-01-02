import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../providers/local_bookshelf_providers.dart';
import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../utils/adaptive_motion.dart';
import '../utils/app_logger.dart';
import '../utils/local_bookshelf_state.dart';
import '../utils/screen_layout.dart';
import '../utils/toast.dart';
import '../widgets/branch_bottom_slack.dart';
import '../widgets/collapsible_content.dart';
import '../widgets/epub_import_fab.dart';
import '../widgets/nav_bar_inset.dart';
import '../widgets/section_header.dart';
import 'epub_library_page.dart';
import 'local_comics_page.dart';
import 'local_novels_page.dart';

/// One scrollable offline shelf; each source retains its own cards and actions.
class LocalBookshelfPage extends ConsumerStatefulWidget {
  const LocalBookshelfPage({super.key});

  @override
  ConsumerState<LocalBookshelfPage> createState() => _LocalBookshelfPageState();
}

class _LocalBookshelfPageState extends ConsumerState<LocalBookshelfPage> {
  late final _state = ref.read(localBookshelfStateProvider);
  Set<LocalBookshelfSection> _collapsed = Set.of(
    LocalBookshelfState.defaultCollapsed,
  );
  final _visited = <LocalBookshelfSection>{};
  bool _loading = true;
  bool _updating = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final collapsed = await _state.readCollapsed();
      if (!mounted) return;
      setState(() => _collapsed = collapsed);
    } catch (error, stack) {
      _reportFailure(error, stack);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _visited.addAll(
            LocalBookshelfSection.values.where(
              (section) => !_collapsed.contains(section),
            ),
          );
        });
      }
    }
  }

  Future<void> _toggle(LocalBookshelfSection section) async {
    if (_loading || _updating) return;
    final previous = Set<LocalBookshelfSection>.of(_collapsed);
    setState(() {
      _updating = true;
      if (!_collapsed.add(section)) _collapsed.remove(section);
      if (!_collapsed.contains(section)) _visited.add(section);
    });
    try {
      await _state.saveCollapsed(_collapsed);
    } catch (error, stack) {
      if (mounted) setState(() => _collapsed = previous);
      _reportFailure(error, stack);
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  void _reportFailure(Object error, StackTrace stack) {
    unawaited(
      AppLogger.instance.recordWarning(
        error,
        stackTrace: stack,
        source: 'local_bookshelf.fold',
      ),
    );
    if (mounted) {
      showToast(
        context,
        AppLocalizations.of(
          context,
        )!.bookshelfLocalStateFailed(error.toString()),
        isError: true,
      );
    }
  }

  Widget _source(LocalBookshelfSection section, Widget imported) =>
      switch (section) {
        LocalBookshelfSection.comic => LocalComicsPage(
          embedded: true,
          asSliver: true,
          downloads: ref.read(comicDownloadManagerProvider),
        ),
        LocalBookshelfSection.novel => const LocalNovelsPage(
          embedded: true,
          asSliver: true,
        ),
        LocalBookshelfSection.imported => KeyedSubtree(
          key: const ValueKey('local_bookshelf_imported_content'),
          child: imported,
        ),
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final hp = ScreenLayout.horizontalPadding(MediaQuery.sizeOf(context).width);
    final reducedMotion = prefersReducedMotion(context);
    final canToggle = !_loading && !_updating;
    String label(LocalBookshelfSection section) => switch (section) {
      LocalBookshelfSection.comic => l10n.comicTabLabel,
      LocalBookshelfSection.novel => l10n.novelTitle,
      LocalBookshelfSection.imported => l10n.bookshelfLocalImportedSection,
    };
    IconData icon(LocalBookshelfSection section) => switch (section) {
      LocalBookshelfSection.comic => AppGlyph.comic,
      LocalBookshelfSection.novel => AppGlyph.novel,
      LocalBookshelfSection.imported => AppGlyph.importBooks,
    };

    Widget sectionSliver(LocalBookshelfSection section, Widget imported) {
      final expanded = !_loading && !_collapsed.contains(section);
      return SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                hp,
                AppSpacing.sm,
                hp,
                AppSpacing.sm,
              ),
              child: Material(
                color: expanded ? Colors.transparent : cs.surfaceBright,
                borderRadius: AppRadius.resolve(context, AppRadius.mdR),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                  child: Semantics(
                    key: ValueKey('local_bookshelf_section_${section.name}'),
                    expanded: expanded,
                    enabled: canToggle,
                    child: SectionHeader(
                      title: label(section),
                      icon: icon(section),
                      onTap: () => unawaited(_toggle(section)),
                      tapEnabled: canToggle,
                      trailing: AnimatedRotation(
                        key: ValueKey(reducedMotion),
                        turns: expanded ? 0.5 : 0,
                        duration: adaptiveDuration(
                          context,
                          const Duration(milliseconds: 180),
                        ),
                        curve: Curves.easeOut,
                        child: Icon(
                          AppGlyph.expand,
                          size: AppIconSize.xl,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          CollapsibleContent.sliver(
            expanded: expanded,
            child: _visited.contains(section)
                ? _source(section, imported)
                : const SliverToBoxAdapter(child: SizedBox.shrink()),
          ),
        ],
      );
    }

    return EpubLibraryPage(
      sectionExpanded:
          !_loading && !_collapsed.contains(LocalBookshelfSection.imported),
      shelfBuilder: (context, imported, fab) => SafeArea(
        top: false,
        bottom: false,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomScrollView(
              key: const PageStorageKey('local_bookshelf_sections'),
              slivers: [
                for (final section in LocalBookshelfSection.values)
                  sectionSliver(section, imported),
                SliverToBoxAdapter(
                  child: BranchBottomSlack(
                    extra: fab == null
                        ? AppSpacing.lg
                        : EpubImportFab.bottomSlack,
                  ),
                ),
              ],
            ),
            if (fab != null)
              Positioned(
                right: AppSpacing.lg,
                bottom: AppSpacing.lg + NavBarInset.of(context),
                child: fab,
              ),
          ],
        ),
      ),
    );
  }
}
