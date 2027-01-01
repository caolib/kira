import '../../utils/download_manager.dart' show DownloadedChapterSummary;
import '../../utils/reading_history.dart' show ReadingHistory;

typedef LocalComicGroup = ({
  String group,
  List<DownloadedChapterSummary> chapters,
});

/// [downloaded] 非空。默认组置顶，登记组按漫画定义顺序，其余按章节数倒序。
/// 保留仍存在的选择，否则回退到排序后的首组；不修改输入列表。
({List<LocalComicGroup> ordered, LocalComicGroup selected})
resolveLocalComicGroups(
  List<LocalComicGroup> downloaded, {
  required Iterable<String> registeredGroups,
  required String? selectedGroup,
}) {
  final groupOrder = registeredGroups.toList(growable: false);
  int groupRank(String group) {
    if (group == ReadingHistory.defaultGroup) return -1;
    final index = groupOrder.indexOf(group);
    return index == -1 ? groupOrder.length : index;
  }

  final ordered = downloaded.toList(growable: false);
  ordered.sort((a, b) {
    final ra = groupRank(a.group);
    final rb = groupRank(b.group);
    if (ra != rb) return ra.compareTo(rb);
    return b.chapters.length.compareTo(a.chapters.length);
  });
  final selected = ordered.firstWhere(
    (entry) => entry.group == selectedGroup,
    orElse: () => ordered.first,
  );
  return (ordered: ordered, selected: selected);
}
