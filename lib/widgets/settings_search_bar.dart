import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_glyph.dart';
import 'app_hero.dart';

/// Shared by the profile entry and the search page for the expand transition.
const settingsSearchBarHeroTag = 'settings-search-bar';

/// A pressable search field entry styled like [SearchBar].
///
/// It is intentionally not focusable: tapping expands the shared field into
/// the dedicated search page instead of opening a keyboard over the entry.
class SettingsSearchEntryBar extends StatelessWidget {
  const SettingsSearchEntryBar({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final searchTheme = SearchBarTheme.of(context);
    return AppHero(
      tag: settingsSearchBarHeroTag,
      child: Material(
        color:
            searchTheme.backgroundColor?.resolve(const {}) ??
            Theme.of(context).colorScheme.surfaceContainerHigh,
        // 入口不接收焦点，裁剪轮廓与内部 SearchBar 的常态形状保持一致。
        shape: searchTheme.shape?.resolve(const {}) ?? const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          button: true,
          label: l10n.settingsSearchTitle,
          excludeSemantics: true,
          child: InkWell(
            onTap: onTap,
            child: AbsorbPointer(
              child: ExcludeFocus(
                child: SearchBar(
                  leading: const Icon(AppGlyph.search),
                  hintText: l10n.settingsSearchTitle,
                  elevation: const WidgetStatePropertyAll(0),
                  backgroundColor: const WidgetStatePropertyAll(
                    Colors.transparent,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
