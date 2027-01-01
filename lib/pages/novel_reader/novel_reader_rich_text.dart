import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/novel_reader_rich.dart';
import '../../theme/app_glyph.dart';
import 'novel_reader_dialogue.dart';
import 'novel_reader_document.dart';

TextStyle novelRichStyle(NovelReaderParagraph paragraph, TextStyle base) =>
    paragraph.rich?.heading == true
    ? base.copyWith(fontWeight: FontWeight.bold)
    : base;

/// Reserve exactly the same image box during measurement, decoding and paint.
double novelInlineImageHeight(
  NovelReaderParagraph paragraph,
  double width,
  double maxHeight,
) {
  final ratio = paragraph.rich?.imageAspectRatio ?? 1;
  return math.min(
    math.max(0, maxHeight),
    width / (ratio.isFinite && ratio > 0 ? ratio : 1),
  );
}

class NovelInlineImage extends StatelessWidget {
  const NovelInlineImage({
    super.key,
    required this.paragraph,
    required this.height,
  });

  final NovelReaderParagraph paragraph;
  final double height;

  @override
  Widget build(BuildContext context) {
    final image = paragraph.rich!;
    return LayoutBuilder(
      builder: (context, constraints) => Image.file(
        File(image.imagePath!),
        height: height,
        fit: BoxFit.contain,
        // Decode at display resolution rather than retaining the full source.
        cacheWidth:
            (constraints.maxWidth * MediaQuery.devicePixelRatioOf(context))
                .ceil()
                .clamp(1, 2048),
        semanticLabel: image.imageAlt.isEmpty ? null : image.imageAlt,
        errorBuilder: (context, error, stack) => SizedBox(
          height: height,
          child: Center(
            child: Tooltip(
              message: AppLocalizations.of(context)!.epubImageUnavailable,
              child: const Icon(AppGlyph.brokenCover),
            ),
          ),
        ),
      ),
    );
  }
}

/// EPUB runs are sorted, disjoint UTF-16 ranges. Dialogue can independently
/// cross their boundaries. Merge the two streams without changing any offsets.
TextSpan novelRichSpan(
  NovelReaderParagraph paragraph, {
  required TextStyle style,
  required String text,
  int start = 0,
  int? end,
  NovelDialogueParagraph? dialogue,
  NovelDialoguePresentation? presentation,
  GestureRecognizer? Function(NovelReaderTarget)? recognizer,
}) {
  final stop = end ?? text.length;
  final runs = paragraph.rich?.runs ?? const [];
  final dialogueStyle = presentation?.textStyle;
  final quotes = dialogueStyle == null
      ? const <NovelDialogueRange>[]
      : dialogue?.ranges ?? const [];
  var runIndex = _firstEndingAfter(runs.length, (i) => runs[i].end, start);
  var quoteIndex = _firstEndingAfter(
    quotes.length,
    (i) => quotes[i].end,
    start,
  );
  final children = <TextSpan>[];
  var cursor = start;
  while (cursor < stop) {
    final run = runIndex < runs.length ? runs[runIndex] : null;
    final quote = quoteIndex < quotes.length ? quotes[quoteIndex] : null;
    if (run != null && run.end <= cursor) {
      runIndex++;
      continue;
    }
    if (quote != null && quote.end <= cursor) {
      quoteIndex++;
      continue;
    }
    final hasRun = run != null && run.start <= cursor;
    final hasQuote = quote != null && quote.start <= cursor;
    var next = stop;
    if (run != null) next = math.min(next, hasRun ? run.end : run.start);
    if (quote != null) {
      next = math.min(next, hasQuote ? quote.end : quote.start);
    }
    final target = hasRun ? run.target : null;
    children.add(
      TextSpan(
        text: text.substring(cursor, next),
        style: hasRun || hasQuote
            ? TextStyle(
                color: hasQuote ? dialogueStyle?.color : null,
                fontWeight: hasRun && run.bold
                    ? FontWeight.bold
                    : hasQuote
                    ? dialogueStyle?.fontWeight
                    : null,
                fontStyle: hasRun && run.italic ? FontStyle.italic : null,
                decoration: target == null ? null : TextDecoration.underline,
              )
            : null,
        recognizer: target == null ? null : recognizer?.call(target),
        mouseCursor: target == null
            ? MouseCursor.defer
            : SystemMouseCursors.click,
      ),
    );
    cursor = next;
  }
  return TextSpan(style: novelRichStyle(paragraph, style), children: children);
}

int _firstEndingAfter(int length, int Function(int) end, int start) {
  var low = 0;
  var high = length;
  while (low < high) {
    final middle = (low + high) ~/ 2;
    if (end(middle) <= start) {
      low = middle + 1;
    } else {
      high = middle;
    }
  }
  return low;
}

class NovelRichText extends StatefulWidget {
  const NovelRichText({
    super.key,
    required this.paragraph,
    required this.text,
    required this.style,
    this.dialogue,
    this.presentation,
    this.start = 0,
    this.end,
    this.textScaler,
    this.onLink,
  });

  final NovelReaderParagraph paragraph;
  final String text;
  final TextStyle style;
  final NovelDialogueParagraph? dialogue;
  final NovelDialoguePresentation? presentation;
  final int start;
  final int? end;
  final TextScaler? textScaler;
  final ValueChanged<NovelReaderTarget>? onLink;

  @override
  State<NovelRichText> createState() => _NovelRichTextState();
}

class _NovelRichTextState extends State<NovelRichText> {
  final _links = <(int, int), TapGestureRecognizer>{};

  @override
  Widget build(BuildContext context) {
    final inUse = <(int, int)>{};
    final span = novelRichSpan(
      widget.paragraph,
      style: widget.style,
      text: widget.text,
      start: widget.start,
      end: widget.end,
      dialogue: widget.dialogue,
      presentation: widget.presentation,
      recognizer: widget.onLink == null
          ? null
          : (target) {
              final key = (target.entryIndex, target.paragraphIndex);
              inUse.add(key);
              return _links.putIfAbsent(key, TapGestureRecognizer.new)
                ..onTap = () => widget.onLink?.call(target);
            },
    );
    _links.removeWhere((key, value) {
      if (inUse.contains(key)) return false;
      value.dispose();
      return true;
    });
    return withNovelDialogueBackground(
      Text.rich(
        span,
        style: span.style,
        textScaler: widget.textScaler,
        textWidthBasis: TextWidthBasis.parent,
      ),
      paragraph: widget.dialogue,
      presentation: widget.presentation,
      start: widget.start,
      end: widget.end ?? widget.text.length,
    );
  }

  @override
  void dispose() {
    for (final link in _links.values) {
      link.dispose();
    }
    super.dispose();
  }
}
