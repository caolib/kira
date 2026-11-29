import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/novel_reading_progress.dart';
import '../pages/comic_detail_page.dart'
    show chapterTileExtent, comicDetailInfoPaneWidth, comicDetailUsesTwoPane;
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import 'comic_info_chips.dart';

class LocalNovelDetailHeader extends StatelessWidget {
  const LocalNovelDetailHeader({
    super.key,
    required this.title,
    required this.authors,
    required this.cover,
    this.metadataTags = const [],
  });

  final String title;
  final List<String> authors;
  final Widget cover;
  final List<Widget> metadataTags;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: AppRadius.mdR,
            child: SizedBox(width: 120, height: 160, child: cover),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (authors.isNotEmpty || metadataTags.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final author in authors)
                        InfoChip(
                          icon: Icons.person_outline,
                          label: author,
                          color: cs.primaryContainer,
                          textColor: cs.onPrimaryContainer,
                        ),
                      ...metadataTags,
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class LocalNovelDetailLayout extends StatelessWidget {
  const LocalNovelDetailLayout({
    super.key,
    required this.infoSlivers,
    required this.volumeSlivers,
    this.resumeButton,
  });

  final List<Widget> infoSlivers;
  final List<Widget> volumeSlivers;
  final Widget? resumeButton;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final Widget content;
    if (comicDetailUsesTwoPane(size)) {
      final cs = Theme.of(context).colorScheme;
      content = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: comicDetailInfoPaneWidth(size),
            child: CustomScrollView(slivers: infoSlivers),
          ),
          VerticalDivider(
            width: 1,
            thickness: 1,
            color: cs.outlineVariant.withValues(alpha: 0.6),
          ),
          Expanded(child: CustomScrollView(slivers: volumeSlivers)),
        ],
      );
    } else {
      content = CustomScrollView(slivers: [...infoSlivers, ...volumeSlivers]);
    }
    return Stack(
      children: [
        content,
        if (resumeButton case final button?)
          Positioned(
            right: AppSpacing.lg,
            bottom: AppSpacing.lg,
            child: button,
          ),
      ],
    );
  }
}

class LocalNovelVolumeGrid extends StatelessWidget {
  const LocalNovelVolumeGrid({
    super.key,
    required this.title,
    required this.itemCount,
    required this.itemBuilder,
    this.trailing,
    this.bottomPadding = AppSpacing.xxl,
  });

  final String title;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final Widget? trailing;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: tt.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            bottomPadding,
          ),
          sliver: SliverGrid(
            delegate: SliverChildBuilderDelegate(
              itemBuilder,
              childCount: itemCount,
            ),
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 150,
              mainAxisExtent: chapterTileExtent(
                MediaQuery.textScalerOf(context).scale(1),
              ),
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
            ),
          ),
        ),
      ],
    );
  }
}

/// Older records can have an anchor without a measured ratio. Never display
/// those as 0%, and never round a not-quite-finished volume up to 100%.
String? localNovelProgressPercent(NovelReadingProgress progress) {
  final ratio = progress.progress;
  if (ratio == 0 &&
      (progress.entryIndex > 0 ||
          progress.paragraphIndex > 0 ||
          progress.paragraphAlignment < 0)) {
    return null;
  }
  if (ratio == 1) return '100.00';
  final percent = ratio * 100;
  final capped = ratio < 1 && percent > 99.99 ? 99.99 : percent;
  return capped.toStringAsFixed(2);
}

class LocalNovelResumeButton extends StatelessWidget {
  const LocalNovelResumeButton({
    super.key,
    required this.heroTag,
    required this.locationName,
    required this.progress,
    required this.onPressed,
  });

  final Object heroTag;
  final String locationName;
  final NovelReadingProgress progress;
  final VoidCallback onPressed;

  String? get _percent => localNovelProgressPercent(progress);

  @override
  Widget build(BuildContext context) {
    final label = [
      locationName,
      if (_percent case final percent?) '$percent%',
    ].where((part) => part.isNotEmpty).join(' · ');
    return FloatingActionButton.extended(
      heroTag: heroTag,
      onPressed: onPressed,
      icon: const Icon(Icons.play_arrow, size: AppIconSize.lg),
      label: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 220),
        child: Text(
          label.isEmpty
              ? AppLocalizations.of(context)!.novelContinueReading
              : label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
