import 'dart:convert';
import 'dart:typed_data';

/// 微软 Edge TTS Sec-MS-GEC v2 令牌生成器（`<16 hex>-<64 hex>`）。
///
/// 移植自 rany2/edge-tts `drm.py`，所有 32-bit 运算显式掩码，
/// 在 Android / iOS / Windows / macOS / Linux 原生 Dart VM 上一致。
abstract final class EdgeTtsDrm {
  static const int _winEpochSeconds = 11644473600;
  static const int _u32Mask = 0xFFFFFFFF;

  static const List<int> _sha256Initial = [
    0x6A09E667,
    0xBB67AE85,
    0x3C6EF372,
    0xA54FF53A,
    0x510E527F,
    0x9B05688C,
    0x1F83D9AB,
    0x5BE0CD19,
  ];

  static const List<int> _sha256State = [
    0xFD9FBEA2,
    0x91243CE7,
    0xBE499094,
    0xCD2E1E0A,
    0x6C006F49,
    0x04BD35AB,
    0xFEB0A7E4,
    0x03EFFBD2,
  ];

  static const List<int> _sha256Schedule = [
    0xEB24BF9E,
    0x1558691F,
    0xA0C09EE2,
    0x0CFA32BA,
    0xA622EE8C,
    0xD1DD9491,
    0xC0DD25A0,
    0xF9E70AB6,
    0xF0C31573,
    0x7058CE4E,
    0x7188E606,
    0x00E5AB33,
    0xD258B060,
    0x72766564,
  ];

  static const List<int> _sha256RoundConstants = [
    0x428A2F98,
    0x71374491,
    0xB5C0FBCF,
    0xE9B5DBA5,
    0x3956C25B,
    0x59F111F1,
    0x923F82A4,
    0xAB1C5ED5,
    0xD807AA98,
    0x12835B01,
    0x243185BE,
    0x550C7DC3,
    0x72BE5D74,
    0x80DEB1FE,
    0x9BDC06A7,
    0xC19BF174,
    0xE49B69C1,
    0xEFBE4786,
    0x0FC19DC6,
    0x240CA1CC,
    0x2DE92C6F,
    0x4A7484AA,
    0x5CB0A9DC,
    0x76F988DA,
    0x983E5152,
    0xA831C66D,
    0xB00327C8,
    0xBF597FC7,
    0xC6E00BF3,
    0xD5A79147,
    0x06CA6351,
    0x14292967,
    0x27B70A85,
    0x2E1B2138,
    0x4D2C6DFC,
    0x53380D13,
    0x650A7354,
    0x766A0ABB,
    0x81C2C92E,
    0x92722C85,
    0xA2BFE8A1,
    0xA81A664B,
    0xC24B8B70,
    0xC76C51A3,
    0xD192E819,
    0xD6990624,
    0xF40E3585,
    0x106AA070,
    0x19A4C116,
    0x1E376C08,
    0x2748774C,
    0x34B0BCB5,
    0x391C0CB3,
    0x4ED8AA4A,
    0x5B9CCA4F,
    0x682E6FF3,
    0x748F82EE,
    0x78A5636F,
    0x84C87814,
    0x8CC70208,
    0x90BEFFFA,
    0xA4506CEB,
    0xBEF9A3F7,
    0xC67178F2,
  ];

  static const int _sha256Adjustment = 0xC9DC06A7;
  static const int _sha256Sigma0Adjustment = 0x059C0B80;
  static const int _sha256Sigma1Adjustment = 0x000B92C0;

  static final List<int> _sha256BlockConstants = [
    ..._sha256RoundConstants.sublist(0, 14),
    _sha256Adjustment,
    ..._sha256RoundConstants.sublist(15),
  ];

  static const List<(int, int)> _cs64Coefficients = [
    (0xE82E91B1, 0xB32700D0),
    (0x44DE24C6, 0x88DFF51D),
    (0x3BEB65BC, 0x29514038),
    (0xC89C5933, 0xB328CBDF),
    (0x8D1EC211, 0xD405B4D5),
    (0x314EF5D5, 0x26E55F3C),
    (0xE92491B1, 0x607801C6),
    (0xF0A5B9D5, 0x82B2C1FB),
    (0x06064CF3, 0xFA51A3DA),
    (0xDA79FA60, 0x207CC464),
    (0xBED20560, 0x3C3C74F3),
    (0x89F9C9F8, 0xD2D14B61),
    (0x35FA38C6, 0xBB04A2C1),
    (0xCB49E3C6, 0xC5626167),
  ];

  static const int _cs64Factor = 0x82893933;
  static const int _cs64Adjustment0 = 0xF2F90B1A;
  static const int _cs64Adjustment1 = 0x0B1A0000;

  static int _rotr32(int value, int shift) {
    final v = value & _u32Mask;
    return ((v >>> shift) | ((v << (32 - shift)) & _u32Mask)) & _u32Mask;
  }

