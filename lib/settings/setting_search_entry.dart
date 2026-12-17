import 'dart:async';

import '../l10n/app_localizations.dart';

typedef SettingSearchText = String Function(AppLocalizations l10n);

/// Searchable metadata only; never contains preference values or credentials.
class SettingSearchEntry {
  const SettingSearchEntry({
    required this.id,
    required this.route,
    required this.title,
    required this.category,
    this.description,
    this.aliases = const [],
    this.isSupported,
    this.prerequisite,
  });

  final String id;
  final String route;
  final SettingSearchText title;
  final SettingSearchText category;
  final SettingSearchText? description;
  final List<String> aliases;
  final bool Function()? isSupported;
  final FutureOr<SettingSearchPrerequisite?> Function()? prerequisite;

  bool get supported => isSupported?.call() ?? true;
}

/// A disabled feature is searchable, but navigation reveals its enabling control.
class SettingSearchPrerequisite {
  const SettingSearchPrerequisite({
    required this.targetId,
    required this.reason,
  });

  final String targetId;
  final SettingSearchText reason;
}
