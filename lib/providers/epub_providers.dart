import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../models/novel.dart';
import '../models/novel_reading_progress.dart';
import '../repositories/epub_grouping_store.dart';
import '../repositories/epub_library.dart';
import '../utils/app_logger.dart';
import '../utils/novel_chapter_display.dart';

final epubLibraryProvider = Provider<EpubLibrary>((ref) => EpubLibrary());

final epubGroupingStoreProvider = Provider<EpubGroupingStore>(
  (ref) => EpubGroupingStore(),
);

final epubBookGroupsProvider = FutureProvider.autoDispose<List<EpubBookGroup>>((
  ref,
) async {
  final store = ref.watch(epubGroupingStoreProvider);
  void onChanged() => ref.invalidateSelf();
  store.addListener(onChanged);
  ref.onDispose(() => store.removeListener(onChanged));
  return store.groupBooks(await ref.watch(epubLibraryProvider).listBooks());
}, retry: (_, _) => null);

final epubGroupsByBookProvider =
    Provider.autoDispose<Map<String, EpubBookGroup>>((ref) {
      final groups = ref.watch(epubBookGroupsProvider).value ?? const [];
      return {
        for (final group in groups)
          if (group.books.length > 1 || group.isManual)
            for (final book in group.books) book.id: group,
      };
    });

String epubGroupAuthor(EpubBookGroup group) => group.books
    .map((book) => book.author.trim())
    .firstWhere((author) => author.isNotEmpty, orElse: () => '');

String epubVolumeLabel(
  EpubBook book,
  EpubBookGroup group,
  AppLocalizations l10n,
) {
  final number = book.volumeNumber;
  final title = book.title.trim();
  final series = group.title.trim();
  if (number == null && !book.isSeriesSpecial) return title;
  final position = number == null
      ? null
      : number == number.truncate()
      ? number.toInt().toString()
      : number.toString();
  if (title == series && position != null) {
    return l10n.epubVolumeNumber(position);
  }
  if (title.startsWith(series)) {
    final match = _seriesTitleSeparator.matchAsPrefix(title, series.length);
    if (match != null && match.end < title.length) {
      final suffix = title.substring(match.end);
      return suffix == position ? l10n.epubVolumeNumber(suffix) : suffix;
    }
  }
  return title;
}

final _seriesTitleSeparator = RegExp(r'[\s　·・:：]+');

/// History only needs the saved chapter index, not the EPUB body or images.
final epubHistoryIndexProvider = FutureProvider.autoDispose
    .family<NovelVolumeDetail?, String>((ref, id) async {
      final source = ref.watch(epubReaderSourceProvider);
      try {
        return await source.loadVolumeDetail(id, EpubLibrary.volumeId);
      } catch (error, stack) {
        if (error is! EpubException || error.error != EpubError.notFound) {
          unawaited(
            AppLogger.instance.recordWarning(
              error,
              stackTrace: stack,
              source: 'epub_library.history_index',
            ),
          );
        }
        return null;
      }
    });

/// The local history card and the resume tile display the same EPUB labels.
({String book, String volume, String chapter}) watchEpubHistoryLabels(
  WidgetRef ref,
  NovelReadingProgress progress,
  AppLocalizations l10n,
) {
  final id = progress.pathWord;
  final detail = ref.watch(epubHistoryIndexProvider(id)).value;
  final chapter = detail == null
      ? novelHistoryChapter(
          bookName: progress.name,
          volumeName: progress.volumeName,
          chapterName: progress.chapterName,
        )
      : epubChapterName(
          detail,
          entryIndex: progress.entryIndex,
          paragraphIndex: progress.paragraphIndex,
        );
  final group = ref.watch(epubGroupsByBookProvider)[id];
  if (group == null) {
    return (
      book: progress.name.trim().isEmpty ? id : progress.name,
      volume: progress.volumeName,
      chapter: chapter,
    );
  }
  final book = group.books.firstWhere((book) => book.id == id);
  return (
    book: group.title,
    volume: epubVolumeLabel(book, group, l10n),
    chapter: chapter,
  );
}

final epubCoverProvider = FutureProvider.autoDispose.family<File?, String>((
  ref,
  id,
) async {
  final library = ref.watch(epubLibraryProvider);
  try {
    return await library.coverFile(id);
  } catch (error, stack) {
    unawaited(
      AppLogger.instance.recordWarning(
        error,
        stackTrace: stack,
        source: 'epub_library.cover',
      ),
    );
    return null;
  }
});

/// Refresh the shelf, count, series and history once after a write, even if
/// the page that started the operation has already been popped.
final epubLibraryInvalidatorProvider =
    Provider<void Function(Iterable<String>)>(
      (ref) => (bookIds) {
        if (!ref.mounted) return;
        for (final id in bookIds) {
          ref.invalidate(epubCoverProvider(id));
          ref.invalidate(epubHistoryIndexProvider(id));
        }
        ref.invalidate(epubBookGroupsProvider);
      },
    );

/// 同一 provider scope 内复用阅读源，进度和书签仍由小说读器管理。
final epubReaderSourceProvider = Provider<EpubNovelReaderSource>(
  (ref) => EpubNovelReaderSource(ref.watch(epubLibraryProvider)),
);

String epubErrorMessage(
  Object? error, {
  required AppLocalizations l10n,
  String? fallback,
}) {
  if (error is EpubException) {
    return switch (error.error) {
      EpubError.drm => l10n.epubErrorDrm,
      EpubError.fixedLayout => l10n.epubPageSizeUnavailable,
      EpubError.tooLarge => l10n.epubErrorTooLarge,
      EpubError.corrupted => l10n.epubErrorCorrupted,
      EpubError.notFound => l10n.epubErrorNotFound,
      EpubError.io => l10n.epubErrorIo,
      EpubError.sourceUnavailable => l10n.epubErrorSourceUnavailable,
      EpubError.sourceChanged => l10n.epubErrorSourceChanged,
      EpubError.sourceDeleteDenied => l10n.epubErrorSourceDeleteDenied,
      EpubError.originalDeleted => l10n.epubErrorOriginalDeleted,
    };
  }
  if (error is FileSystemException) {
    final detail = (error.osError?.message ?? error.message).trim();
    return detail.isEmpty ? l10n.epubErrorIo : l10n.epubErrorIoDetail(detail);
  }
  final detail =
      (error is PlatformException
              ? error.message ?? error.code
              : error?.toString())
          ?.trim();
  return detail == null || detail.isEmpty
      ? fallback ?? l10n.epubErrorIo
      : detail;
}
