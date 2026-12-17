import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/feature_setting_entries.dart';
import '../settings/general_setting_entries.dart';
import '../settings/main_setting_entries.dart';
import '../settings/setting_search_index.dart';

final settingsSearchIndexProvider = Provider<SettingSearchIndex>((ref) {
  return SettingSearchIndex([
    ...generalSettingEntries(),
    ...mainSettingEntries(),
    ...featureSettingEntries(),
  ]);
});
