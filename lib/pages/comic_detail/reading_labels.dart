import 'package:flutter/widgets.dart';

/// 续读和下一话按钮最多显示 10 个字符簇；阅读器仍使用原始章节名。
String comicChapterLabel(String name) {
  const limit = 10;
  final trimmed = name.trim();
  if (trimmed.isEmpty) return '';
  final chars = trimmed.characters;
  return chars.length <= limit ? trimmed : '${chars.take(limit)}...';
}

String comicContinueReadingLabel(
  String? name, {
  required int page,
  required int totalPages,
}) {
  final label = comicChapterLabel(name ?? '');
  if (totalPages <= 1) return label;
  final progress = '$page/$totalPages';
  return label.isEmpty ? progress : '$label · $progress';
}
