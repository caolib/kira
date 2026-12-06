import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/epub_providers.dart';
import '../../repositories/epub_library.dart';
import '../../theme/app_icon_sizes.dart';
import '../../theme/app_spacing.dart';

Future<String?> editEpubGroupName(
  BuildContext context, {
  required List<EpubBookGroup> groups,
}) => showDialog<String>(
  context: context,
  builder: (_) => _EpubGroupNameDialog(groups: groups),
);

class _EpubGroupNameDialog extends StatefulWidget {
  const _EpubGroupNameDialog({required this.groups});

  final List<EpubBookGroup> groups;

  @override
  State<_EpubGroupNameDialog> createState() => _EpubGroupNameDialogState();
}

class _EpubGroupNameDialogState extends State<_EpubGroupNameDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _controller = TextEditingController(
    text: widget.groups.first.title,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      Navigator.pop(context, _controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final merging = widget.groups.length > 1;
    final titles = widget.groups.map((group) => group.title).toSet();
    return AlertDialog(
      scrollable: true,
      title: Text(merging ? l10n.epubMergeWorksTitle : l10n.epubRenameGroup),
      content: Form(
        key: _formKey,
        child: TextFormField(
          key: const ValueKey('epub-group-name'),
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: l10n.epubGroupName,
            suffixIcon: titles.length < 2
                ? null
                : PopupMenuButton<String>(
                    tooltip: l10n.epubChooseGroupName,
                    onSelected: (title) {
                      _controller.value = TextEditingValue(
                        text: title,
                        selection: TextSelection.collapsed(
                          offset: title.length,
                        ),
                      );
                    },
                    itemBuilder: (_) => [
                      for (final title in titles)
                        PopupMenuItem(value: title, child: Text(title)),
                    ],
                    icon: const Icon(Icons.arrow_drop_down),
                  ),
          ),
          validator: (value) => value == null || value.trim().isEmpty
              ? l10n.epubGroupNameRequired
              : null,
          onFieldSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancelButton),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(merging ? l10n.epubMergeWorks : l10n.confirmButton),
        ),
      ],
    );
  }
}

Future<List<String>?> reorderEpubVolumes(
  BuildContext context,
  EpubBookGroup group,
) => showDialog<List<String>>(
  context: context,
  builder: (_) => _EpubVolumeOrderDialog(group: group),
);

class _EpubVolumeOrderDialog extends StatefulWidget {
  const _EpubVolumeOrderDialog({required this.group});

  final EpubBookGroup group;

  @override
  State<_EpubVolumeOrderDialog> createState() => _EpubVolumeOrderDialogState();
}

class _EpubVolumeOrderDialogState extends State<_EpubVolumeOrderDialog> {
  late final _books = List<EpubBook>.of(widget.group.books);

  void _move(int from, int to) => setState(() {
    _books.insert(to, _books.removeAt(from));
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final size = MediaQuery.sizeOf(context);
    return AlertDialog(
      title: Text(l10n.epubReorderVolumes),
      contentPadding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      content: SizedBox(
        width: 480,
        height: (size.height * .5).clamp(120, 480).toDouble(),
        child: ReorderableListView.builder(
          key: const ValueKey('epub-volume-order'),
          buildDefaultDragHandles: false,
          onReorderItem: _move,
          itemCount: _books.length,
          itemBuilder: (context, index) {
            final book = _books[index];
            return ListTile(
              key: ValueKey('epub-order-${book.id}'),
              contentPadding: const EdgeInsetsDirectional.only(
                start: AppSpacing.lg,
              ),
              title: Text(
                epubVolumeLabel(book, widget.group, l10n),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: l10n.epubMoveVolumeUp,
                    onPressed: index == 0
                        ? null
                        : () => _move(index, index - 1),
                    icon: const Icon(Icons.arrow_upward, size: AppIconSize.lg),
                  ),
                  IconButton(
                    tooltip: l10n.epubMoveVolumeDown,
                    onPressed: index == _books.length - 1
                        ? null
                        : () => _move(index, index + 1),
                    icon: const Icon(
                      Icons.arrow_downward,
                      size: AppIconSize.lg,
                    ),
                  ),
                  ReorderableDragStartListener(
                    index: index,
                    child: Tooltip(
                      message: l10n.epubDragVolume,
                      child: const SizedBox(
                        width: 48,
                        height: 48,
                        child: Icon(Icons.drag_handle, size: AppIconSize.xl),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancelButton),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, [for (final book in _books) book.id]),
          child: Text(l10n.confirmButton),
        ),
      ],
    );
  }
}

Future<bool> confirmEpubVolumesDetach(BuildContext context, int count) async {
  final l10n = AppLocalizations.of(context)!;
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(l10n.epubDetachVolumes),
          content: Text(l10n.epubDetachVolumesConfirm(count)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.cancelButton),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.confirmButton),
            ),
          ],
        ),
      ) ??
      false;
}
