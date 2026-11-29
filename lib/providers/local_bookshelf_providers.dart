import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../utils/download_manager.dart';
import '../utils/local_bookshelf_state.dart';
import 'epub_providers.dart';
import 'novel_providers.dart';

final localBookshelfStateProvider = Provider<LocalBookshelfState>(
  (ref) => LocalBookshelfState(),
);

final comicDownloadManagerProvider = Provider<DownloadManager>(
  (ref) => DownloadManager(),
);

int _localCount(Ref ref, ChangeNotifier source, int Function() count) {
  final changed = ref.invalidateSelf;
  source.addListener(changed);
  ref.onDispose(() => source.removeListener(changed));
  return count();
}

/// Reads the loaded comic manifest without per-book metadata I/O.
final localComicWorksCountProvider = Provider<int>((ref) {
  final downloads = ref.watch(comicDownloadManagerProvider);
  return _localCount(ref, downloads, () => downloads.localComicCount);
});

final localNovelWorksCountProvider = Provider<int>((ref) {
  final downloads = ref.watch(novelDownloadManagerProvider);
  return _localCount(ref, downloads, () => downloads.localNovels.length);
});

final localBookshelfTotalProvider = Provider<int>((ref) {
  final int comics = ref.watch(localComicWorksCountProvider);
  final int novels = ref.watch(localNovelWorksCountProvider);
  final int epubs = ref.watch(
    epubBookGroupsProvider.select<int>((state) => state.value?.length ?? 0),
  );
  return comics + novels + epubs;
});
