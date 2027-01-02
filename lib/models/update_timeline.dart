import 'chapter.dart';

// 只取平台日历日，但完整校验时间和偏移，避免非法值被 DateTime 自动进位。
final _datePattern = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})'
  r'(?:[Tt ](?:[01]\d|2[0-3]):[0-5]\d(?::[0-5]\d(?:\.\d+)?)?'
  r'(?:[Zz]|[+-](?:[01]\d|2[0-3]):?[0-5]\d)?)?$',
);

/// 用 UTC 零点表示日历日，不做时区转换，夏令时也不影响自然日差。
DateTime? parseTimelineDate(String? raw) {
  if (raw == null) return null;
  final match = _datePattern.firstMatch(raw.trim());
  if (match == null) return null;
  final year = int.parse(match[1]!);
  final month = int.parse(match[2]!);
  final day = int.parse(match[3]!);
  final date = DateTime.utc(year, month, day);
  if (year == 0 ||
      date.year != year ||
      date.month != month ||
      date.day != day) {
    return null;
  }
  return date;
}

class UpdateDay {
  final DateTime date;
  final int? intervalDays;
  final List<Chapter> chapters;

  UpdateDay._(this.date, DateTime? previous, Iterable<Chapter> chapters)
    : intervalDays = previous == null ? null : date.difference(previous).inDays,
      chapters = List.unmodifiable(chapters);

  String get key => date.toIso8601String().substring(0, 10);
}

/// 当前分组、当前页的一次目录快照。日期升序，同日各话按原目录顺序。
class UpdateTimeline {
  final List<UpdateDay> days;
  final List<Chapter> unknown;
  final bool coversLatestChapter;
  final int chapterCount;
  final bool isFinished;
  // 首尾来自原始目录，而不是按创建日期重排后的首尾。
  final Chapter? firstChapter;
  final Chapter? lastChapter;

  int get totalChapters => chapterCount + unknown.length;

  ({DateTime start, DateTime end, int span})? get chapterRange {
    final start = parseTimelineDate(firstChapter?.datetimeCreated);
    final end = parseTimelineDate(lastChapter?.datetimeCreated);
    if (start == null || end == null) return null;
    return (start: start, end: end, span: end.difference(start).inDays.abs());
  }

  UpdateTimeline._(
    this.days,
    this.unknown,
    this.coversLatestChapter,
    this.chapterCount,
    this.isFinished,
    this.firstChapter,
    this.lastChapter,
  );

  factory UpdateTimeline.chapters(
    Iterable<Chapter> chapters, {
    String? latestChapterId,
    bool isFinished = false,
  }) {
    // 缺失 ID 时不按书名去重。重复 ID 保留原位置，优先取有日期的版本。
    final unique = <Object, (Chapter, DateTime?)>{};
    for (final (index, chapter) in chapters.indexed) {
      final id = chapter.uuid.trim();
      final key = id.isEmpty ? index : id;
      if (unique[key]?.$2 != null) continue;
      final date = parseTimelineDate(chapter.datetimeCreated);
      if (date != null || !unique.containsKey(key)) {
        unique[key] = (chapter, date);
      }
    }
    final groups = <DateTime, List<Chapter>>{};
    final unknown = <Chapter>[];
    for (final (chapter, date) in unique.values) {
      if (date == null) {
        unknown.add(chapter);
      } else {
        (groups[date] ??= []).add(chapter);
      }
    }
    final dates = groups.keys.toList()..sort();
    return UpdateTimeline._(
      List.unmodifiable([
        for (final (i, date) in dates.indexed)
          UpdateDay._(date, i == 0 ? null : dates[i - 1], groups[date]!),
      ]),
      List.unmodifiable(unknown),
      dates.isNotEmpty && unique[latestChapterId?.trim()]?.$2 == dates.last,
      unique.length - unknown.length,
      isFinished,
      unique.values.firstOrNull?.$1,
      unique.values.lastOrNull?.$1,
    );
  }

  /// 仅重算图表的相邻更新日，摘要与下方时间线仍用原始目录。
  ({List<UpdateDay> days, int? elapsedDays}) intervalChart({
    required int minPages,
    required DateTime today,
  }) {
    final filtered = <UpdateDay>[];
    for (final day in days) {
      // 目录未提供页数时 size 为 0，不能据此断定是短篇。
      final visible = UpdateDay._(
        day.date,
        filtered.lastOrNull?.date,
        day.chapters.where((c) => c.size <= 0 || c.size >= minPages),
      );
      if (visible.chapters.isNotEmpty) filtered.add(visible);
    }

    // 仍由原目录判定是否覆盖最新话，再把「至今」起点移到最近达标日。
    final elapsed = daysSinceLatest(today);
    return (
      days: List<UpdateDay>.unmodifiable(filtered),
      elapsedDays: elapsed == null || filtered.length < 2
          ? null
          : elapsed + days.last.date.difference(filtered.last.date).inDays,
    );
  }

  /// 每话的平均间隔包含同日发布的各话，区别于图中相邻更新日的间隔。
  double? get averageDaysPerChapter => days.length < 2
      ? null
      : days.last.date.difference(days.first.date).inDays / (chapterCount - 1);

  /// 用本页未取整的每话均值，按最近的自然日估算一次。过期不顺延。
  ({DateTime date, int daysUntil})? estimateNextUpdate(DateTime today) {
    final average = averageDaysPerChapter;
    final elapsed = daysSinceLatest(today);
    if (isFinished || average == null || elapsed == null) return null;
    final interval = average.round();
    return (
      date: days.last.date.add(Duration(days: interval)),
      daysUntil: interval - elapsed,
    );
  }

  int? daysSinceLatest(DateTime today) {
    if (isFinished || !coversLatestChapter) return null;
    final now = DateTime.utc(today.year, today.month, today.day);
    final elapsed = now.difference(days.last.date).inDays;
    return elapsed < 0 ? null : elapsed;
  }
}
