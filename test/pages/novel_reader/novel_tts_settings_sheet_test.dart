import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/pages/novel_reader/novel_tts_settings_sheet.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/utils/novel_tts/novel_tts_controller.dart';
import 'package:kira/utils/novel_tts/novel_tts_settings.dart';
import 'package:kira/utils/novel_tts/novel_tts_voice.dart';
import 'package:kira/widgets/ink_heading.dart';
import 'package:kira/widgets/select_tile.dart';

import '../../test_helpers.dart';

/// 只记录设置和试听请求，不初始化音频平台或发送合成请求。
class _Controller extends ChangeNotifier implements NovelTtsController {
  @override
  NovelTtsSettings settings = const NovelTtsSettings(
    separateDialogueVoices: true,
    dialogueRateB: 1.5,
    dialoguePitchHzB: -20,
  );
  @override
  NovelTtsSleepTimerMode sleepMode = NovelTtsSleepTimerMode.off;
  @override
  String? previewVoiceId;
  @override
  bool get isPreviewPlaying => previewVoiceId != null;
  @override
  bool get isPreviewLoading => false;
  @override
  String? get previewError => null;
  double? previewRate;
  int? previewPitch;

  @override
  Future<void> previewVoice(
    String voiceId,
    String sampleText, {
    double? rate,
    int? pitchHz,
  }) async {
    previewVoiceId = previewVoiceId == voiceId ? null : voiceId;
    previewRate = rate;
    previewPitch = pitchHz;
    notifyListeners();
  }

  @override
  void setSleepTimer(NovelTtsSleepTimerMode mode) {
    sleepMode = mode;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError(
    'Unexpected controller access: ${invocation.memberName}',
  );
}

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  for (final brightness in Brightness.values) {
    testWidgets('墨线听书面板在窄屏支持切换角色、试听与定时 ${brightness.name}', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 720);
      addTearDown(tester.view.reset);
      final controller = _Controller();
      addTearDown(controller.dispose);
      final theme = InkTheme.apply(ThemeData(brightness: brightness));
      final ink = theme.extension<InkTheme>()!;
      await tester.pumpWidget(
        wrapWithApp(
          NovelTtsSettingsSheet(controller: controller),
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
        ),
      );
      final voices = tester
          .widget<SelectTile<String>>(_key('novel-tts-narration-voice'))
          .items;
      expect(voices.map((voice) => voice.iconColor), everyElement(ink.ink));
      expect(voices.map((voice) => voice.icon).toSet(), hasLength(2));
      final roles = _key('novel-tts-role-segment');
      await tester.ensureVisible(roles);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: roles, matching: find.text('乙')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SegmentedButton<NovelTtsVoiceRole>>(roles).selected,
        {NovelTtsVoiceRole.dialogueB},
      );
      expect(
        find.descendant(of: roles, matching: find.byIcon(AppGlyph.check)),
        findsOneWidget,
      );
      expect(tester.widget<Slider>(_key('novel-tts-rate-slider')).value, 1.5);

      final toggle = _key('novel-tts-preview-card-toggle');
      await tester.scrollUntilVisible(toggle, -180);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.text('男声'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(InkStamp, '男声'), findsOneWidget);
      final male = NovelTtsVoice.presets.firstWhere((voice) => !voice.isFemale);
      final row = _key('novel-tts-preview-voice-${male.id}');
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(controller.previewVoiceId, male.id);
      expect(controller.previewRate, 1.5);
      expect(controller.previewPitch, -20);
      expect(
        tester
            .widget<Material>(
              find.ancestor(of: row, matching: find.byType(Material)).first,
            )
            .color,
        ink.solid,
      );
      expect(
        tester
            .widget<Text>(
              find.descendant(of: row, matching: find.text(male.name)),
            )
            .style
            ?.color,
        ink.onSolid,
      );
      expect(
        find.descendant(of: row, matching: find.byIcon(AppGlyph.stopCircle)),
        findsOneWidget,
      );
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(controller.previewVoiceId, isNull);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(_key('novel-tts-preview-tabs'), findsNothing);
      final sleep = _key('novel-tts-sleep-select');
      await tester.scrollUntilVisible(sleep, 180);
      await tester.pumpAndSettle();
      await tester.tap(sleep);
      await tester.pumpAndSettle();
      await tester.tap(find.text('播完本章'));
      await tester.pumpAndSettle();
      expect(controller.sleepMode, NovelTtsSleepTimerMode.endOfChapter);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('默认听书面板保留男女声配色与原分段按钮', (tester) async {
    final controller = _Controller();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      wrapWithApp(NovelTtsSettingsSheet(controller: controller)),
    );
    final voices = tester
        .widget<SelectTile<String>>(_key('novel-tts-narration-voice'))
        .items;
    expect(voices.map((voice) => voice.iconColor).toSet(), {
      const Color(0xFFE53935),
      const Color(0xFF1E88E5),
    });
    final roles = tester.widget<SegmentedButton<NovelTtsVoiceRole>>(
      _key('novel-tts-role-segment'),
    );
    expect(roles.showSelectedIcon, isFalse);
    await tester.tap(_key('novel-tts-preview-card-toggle'));
    await tester.pumpAndSettle();
    expect(find.byType(InkStamp), findsNothing);
    expect(_key('novel-tts-preview-tabs'), findsOneWidget);
  });
}
