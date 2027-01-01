import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/novel.dart';
import 'package:kira/models/novel_dialogue_style.dart';
import 'package:kira/models/novel_reader_settings.dart';
import 'package:kira/pages/novel_reader/novel_reader_dialogue.dart';
import 'package:kira/pages/novel_reader/novel_reader_document.dart';
import 'package:kira/pages/novel_reader/novel_reader_page_view.dart';
import 'package:kira/pages/novel_reader/novel_reader_viewport.dart';
import 'package:kira/theme/novel_reader_theme.dart';

import '../../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  for (final mode in NovelReaderMode.values) {
    testWidgets('${mode.name} 正文、标题和对白随字体、配色和字重更新', (tester) async {
      final document = NovelReaderDocument(const [
        NovelReaderEntry(
          entryIndex: 0,
          entry: NovelContentEntry(name: '章标题', contentType: 1),
          paragraphs: ['旁白', '「对白」'],
        ),
      ]);
      const target = NovelReaderAnchor(entryIndex: 0);
      const defaults = TextStyle(wordSpacing: 5);
      final positions = <NovelReaderLocation>[];
      final paged = mode == NovelReaderMode.paged;
      final settings = NovelReaderSettings(
        mode: mode,
        fontSize: 23,
        lineHeight: 1.6,
        darkDialogueStyle: const NovelDialogueStyle(
          colorMode: NovelDialogueColorMode.custom,
          textColor: 0xffabc123,
        ),
      );
      final palette = NovelReaderPalette.resolve(settings, Brightness.light);

      Future<void> mount(NovelReaderSettings value, {String? font}) async {
        positions.clear();
        await tester.pumpWidget(
          wrapWithApp(
            MediaQuery(
              data: const MediaQueryData(platformBrightness: Brightness.dark),
              child: DefaultTextStyle(
                style: defaults,
                child: paged
                    ? NovelReaderPageView(
                        document: document,
                        settings: value,
                        palette: palette,
                        fontFamily: font,
                        target: target,
                        jumpRevision: 0,
                        emptyChapterText: '空章节',
                        contentPadding: EdgeInsets.zero,
                        toolbarVisible: false,
                        onPosition: positions.add,
                        onTap: () {},
                      )
                    : NovelReaderViewport(
                        document: document,
                        settings: value,
                        palette: palette,
                        fontFamily: font,
                        target: target,
                        jumpRevision: 0,
                        onPosition: positions.add,
                        onTap: () {},
                      ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      TextStyle style(String text) =>
          tester.widget<Text>(find.text(text)).style!;
      NovelDialogueText dialogue() =>
          tester.widget<NovelDialogueText>(find.byType(NovelDialogueText));

      await mount(settings);
      final theme = Theme.of(tester.element(find.text('旁白'))).textTheme;
      // 翻页要在测量前合并默认样式，滚动则保留 Text 自身的继承行为。
      TextStyle expected(TextStyle style) =>
          paged ? defaults.merge(style) : style;
      expect(
        style('旁白'),
        expected(
          theme.bodyLarge!.copyWith(
            color: palette.foreground,
            fontSize: 23,
            height: 1.6,
          ),
        ),
      );
      expect(
        style('章标题'),
        expected(theme.headlineSmall!.copyWith(color: palette.foreground)),
      );
      expect(dialogue().baseStyle, style('旁白'));
      expect(dialogue().dialogue!.foreground, const Color(0xffabc123));

      final recolored = settings.copyWith(
        darkDialogueStyle: settings.darkDialogueStyle.copyWith(
          textColor: 0xff123abc,
        ),
      );
      await mount(recolored);
      expect(dialogue().dialogue!.foreground, const Color(0xff123abc));
      if (paged) {
        expect(positions, isEmpty, reason: '只改对白颜色不重新分页');
      }

      await mount(
        recolored.copyWith(
          darkDialogueStyle: recolored.darkDialogueStyle.copyWith(
            weight: NovelDialogueWeight.bold,
          ),
        ),
      );
      expect(dialogue().dialogue!.fontWeight, FontWeight.w700);
      expect(positions, isNotEmpty, reason: '对白字重改变后恢复位置');

      await mount(settings.copyWith(dialogueEnabled: false), font: 'Ahem');
      expect(find.byType(NovelDialogueText), findsNothing);
      for (final text in ['章标题', '旁白', '「对白」']) {
        expect(style(text).fontFamily, 'Ahem');
        expect(style(text).fontFamilyFallback, isEmpty);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
}
