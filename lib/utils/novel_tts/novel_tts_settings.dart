import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_logger.dart';
import '../json_helpers.dart';
import 'novel_tts_voice.dart';

enum NovelTtsVoiceRole { narration, dialogueA, dialogueB }

@immutable
class NovelTtsSettings {
  const NovelTtsSettings({
    this.voiceId = NovelTtsVoice.defaultId,
    double rate = defaultRate,
    int pitchHz = defaultPitchHz,
    this.autoNextVolume = true,
    this.separateDialogueVoices = false,
    this.dialogueVoiceAId = defaultDialogueVoiceAId,
    double dialogueRateA = defaultRate,
    int dialoguePitchHzA = defaultPitchHz,
    this.dialogueVoiceBId = defaultDialogueVoiceBId,
    double dialogueRateB = defaultRate,
    int dialoguePitchHzB = defaultPitchHz,
  }) : rate = rate < minRate
           ? minRate
           : rate > maxRate
           ? maxRate
           : rate,
       pitchHz = pitchHz < minPitchHz
           ? minPitchHz
           : pitchHz > maxPitchHz
           ? maxPitchHz
           : pitchHz,
       dialogueRateA = dialogueRateA < minRate
           ? minRate
           : dialogueRateA > maxRate
           ? maxRate
           : dialogueRateA,
       dialoguePitchHzA = dialoguePitchHzA < minPitchHz
           ? minPitchHz
           : dialoguePitchHzA > maxPitchHz
           ? maxPitchHz
           : dialoguePitchHzA,
       dialogueRateB = dialogueRateB < minRate
           ? minRate
           : dialogueRateB > maxRate
           ? maxRate
           : dialogueRateB,
       dialoguePitchHzB = dialoguePitchHzB < minPitchHz
           ? minPitchHz
           : dialoguePitchHzB > maxPitchHz
           ? maxPitchHz
           : dialoguePitchHzB;

  static const storageKey = 'reader_novel_tts_settings_v1';
  static const defaultDialogueVoiceAId = 'zh-CN-XiaoyiNeural';
  static const defaultDialogueVoiceBId = 'zh-CN-YunxiNeural';
  static const double defaultRate = 1.0;
  static const double minRate = 0.5;
  static const double maxRate = 2.0;
  static const int defaultPitchHz = 0;
  static const int minPitchHz = -50;
  static const int maxPitchHz = 50;

  final String voiceId;
  final double rate;
  final int pitchHz;
  final bool autoNextVolume;
  final bool separateDialogueVoices;
  final String dialogueVoiceAId;
  final double dialogueRateA;
  final int dialoguePitchHzA;
  final String dialogueVoiceBId;
  final double dialogueRateB;
  final int dialoguePitchHzB;

  NovelTtsVoice get voice => NovelTtsVoice.resolve(voiceId);
  NovelTtsVoice get dialogueVoiceA => NovelTtsVoice.resolve(dialogueVoiceAId);
  NovelTtsVoice get dialogueVoiceB => NovelTtsVoice.resolve(dialogueVoiceBId);

  String voiceIdFor(NovelTtsVoiceRole role) => switch (role) {
    NovelTtsVoiceRole.narration => voiceId,
    NovelTtsVoiceRole.dialogueA => dialogueVoiceAId,
    NovelTtsVoiceRole.dialogueB => dialogueVoiceBId,
  };

  NovelTtsVoice voiceFor(NovelTtsVoiceRole role) =>
      NovelTtsVoice.resolve(voiceIdFor(role));

  double rateFor(NovelTtsVoiceRole role) => switch (role) {
    NovelTtsVoiceRole.narration => rate,
    NovelTtsVoiceRole.dialogueA => dialogueRateA,
    NovelTtsVoiceRole.dialogueB => dialogueRateB,
  };

  int pitchHzFor(NovelTtsVoiceRole role) => switch (role) {
    NovelTtsVoiceRole.narration => pitchHz,
    NovelTtsVoiceRole.dialogueA => dialoguePitchHzA,
    NovelTtsVoiceRole.dialogueB => dialoguePitchHzB,
  };

  NovelTtsSettings withRole({
    required NovelTtsVoiceRole role,
    String? voiceId,
    double? rate,
    int? pitchHz,
  }) => switch (role) {
    NovelTtsVoiceRole.narration => copyWith(
      voiceId: voiceId,
      rate: rate,
      pitchHz: pitchHz,
    ),
    NovelTtsVoiceRole.dialogueA => copyWith(
      dialogueVoiceAId: voiceId,
      dialogueRateA: rate,
      dialoguePitchHzA: pitchHz,
    ),
    NovelTtsVoiceRole.dialogueB => copyWith(
      dialogueVoiceBId: voiceId,
      dialogueRateB: rate,
      dialoguePitchHzB: pitchHz,
    ),
  };

