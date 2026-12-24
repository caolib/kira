import 'package:flutter/foundation.dart';

@immutable
class NovelTtsVoice {
  const NovelTtsVoice({
    required this.id,
    required this.name,
    required this.locale,
    required this.description,
    required this.isFemale,
  });

  final String id;
  final String name;
  final String locale;
  final String description;
  final bool isFemale;

  /// Edge TTS SSML 要求的完整音色标识，如：
  /// - `Microsoft Server Speech Text to Speech Voice (zh-CN, XiaoxiaoNeural)`
  /// - `Microsoft Server Speech Text to Speech Voice (zh-CN-liaoning, XiaobeiNeural)`
  String get ssmlName {
    final splitIndex = id.lastIndexOf('-');
    if (splitIndex <= 0 || splitIndex >= id.length - 1) {
      return 'Microsoft Server Speech Text to Speech Voice ($locale, $id)';
    }
    final voiceLocale = id.substring(0, splitIndex);
    final shortName = id.substring(splitIndex + 1);
    return 'Microsoft Server Speech Text to Speech Voice ($voiceLocale, $shortName)';
  }

  static const defaultId = 'zh-CN-XiaoxiaoNeural';

  static const List<NovelTtsVoice> presets = [
    NovelTtsVoice(
      id: 'zh-CN-XiaoxiaoNeural',
      name: '晓晓',
      locale: 'zh-CN',
      description: '普通话 · 温暖女声',
      isFemale: true,
    ),
    NovelTtsVoice(
      id: 'zh-CN-XiaoyiNeural',
      name: '晓伊',
      locale: 'zh-CN',
      description: '普通话 · 活泼女声',
      isFemale: true,
    ),
    NovelTtsVoice(
      id: 'zh-CN-YunxiNeural',
      name: '云希',
      locale: 'zh-CN',
      description: '普通话 · 阳光男声',
      isFemale: false,
    ),
    NovelTtsVoice(
      id: 'zh-CN-YunjianNeural',
      name: '云健',
      locale: 'zh-CN',
      description: '普通话 · 沉稳男声',
      isFemale: false,
    ),
    NovelTtsVoice(
      id: 'zh-CN-YunyangNeural',
      name: '云扬',
      locale: 'zh-CN',
      description: '普通话 · 播音男声',
      isFemale: false,
    ),
    NovelTtsVoice(
      id: 'zh-CN-YunxiaNeural',
      name: '云夏',
      locale: 'zh-CN',
      description: '普通话 · 少年男声',
      isFemale: false,
    ),
    NovelTtsVoice(
      id: 'zh-CN-liaoning-XiaobeiNeural',
      name: '晓北',
      locale: 'zh-CN',
      description: '东北话 · 爽朗女声',
      isFemale: true,
    ),
    NovelTtsVoice(
      id: 'zh-CN-shaanxi-XiaoniNeural',
      name: '晓妮',
      locale: 'zh-CN',
      description: '陕西话 · 明快女声',
      isFemale: true,
    ),
    NovelTtsVoice(
      id: 'zh-TW-HsiaoChenNeural',
      name: '晓臻',
      locale: 'zh-TW',
      description: '台湾国语 · 柔和女声',
      isFemale: true,
    ),
    NovelTtsVoice(
      id: 'zh-TW-HsiaoYuNeural',
      name: '晓雨',
      locale: 'zh-TW',
      description: '台湾国语 · 清新女声',
      isFemale: true,
    ),
    NovelTtsVoice(
      id: 'zh-TW-YunJheNeural',
      name: '云哲',
      locale: 'zh-TW',
      description: '台湾国语 · 温和男声',
      isFemale: false,
    ),
    NovelTtsVoice(
      id: 'zh-HK-HiuGaaiNeural',
      name: '晓佳',
      locale: 'zh-HK',
      description: '粤语 · 清晰女声',
      isFemale: true,
    ),
    NovelTtsVoice(
      id: 'zh-HK-HiuMaanNeural',
      name: '晓曼',
      locale: 'zh-HK',
      description: '粤语 · 柔和女声',
      isFemale: true,
    ),
    NovelTtsVoice(
      id: 'zh-HK-WanLungNeural',
      name: '云龙',
      locale: 'zh-HK',
      description: '粤语 · 温和男声',
      isFemale: false,
    ),
  ];

  static NovelTtsVoice resolve(String id) {
    for (final voice in presets) {
      if (voice.id == id) return voice;
    }
    return presets.first;
  }
}
