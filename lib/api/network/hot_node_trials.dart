part of 'hot_node_selector.dart';

/// 只给主动标记的普通只读接口试探机会。按接口分组，不记录漫画 ID 或搜索词。
enum HotReadKind {
  home,
  keywords,
  tags,
  recommendations,
  comics,
  detail,
  chapters,
  search,
  chapter,
}

/// 一个主节点、一个接口的比较窗口。每次比较消耗一条新的正常请求，不重放。
class _ReadTrend {
  _ReadTrend(this.lastRead);

  DateTime lastRead;
  double? average;
  int _slowRun = 0;
  int _sinceTrial = 0;
  String? candidate;
  int _comparisons = 0;
  int _wins = 0;
  final _rejected = <String, DateTime>{};

  void record(int ms, DateTime now) {
    lastRead = now;
    average = _smooth(average, ms);
    if (average! <= 600) {
      _slowRun = _sinceTrial = 0;
      _resetComparison();
      return;
    }
    _slowRun = ms > 600 ? _slowRun + 1 : 0;
    _sinceTrial++;
  }

  bool ready(DateTime now) {
    if (_slowRun < 2) return false;
    _rejected.removeWhere((_, until) => !until.isAfter(now));
    if (_rejected.length >= 2) return false;
    // 连续变慢后，按平滑耗时分别最多试探 1/5、1/3、1/2 的同类请求。
    final spacing = switch (average!) {
      > 2000 => 1,
      > 1000 => 2,
      _ => 4,
    };
    return _sinceTrial >= spacing;
  }

  String? pick(List<String> candidates) {
    if (candidate != null && !candidates.contains(candidate)) {
      _resetComparison();
    }
    candidate ??= candidates
        .where((host) => !_rejected.containsKey(host))
        .firstOrNull;
    if (candidate != null) _sinceTrial = 0;
    return candidate;
  }

  bool compare(String host, double baseline, int elapsed, DateTime now) {
    if (candidate != host || _slowRun < 2) return false;
    _comparisons++;
    if (_clearlyFaster(baseline, elapsed)) _wins++;
    if (_comparisons < 3) return false;
    if (_wins >= 2) return true;
    reject(host, now);
    return false;
  }

  void reject(String host, DateTime now) {
    if (host != candidate) return;
    _rejected[host] = now.add(HotNodeSelector._window);
    _resetComparison();
  }

  void _resetComparison() {
    candidate = null;
    _comparisons = _wins = 0;
  }
}

double _smooth(double? prior, int sample) =>
    prior == null ? sample.toDouble() : prior * .7 + sample * .3;

bool _clearlyFaster(num current, num candidate) =>
    current - candidate >= 150 && candidate * 10 <= current * 7;
