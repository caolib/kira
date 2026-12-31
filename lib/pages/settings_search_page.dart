import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';
import '../providers/settings_search_provider.dart';
import '../settings/setting_search_entry.dart';
import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_spacing.dart';
import '../utils/app_logger.dart';
import '../utils/screen_layout.dart';
import '../utils/toast.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_hero.dart';
import '../widgets/settings_search_bar.dart';

class SettingsSearchPage extends ConsumerStatefulWidget {
  const SettingsSearchPage({super.key});

  @override
  ConsumerState<SettingsSearchPage> createState() => _SettingsSearchPageState();
}

class _SettingsSearchPageState extends ConsumerState<SettingsSearchPage> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _prerequisites = <String, Future<SettingSearchPrerequisite?>>{};
  String _query = '';
  String? _openingId;

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<SettingSearchPrerequisite?> _readPrerequisite(
    SettingSearchEntry entry,
  ) async {
    try {
      return await entry.prerequisite?.call();
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'settings_search.prerequisite',
        ),
      );
      rethrow;
    }
  }

  Future<void> _open(SettingSearchEntry entry) async {
    if (_openingId != null || !entry.supported) return;
    setState(() => _openingId = entry.id);
    try {
      // Recheck at activation rather than trusting a cached search result.
      final prerequisite = await _readPrerequisite(entry);
      if (!mounted) return;
      FocusManager.instance.primaryFocus?.unfocus();
      await context.pushNamed<void>(
        entry.route,
        queryParameters: {'setting': prerequisite?.targetId ?? entry.id},
      );
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'settings_search.open',
        ),
      );
      if (mounted) showToast(context, error.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _openingId = null;
          _prerequisites.clear();
        });
      }
    }
  }

  void _updateQuery(String query) {
    setState(() => _query = query);
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final matches = ref.read(settingsSearchIndexProvider).search(_query);
    final hp = ScreenLayout.horizontalPadding(MediaQuery.sizeOf(context).width);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                hp,
                AppSpacing.sm,
                hp,
                AppSpacing.md,
              ),
              child: Row(
                children: [
                  const AppBackButton(),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: AppHero(
                      tag: settingsSearchBarHeroTag,
                      child: SearchBar(
                        key: const ValueKey('settings-search-field'),
                        controller: _controller,
                        autoFocus: true,
                        hintText: l10n.settingsSearchHint,
                        leading: const Icon(AppGlyph.search),
                        elevation: const WidgetStatePropertyAll(0),
                        onChanged: _updateQuery,
                        onSubmitted: (_) =>
                            FocusManager.instance.primaryFocus?.unfocus(),
                        trailing: [
                          if (_query.isNotEmpty)
                            IconButton(
                              tooltip: l10n.aiConfigClear,
                              onPressed: () {
                                _controller.clear();
                                _updateQuery('');
                              },
                              icon: const Icon(AppGlyph.close),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _query.trim().isEmpty
                  ? const SizedBox.shrink()
                  : matches.isEmpty
                  ? Center(child: Text(l10n.settingsSearchEmpty))
                  : ListView.builder(
                      controller: _scrollController,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(hp, 0, hp, AppSpacing.lg),
                      itemCount: matches.length,
                      itemBuilder: (context, index) {
                        final entry = matches[index].entry;
                        final future = _prerequisites.putIfAbsent(
                          entry.id,
                          () => _readPrerequisite(entry),
                        );
                        return FutureBuilder<SettingSearchPrerequisite?>(
                          future: future,
                          builder: (context, snapshot) {
                            final prerequisite = snapshot.data;
                            final category = entry.category(l10n);
                            final reason = snapshot.hasError
                                ? snapshot.error.toString()
                                : prerequisite == null
                                ? null
                                : l10n.settingsSearchPrerequisite(
                                    prerequisite.reason(l10n),
                                  );
                            return ListTile(
                              key: ValueKey(
                                'settings-search-result-${entry.id}',
                              ),
                              title: Text(entry.title(l10n)),
                              subtitle: Text(
                                reason == null
                                    ? category
                                    : '$category\n$reason',
                              ),
                              isThreeLine: reason != null,
                              trailing: _openingId == entry.id
                                  ? const SizedBox.square(
                                      dimension: AppIconSize.lg,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(AppGlyph.more),
                              onTap: _openingId == null
                                  ? () => unawaited(_open(entry))
                                  : null,
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
