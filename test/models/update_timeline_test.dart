import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/chapter.dart';
import 'package:kira/models/update_timeline.dart';

Chapter _chapter(String id, String? date, {String? name, int size = 0}) =>
    Chapter(
      uuid: id,
      index: 0,
      name: name ?? '第 $id 话',
      datetimeCreated: date,
      size: size,
    );

void main() {
  test('6 话 5 日：同日两话不产生零天柱，但都参与每话平均值', () {
    final timeline = UpdateTimeline.chapters([
      _chapter('05', '2022-05-25'),
      _chapter('02', '2022-05-04 20:00:00'),
      _chapter('01', '2022-04-27'),
      _chapter('03', '2022-05-04 01:00:00'),
      _chapter('06', '2022-06-08'),
      _chapter('04', '2022-05-11'),
    ], latestChapterId: '06');

    expect(timeline.chapterCount, 6);
    expect(timeline.days.map((day) => day.key), [
      '2022-04-27',
      '2022-05-04',
      '2022-05-11',
      '2022-05-25',
      '2022-06-08',
    ]);
    expect(timeline.days.map((day) => day.intervalDays), [null, 7, 7, 14, 14]);
    expect(timeline.days[1].chapters.map((chapter) => chapter.name), [
      '第 02 话',
      '第 03 话',
    ]);
    expect(timeline.averageDaysPerChapter, 8.4);
    expect(timeline.daysSinceLatest(DateTime(2022, 6, 11, 23)), 3);
    expect(timeline.daysSinceLatest(DateTime(2022, 6, 7)), isNull);
  });

  test('按单话页数过滤柱图并重算间隔，保留同日合格话和未知页数，不改原始统计', () {
    final today = DateTime(2025, 1, 20);
    final timeline = UpdateTimeline.chapters([
      _chapter('a', '2025-01-01', size: 1),
      _chapter('b', '2025-01-03', size: 4),
      _chapter('c', '2025-01-05', size: 2),
      _chapter('d', '2025-01-05', size: 3),
      _chapter('e', '2025-01-10', size: 3),
      _chapter('f', '2025-01-10', size: 20),
      _chapter('g', '2025-01-10'),
      _chapter('h', '2025-01-15', size: 1),
      _chapter('i', null, size: 6),
    ], latestChapterId: 'h');
    final chart = timeline.intervalChart(minPages: 4, today: today);
    expect(chart.days.map((d) => d.key), ['2025-01-03', '2025-01-10']);
    expect(chart.days.map((d) => d.intervalDays), [null, 7]);
    expect(chart.days.last.chapters.map((c) => c.uuid), ['f', 'g']);
    expect(chart.elapsedDays, 10);

    expect(timeline.days.map((d) => d.intervalDays), [null, 2, 2, 5, 5]);
    expect(timeline.days[3].chapters, hasLength(3));
    expect(timeline.unknown.single.uuid, 'i');
    expect(timeline.averageDaysPerChapter, 2);
    expect(timeline.daysSinceLatest(today), 5);
    expect(timeline.estimateNextUpdate(today)?.date, DateTime.utc(2025, 1, 17));
    final all = timeline.intervalChart(minPages: 1, today: today);
    expect(all.days.map((d) => d.key), timeline.days.map((d) => d.key));
    expect(all.elapsedDays, 5);
  });

  test('不足两个达标日、历史页、完结或原始最新日期在未来时不画至今柱', () {
    final chapters = [
      _chapter('a', '2024-12-29', size: 8),
      _chapter('b', '2025-01-01', size: 6),
      _chapter('c', '2025-01-05', size: 1),
    ];
    final today = DateTime(2025, 1, 8);
    final latest = UpdateTimeline.chapters(chapters, latestChapterId: 'c');
    final single = latest.intervalChart(minPages: 7, today: today);
    expect(single.days.single.intervalDays, isNull);
    expect(single.elapsedDays, isNull);
    final empty = latest.intervalChart(minPages: 9, today: today);
    expect(empty.days, isEmpty);
    expect(empty.elapsedDays, isNull);
    for (final timeline in [
      UpdateTimeline.chapters(chapters),
      UpdateTimeline.chapters(chapters, latestChapterId: 'c', isFinished: true),
    ]) {
      final chart = timeline.intervalChart(minPages: 4, today: today);
      expect(chart.days.last.intervalDays, 3);
      expect(chart.elapsedDays, isNull);
    }
    final future = latest.intervalChart(
      minPages: 4,
      today: DateTime(2025, 1, 3),
    );
    expect(future.elapsedDays, isNull);
  });

  test('按每话平均值估算，跨日后不过期顺延，不把等待天数加入历史', () {
    final timeline = UpdateTimeline.chapters([
      _chapter('a', '2024-12-21'),
      _chapter('b', '2024-12-28'),
      _chapter('c', '2024-12-28'),
    ], latestChapterId: 'c');
    expect(timeline.averageDaysPerChapter, 3.5);
    expect(timeline.chapterRange?.span, 7);
    expect(timeline.estimateNextUpdate(DateTime(2024, 12, 27)), isNull);
    for (final delta in [-3, 0, 4]) {
      final date = DateTime.utc(2025);
      final today = date.subtract(Duration(days: delta));
      expect(timeline.estimateNextUpdate(today), (
        date: date,
        daysUntil: delta,
      ));
    }
    expect(timeline.days.length, 2);
    expect(timeline.averageDaysPerChapter, 3.5);
  });

  test('章名和日期范围按目录取，首尾缺日期不借用其他话；历史页、完结、单日不预测', () {
    final chapters = [
      _chapter('1', '2024-02-10'),
      _chapter('2', '2024-02-03'),
      _chapter('3', '2024-02-12'),
    ];
    final history = UpdateTimeline.chapters(chapters);
    expect(history.firstChapter?.uuid, '1');
    expect(history.lastChapter?.uuid, '3');
    expect(history.chapterRange?.span, 2);
    expect(history.estimateNextUpdate(DateTime(2024, 3)), isNull);
    final done = UpdateTimeline.chapters(
      chapters,
      latestChapterId: '3',
      isFinished: true,
    );
    expect(done.estimateNextUpdate(DateTime(2024, 3)), isNull);
    expect(done.daysSinceLatest(DateTime(2024, 2, 15)), isNull);
    final single = UpdateTimeline.chapters([
      chapters.last,
    ], latestChapterId: '3');
    expect(single.estimateNextUpdate(DateTime(2024, 3)), isNull);
    final unknown = UpdateTimeline.chapters([_chapter('0', null), ...chapters]);
    expect(unknown.totalChapters, 4);
    expect(unknown.chapterRange, isNull);
  });

  test('平台日期不因时区、闰日、跨年或夏令时偏移', () {
    final timeline = UpdateTimeline.chapters([
      _chapter('a', '2023-12-31T23:59:59.999-12:00'),
      _chapter('b', '2024-01-01T00:01+14:00'),
      _chapter('c', '2024-02-29'),
      _chapter('d', '2024-03-01'),
      _chapter('e', '2024-03-03T23:30:00-0800'),
      _chapter('f', '2024-03-10T00:30:00-0700'),
      _chapter('g', '2024-03-10T23:30Z'),
      _chapter('h', '2024-03-17T00:00Z'),
    ]);
    expect(timeline.days.first.key, '2023-12-31');
    expect(timeline.days.last.key, '2024-03-17');
    expect(timeline.days.map((day) => day.intervalDays), [
      null,
      1,
      59,
      1,
      2,
      7,
      7,
    ]);
    expect(timeline.days[5].chapters, hasLength(2));
    expect(timeline.averageDaysPerChapter, 11);
  });

  test('不完整、越界和格式错误的日期不能自动进位', () {
    for (final raw in [
      null,
      '',
      '2024',
      '2024-05',
      '2024-5-4',
      '0000-01-01',
      '2024-00-31',
      '2024-13-01',
      '2023-02-29',
      '2024-04-31',
      '2024-02-00',
      '2024-03-01suffix',
      '2024-03-01T24:00:00',
      '2024-03-01 12:60',
      '2024-03-01T01:02:60Z',
      '2024-03-01T01:00+24:01',
    ]) {
      expect(parseTimelineDate(raw), isNull, reason: '$raw');
    }
    expect(parseTimelineDate(' 2024-02-29 '), DateTime.utc(2024, 2, 29));
  });

  test('按 ID 去重、保留重名与原顺序，未知日期不影响平均值或最新判断', () {
    final timeline = UpdateTimeline.chapters([
      _chapter('a', null),
      _chapter('b', '2024-01-01', name: '同名'),
      _chapter('a', '2024-01-01', name: '同名'),
      _chapter('b', '2024-01-02'),
      _chapter('c', '2024-02-31'),
      _chapter('d', null),
      _chapter('', '2024-01-01'),
      _chapter('', '2024-01-01'),
      _chapter('e', '2024-01-11'),
    ], latestChapterId: 'c');
    final first = timeline.days.first.chapters;
    expect(first.map((chapter) => chapter.uuid), ['a', 'b', '', '']);
    expect(first.take(2).map((chapter) => chapter.name), ['同名', '同名']);
    expect(timeline.unknown.map((chapter) => chapter.uuid), ['c', 'd']);
    expect(timeline.chapterCount, 5);
    expect(timeline.averageDaysPerChapter, 2.5);
    expect(timeline.coversLatestChapter, isFalse);
  });

  test('单日批量更新不算平均，历史页或日期矛盾时不声称最新', () {
    final chapters = List.generate(100, (i) => _chapter('$i', '2022-05-04'));
    final timeline = UpdateTimeline.chapters(chapters, latestChapterId: '100');
    expect(timeline.days.single.chapters, hasLength(100));
    expect(timeline.days.single.intervalDays, isNull);
    expect(timeline.averageDaysPerChapter, isNull);
    expect(timeline.daysSinceLatest(DateTime(2022, 5, 5)), isNull);
    final inconsistent = UpdateTimeline.chapters([
      ...chapters,
      _chapter('100', '2022-05-01'),
    ], latestChapterId: '100');
    expect(inconsistent.coversLatestChapter, isFalse);
  });

  test('空目录和全部未知日期都不算平均', () {
    for (final timeline in [
      UpdateTimeline.chapters([]),
      UpdateTimeline.chapters([_chapter('x', null)]),
    ]) {
      expect(timeline.days, isEmpty);
      expect(timeline.chapterCount, 0);
      expect(timeline.averageDaysPerChapter, isNull);
    }
  });

  test('章节缓存保留原始日期并兼容旧数据或异常类型', () {
    const raw = '2022-04-27T00:15:00+08:00';
    final chapter = Chapter.fromJson({'uuid': '1', 'datetime_created': raw});
    final cached = Chapter.fromJson(chapter.toJson());
    expect(cached.datetimeCreated, raw);
    final timeline = UpdateTimeline.chapters([
      cached,
      Chapter.fromJson({'uuid': '2'}),
      Chapter.fromJson({'uuid': '3', 'datetime_created': 42}),
    ]);
    expect(timeline.days.single.key, '2022-04-27');
    expect(timeline.unknown.map((chapter) => chapter.uuid), ['2', '3']);
  });
}
