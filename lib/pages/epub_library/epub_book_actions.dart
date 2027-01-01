import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/app_localizations.dart';
import '../../repositories/epub_library.dart';
import '../../routing/route_contracts.dart';
import '../../theme/app_glyph.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_status_colors.dart';
import '../../utils/toast.dart';

Future<void> openEpubBook(
  BuildContext context,
  EpubBook book, {
  bool noDetailBelow = false,
}) => context.pushNamed<void>(
  AppRoutes.novelReader,
  pathParameters: {'pathWord': book.id, 'volumeId': EpubLibrary.volumeId},
  extra: NovelReaderExtra(
    name: book.title,
    resume: true,
    noDetailBelow: noDetailBelow,
  ),
);

enum EpubImportMode { copy, link }

enum EpubDeletion { entryOnly, withOriginal }

Future<EpubImportMode?> chooseEpubImportMode(
  BuildContext context,
  bool canLink,
) {
  if (!canLink) return Future.value(EpubImportMode.copy);
  return showDialog<EpubImportMode>(
    context: context,
    builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      return SimpleDialog(
        title: Text(l10n.epubImportMode),
        children: [
          ListTile(
            leading: const Icon(AppGlyph.copyText),
            title: Text(l10n.epubImportCopy),
            subtitle: Text(l10n.epubImportCopyDetail),
            onTap: () => Navigator.pop(context, EpubImportMode.copy),
          ),
          ListTile(
            leading: const Icon(AppGlyph.link),
            title: Text(l10n.epubImportLink),
            subtitle: Text(l10n.epubImportLinkDetail),
            onTap: () => Navigator.pop(context, EpubImportMode.link),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.lg),
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l10n.cancelButton),
              ),
            ),
          ),
        ],
      );
    },
  );
}

Future<EpubDeletion?> confirmEpubBookDeletion(
  BuildContext context,
  EpubBook book,
) => _confirmDeletion(
  context,
  (l10n) => book.isLinked
      ? l10n.epubDeleteLinkedContent(book.title)
      : l10n.epubDeleteContent(book.title),
  hasLinks: book.isLinked,
);

Future<EpubDeletion?> confirmEpubWorksDeletion(
  BuildContext context,
  int count, {
  required bool hasLinks,
}) => _confirmDeletion(
  context,
  (l10n) => hasLinks
      ? l10n.epubDeleteLinkedWorksContent(count)
      : l10n.epubDeleteWorksContent(count),
  hasLinks: hasLinks,
);

Future<EpubDeletion?> confirmEpubVolumesDeletion(
  BuildContext context,
  int count, {
  required bool hasLinks,
}) => _confirmDeletion(
  context,
  (l10n) => hasLinks
      ? l10n.epubDeleteLinkedVolumesContent(count)
      : l10n.epubDeleteVolumesContent(count),
  hasLinks: hasLinks,
);

Future<void> showEpubBatchFailures(
  BuildContext context,
  String title,
  List<(String, String)> failures,
) {
  final l10n = AppLocalizations.of(context)!;
  if (!TickerMode.valuesOf(context).enabled ||
      ModalRoute.isCurrentOf(context) != true) {
    showToast(context, '$title\n${failures.first.$2}', isError: true);
    return Future.value();
  }
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (name, reason) in failures)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text('$name\n$reason'),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.closeButton),
        ),
      ],
    ),
  );
}

Future<EpubDeletion?> _confirmDeletion(
  BuildContext context,
  String Function(AppLocalizations) content, {
  required bool hasLinks,
}) {
  var deleteOriginal = false;
  return showDialog<EpubDeletion>(
    context: context,
    builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      return StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          scrollable: true,
          title: Text(l10n.epubDeleteTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(content(l10n)),
              if (hasLinks)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(l10n.epubDeleteOriginal),
                  subtitle: Text(l10n.epubDeleteOriginalDetail),
                  value: deleteOriginal,
                  onChanged: (value) =>
                      setState(() => deleteOriginal = value ?? false),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.cancelButton),
            ),
            TextButton(
              onPressed: () => Navigator.pop(
                context,
                deleteOriginal
                    ? EpubDeletion.withOriginal
                    : EpubDeletion.entryOnly,
              ),
              style: TextButton.styleFrom(
                foregroundColor: AppStatusColors.danger(
                  Theme.of(context).colorScheme,
                ),
              ),
              child: Text(l10n.deleteButton),
            ),
          ],
        ),
      );
    },
  );
}
