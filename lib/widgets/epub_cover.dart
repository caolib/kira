import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/epub_providers.dart';
import 'novel_widgets.dart';

/// The book ID resolves against the current device's library, not a saved path.
class EpubCover extends ConsumerWidget {
  const EpubCover({super.key, required this.bookId, this.withSurface = false});

  final String bookId;
  final bool withSurface;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = ref.watch(epubCoverProvider(bookId)).asData?.value?.path ?? '';
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return NovelCover(
          url: '',
          localPath: path,
          localCacheWidth: width.isFinite && width > 0
              ? (width * MediaQuery.devicePixelRatioOf(context)).ceil()
              : null,
          withSurface: withSurface,
        );
      },
    );
  }
}