  static int _rol16(int value) {
    final v = value & _u32Mask;
    return (((v << 16) & _u32Mask) | (v >>> 16)) & _u32Mask;
  }

  static int _sigma0(int value) {
    final v = value & _u32Mask;
    return (_rotr32(v, 7) ^ _rotr32(v, 18) ^ (v >>> 3)) & _u32Mask;
  }

  static int _sigma1(int value) {
    final v = value & _u32Mask;
    return (_rotr32(v, 17) ^ _rotr32(v, 19) ^ (v >>> 10)) & _u32Mask;
  }

  static List<int> _sha256Rounds(
    List<int> state,
    List<int> words, {
    int firstRound = 0,
  }) {
    var a = state[0];
    var b = state[1];
    var c = state[2];
    var d = state[3];
    var e = state[4];
    var f = state[5];
    var g = state[6];
    var h = state[7];
    final constants = firstRound == 14
        ? _sha256BlockConstants
        : _sha256RoundConstants;

    for (var i = firstRound; i < 64; i++) {
      final bigSigma1 = _rotr32(e, 6) ^ _rotr32(e, 11) ^ _rotr32(e, 25);
      final ch = (g ^ (e & (f ^ g))) & _u32Mask;
      final t1 = (h + bigSigma1 + ch + constants[i] + words[i]) & _u32Mask;
      final bigSigma0 = _rotr32(a, 2) ^ _rotr32(a, 13) ^ _rotr32(a, 22);
      final maj = ((a & b) | (c & (a | b))) & _u32Mask;
      final t2 = (bigSigma0 + maj) & _u32Mask;
      h = g;
      g = f;
      f = e;
      e = (d + t1) & _u32Mask;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & _u32Mask;
    }
    return [a, b, c, d, e, f, g, h];
  }

  static void _expandSchedule(List<int> words, {int firstWord = 16}) {
    for (var i = firstWord; i < 64; i++) {
      final w =
          (_sigma1(words[i - 2]) +
              words[i - 7] +
              _sigma0(words[i - 15]) +
              words[i - 16]) &
          _u32Mask;
      words.add(w);
    }
  }

  static List<int> _sha256Init(Uint8List head7) {
    final words = List<int>.filled(14, 0, growable: true);
    words.add((head7[0] << 16) | (head7[1] << 8) | head7[2]);
    words.add((head7[3] << 24) | (head7[4] << 16) | (head7[5] << 8) | head7[6]);
    for (var i = 16; i < 30; i++) {
      var value = _sha256Schedule[i - 16];
      if (i - 2 >= 14) {
        final s1 = _sigma1(words[i - 2]);
        value += i == 16 ? (s1 ^ _sha256Sigma1Adjustment) : s1;
      }
      if (i - 7 >= 14) {
        value += words[i - 7];
      }
      if (i - 15 >= 14) {
        final s0 = _sigma0(words[i - 15]);
        value += i == 29 ? (s0 ^ _sha256Sigma0Adjustment) : s0;
      }
      words.add(value & _u32Mask);
    }
    words.add(
      (_sigma1(words[28]) +
              words[23] +
              _sigma0(words[15]) +
              words[14] +
              _sha256Adjustment -
              _sha256RoundConstants[14]) &
          _u32Mask,
    );
    _expandSchedule(words, firstWord: 31);
    final working = _sha256Rounds(_sha256State, words, firstRound: 14);
    return [
      for (var i = 0; i < 8; i++) (_sha256Initial[i] + working[i]) & _u32Mask,
    ];
  }

  static Uint8List _sha256Digest(Uint8List data) {
    final totalLength = 57 + data.length;
    final tail = data.sublist(7);
    final padZeros = (55 - totalLength) % 64;
    final zeroCount = padZeros < 0 ? padZeros + 64 : padZeros;
    final padded = Uint8List(tail.length + 1 + zeroCount + 8);
    padded.setRange(0, tail.length, tail);
    padded[tail.length] = 0x80;
    final bitLen = totalLength * 8;
    final bd = ByteData.sublistView(padded);
    bd.setUint32(padded.length - 8, (bitLen >>> 32) & _u32Mask);
    bd.setUint32(padded.length - 4, bitLen & _u32Mask);

    var state = _sha256Init(Uint8List.sublistView(data, 0, 7));
    for (var offset = 0; offset < padded.length; offset += 64) {
      final words = <int>[
        for (var i = 0; i < 16; i++) bd.getUint32(offset + i * 4),
      ];
      _expandSchedule(words);
      final working = _sha256Rounds(state, words);
      state = [for (var i = 0; i < 8; i++) (state[i] + working[i]) & _u32Mask];
    }

    final out = Uint8List(32);
    final outBd = ByteData.sublistView(out);
    for (var i = 0; i < 8; i++) {
      outBd.setUint32(i * 4, state[i]);
    }
    return out;
  }