  NovelTtsSettings copyWith({
    String? voiceId,
    double? rate,
    int? pitchHz,
    bool? autoNextVolume,
    bool? separateDialogueVoices,
    String? dialogueVoiceAId,
    double? dialogueRateA,
    int? dialoguePitchHzA,
    String? dialogueVoiceBId,
    double? dialogueRateB,
    int? dialoguePitchHzB,
  }) => NovelTtsSettings(
    voiceId: voiceId ?? this.voiceId,
    rate: rate ?? this.rate,
    pitchHz: pitchHz ?? this.pitchHz,
    autoNextVolume: autoNextVolume ?? this.autoNextVolume,
    separateDialogueVoices:
        separateDialogueVoices ?? this.separateDialogueVoices,
    dialogueVoiceAId: dialogueVoiceAId ?? this.dialogueVoiceAId,
    dialogueRateA: dialogueRateA ?? this.dialogueRateA,
    dialoguePitchHzA: dialoguePitchHzA ?? this.dialoguePitchHzA,
    dialogueVoiceBId: dialogueVoiceBId ?? this.dialogueVoiceBId,
    dialogueRateB: dialogueRateB ?? this.dialogueRateB,
    dialoguePitchHzB: dialoguePitchHzB ?? this.dialoguePitchHzB,
  );

  Map<String, dynamic> toJson() => {
    'voiceId': voiceId,
    'rate': rate,
    'pitchHz': pitchHz,
    'autoNextVolume': autoNextVolume,
    'separateDialogueVoices': separateDialogueVoices,
    'dialogueVoiceAId': dialogueVoiceAId,
    'dialogueRateA': dialogueRateA,
    'dialoguePitchHzA': dialoguePitchHzA,
    'dialogueVoiceBId': dialogueVoiceBId,
    'dialogueRateB': dialogueRateB,
    'dialoguePitchHzB': dialoguePitchHzB,
  };

  factory NovelTtsSettings.fromJson(Map<String, dynamic> json) {
    String resolveVoice(String key, String fallback) {
      final raw = jsonString(json, key).trim();
      return raw.isEmpty ? fallback : NovelTtsVoice.resolve(raw).id;
    }

    final baseRate = jsonDouble(json, 'rate', fallback: defaultRate);
    final basePitchHz = jsonInt(json, 'pitchHz');

    return NovelTtsSettings(
      voiceId: resolveVoice('voiceId', NovelTtsVoice.defaultId),
      rate: baseRate,
      pitchHz: basePitchHz,
      autoNextVolume: jsonBool(json, 'autoNextVolume', fallback: true),
      separateDialogueVoices: jsonBool(json, 'separateDialogueVoices'),
      dialogueVoiceAId: resolveVoice(
        'dialogueVoiceAId',
        defaultDialogueVoiceAId,
      ),
      dialogueRateA: json.containsKey('dialogueRateA')
          ? jsonDouble(json, 'dialogueRateA', fallback: baseRate)
          : baseRate,
      dialoguePitchHzA: json.containsKey('dialoguePitchHzA')
          ? jsonInt(json, 'dialoguePitchHzA', fallback: basePitchHz)
          : basePitchHz,
      dialogueVoiceBId: resolveVoice(
        'dialogueVoiceBId',
        defaultDialogueVoiceBId,
      ),
      dialogueRateB: json.containsKey('dialogueRateB')
          ? jsonDouble(json, 'dialogueRateB', fallback: baseRate)
          : baseRate,
      dialoguePitchHzB: json.containsKey('dialoguePitchHzB')
          ? jsonInt(json, 'dialoguePitchHzB', fallback: basePitchHz)
          : basePitchHz,
    );
  }

  static Future<NovelTtsSettings> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return const NovelTtsSettings();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return NovelTtsSettings.fromJson(decoded);
      }
    } catch (error, stackTrace) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stackTrace,
          source: 'novel_tts',
        ),
      );
    }
    return const NovelTtsSettings();
  }

  static Future<bool> save(NovelTtsSettings settings) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.setString(storageKey, jsonEncode(settings.toJson()));
    } catch (error, stackTrace) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stackTrace,
          source: 'novel_tts',
        ),
      );
      return false;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is NovelTtsSettings &&
      voiceId == other.voiceId &&
      rate == other.rate &&
      pitchHz == other.pitchHz &&
      autoNextVolume == other.autoNextVolume &&
      separateDialogueVoices == other.separateDialogueVoices &&
      dialogueVoiceAId == other.dialogueVoiceAId &&
      dialogueRateA == other.dialogueRateA &&
      dialoguePitchHzA == other.dialoguePitchHzA &&
      dialogueVoiceBId == other.dialogueVoiceBId &&
      dialogueRateB == other.dialogueRateB &&
      dialoguePitchHzB == other.dialoguePitchHzB;

  @override
  int get hashCode => Object.hash(
    voiceId,
    rate,
    pitchHz,
    autoNextVolume,
    separateDialogueVoices,
    dialogueVoiceAId,
    dialogueRateA,
    dialoguePitchHzA,
    dialogueVoiceBId,
    dialogueRateB,
    dialoguePitchHzB,
  );
}
