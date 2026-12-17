import '../l10n/app_localizations.dart';
import '../l10n/app_localizations_zh.dart';
import 'setting_search_entry.dart';

class SettingSearchMatch {
  const SettingSearchMatch({required this.entry, required this.score});

  final SettingSearchEntry entry;
  final int score;
}

/// An offline index of public labels in both supported scripts, not user data.
class SettingSearchIndex {
  SettingSearchIndex(Iterable<SettingSearchEntry> entries)
    : entries = List.unmodifiable(entries) {
    final locales = <AppLocalizations>[
      AppLocalizationsZh(),
      AppLocalizationsZhHant(),
    ];
    _documents = [
      for (final entry in this.entries)
        _SearchDocument(
          entry,
          [for (final l10n in locales) _normalize(entry.title(l10n))],
          [for (final alias in entry.aliases) _normalize(alias)],
          [
            for (final l10n in locales) ...[
              _normalize(entry.category(l10n)),
              if (entry.description != null)
                _normalize(entry.description!(l10n)),
            ],
          ],
        ),
    ];
  }

  final List<SettingSearchEntry> entries;
  late final List<_SearchDocument> _documents;

  List<SettingSearchMatch> search(String query) {
    final normalized = _normalize(query);
    if (normalized.isEmpty) return const [];
    final tokens = normalized.split(RegExp(r'\s+'));
    final matches = <({SettingSearchMatch match, int order})>[];
    for (var i = 0; i < _documents.length; i++) {
      final doc = _documents[i];
      if (!doc.entry.supported) continue;
      final score = doc.score(normalized, tokens);
      if (score != null) {
        matches.add((
          match: SettingSearchMatch(entry: doc.entry, score: score),
          order: i,
        ));
      }
    }
    matches.sort((a, b) {
      final byScore = a.match.score.compareTo(b.match.score);
      return byScore != 0 ? byScore : a.order.compareTo(b.order);
    });
    return [for (final item in matches) item.match];
  }
}

String _normalize(String value) => String.fromCharCodes(
  value.runes.map(
    (rune) => rune >= 0xff01 && rune <= 0xff5e ? rune - 0xfee0 : rune,
  ),
).toLowerCase().replaceAll('　', ' ').trim();

class _SearchDocument {
  const _SearchDocument(this.entry, this.titles, this.aliases, this.details);

  final SettingSearchEntry entry;
  final List<String> titles;
  final List<String> aliases;
  final List<String> details;

  int? score(String query, List<String> tokens) {
    if (titles.contains(query)) return 0;
    if (titles.any((text) => text.contains(query))) return 10;
    if (aliases.contains(query)) return 20;
    if (aliases.any((text) => text.contains(query))) return 30;
    var score = 40;
    for (final token in tokens) {
      if (titles.any((text) => text.contains(token))) {
        score += 1;
      } else if (aliases.any((text) => text.contains(token))) {
        score += 2;
      } else if (details.any((text) => text.contains(token))) {
        score += 3;
      } else {
        return null;
      }
    }
    return score;
  }
}