  static List<int> _wordsLe4Even(Uint8List data) {
    final pad = (-data.length) % 4;
    final padCount = pad < 0 ? pad + 4 : pad;
    final padded = Uint8List(data.length + padCount);
    padded.setRange(0, data.length, data);
    if (padded.isEmpty) return const [];
    final bd = ByteData.sublistView(padded);
    final words = <int>[
      for (var i = 0; i < padded.length; i += 4) bd.getUint32(i, Endian.little),
    ];
    if (words.length.isOdd) words.add(0);
    return words;
  }

  static (int, int) _cs64Digest(Uint8List data, Uint8List digest) {
    final digestBd = ByteData.sublistView(digest);
    final keyA = (digestBd.getUint32(0, Endian.little) | 1) & _u32Mask;
    final keyB = (digestBd.getUint32(4, Endian.little) | 1) & _u32Mask;
    final factor0 = (keyA * _cs64Factor) & _u32Mask;
    final factor1 = (keyB * _cs64Factor) & _u32Mask;

    final terms = <int>[
      for (var i = 0; i < _cs64Coefficients.length; i++)
        (_cs64Coefficients[i].$1 * (i.isEven ? factor0 : factor1)) & _u32Mask,
    ];
    final offsets = <int>[for (final entry in _cs64Coefficients) entry.$2];

    final prefixed = Uint8List(data.length + 1);
    prefixed.setRange(1, prefixed.length, data);
    final words = _wordsLe4Even(prefixed);
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      var term = (word * (i.isEven ? keyA : keyB)) & _u32Mask;
      var offset =
          (_rol16(word) * (i.isEven ? 0xEF0569FB : 0xC31713DB)) & _u32Mask;
      if (i == 0) {
        term = (term + _cs64Adjustment0 * factor0) & _u32Mask;
        offset = (offset + _cs64Adjustment1) & _u32Mask;
      }
      terms.add(term);
      offsets.add(offset);
    }

    var swapAcc = 0;
    var swapLast = 0;
    var state = 0;
    var acc = 0;
    for (var i = 0; i < terms.length; i += 2) {
      final x = terms[i];
      final y = terms[i + 1];

      var t = _rol16((offsets[i] + x) & _u32Mask);
      var q = (t * 0x76F50F34) & _u32Mask;
      swapAcc =
          (swapAcc + ((_rol16(q) * 0xC3EFEA97 + q) & _u32Mask)) & _u32Mask;

      t = _rol16((offsets[i + 1] + y) & _u32Mask);
      q = (t * 0x1881CE3C) & _u32Mask;
      swapLast = (_rol16(q) * 0x35BD1EC9 + q) & _u32Mask;
      swapAcc = (swapAcc + swapLast) & _u32Mask;

      state = (state * keyA + x) & _u32Mask;
      state = (_rol16(state) * 0xCF98B111) & _u32Mask;
      state = (_rol16(state) * 0x87085B9F) & _u32Mask;
      state = (_rol16(state) * 0x12CEB96D) & _u32Mask;
      state = (_rol16(state) * 0x257E1D83) & _u32Mask;
      acc = (acc + state) & _u32Mask;

      t = (state * keyB + y) & _u32Mask;
      t = (_rol16(t) * 0xA27416F5) & _u32Mask;
      t = (_rol16(t) * 0xD38396FF) & _u32Mask;
      state =
          (_rol16((_rol16(t) * 0x7C932B89) & _u32Mask) * 0xBFA49F69) & _u32Mask;
      acc = (acc + state) & _u32Mask;
    }

    return ((swapLast ^ state) & _u32Mask, (swapAcc ^ acc) & _u32Mask);
  }

  static String _toUpperHex(Uint8List bytes) {
    final buffer = StringBuffer();
    for (final byte in bytes) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString().toUpperCase();
  }

  /// 计算 Sec-MS-GEC v2 令牌，返回 `<16 hex>-<64 hex>`。
  static String generateSecMsGecV2(
    DateTime utcNow, {
    required String trustedClientToken,
    double clockSkewSeconds = 0,
  }) {
    final unixSeconds =
        utcNow.toUtc().millisecondsSinceEpoch / 1000.0 + clockSkewSeconds;
    var ticks = unixSeconds + _winEpochSeconds;
    ticks -= ticks % 300;
    final ticks100ns = (ticks * 1e7).round();
    final data = Uint8List.fromList(
      ascii.encode('$ticks100ns$trustedClientToken'),
    );
    final digest = _sha256Digest(data);
    final (w0, w1) = _cs64Digest(data, digest);
    final cs64Bytes = Uint8List(8);
    final bd = ByteData.sublistView(cs64Bytes);
    bd.setUint32(0, w0, Endian.little);
    bd.setUint32(4, w1, Endian.little);
    return '${_toUpperHex(cs64Bytes)}-${_toUpperHex(digest)}';
  }
}
