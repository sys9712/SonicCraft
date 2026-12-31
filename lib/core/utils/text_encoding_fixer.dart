import 'dart:convert';

import 'package:charset/charset.dart' show EucJPCodec, shiftJis;
import 'package:chinese_codec/chinese_codec.dart';

import 's2t_map.dart';

/// 單段文字（檔名或 ID3 標籤）的編碼與繁簡分析結果。
class TextFixResult {
  const TextFixResult({
    required this.original,
    required this.fixed,
    required this.detectedEncoding,
    required this.encodingRepaired,
    required this.hasSimplified,
    required this.simplifiedConverted,
    this.isJapanese = false,
  });

  final String original;
  final String fixed;
  final String detectedEncoding;
  final bool encodingRepaired;
  final bool hasSimplified;
  final bool simplifiedConverted;
  final bool isJapanese;

  bool get changed => original != fixed;
}

/// 純 Dart 文字編碼修復（非 UTF-8 中文／日文 → UTF-8）與簡體轉繁體工具。
class TextEncodingFixer {
  const TextEncodingFixer._();

  /// Windows-1252（CP1252）在 0x80..0x9F 區段對應的 Unicode 反向映射表，
  /// 用於還原經 Windows ID3 標籤或編輯器誤讀的 Shift_JIS / UTF-8 / Big5 / GBK 位元組。
  static const Map<int, int> _cp1252ToByte = <int, int>{
    0x20AC: 0x80,
    0x201A: 0x82,
    0x0192: 0x83,
    0x201E: 0x84,
    0x2026: 0x85,
    0x2020: 0x86,
    0x2021: 0x87,
    0x02C6: 0x88,
    0x2030: 0x89,
    0x0160: 0x8A,
    0x2039: 0x8B,
    0x0152: 0x8C,
    0x017D: 0x8E,
    0x2018: 0x91,
    0x2019: 0x92,
    0x201C: 0x93,
    0x201D: 0x94,
    0x2022: 0x95,
    0x2013: 0x96,
    0x2014: 0x97,
    0x02DC: 0x98,
    0x2122: 0x99,
    0x0161: 0x9A,
    0x203A: 0x9B,
    0x0153: 0x9C,
    0x017E: 0x9E,
    0x0178: 0x9F,
  };

  /// 常見音訊／標籤詞彙覆寫（避免單字一對多轉換產生不自然的台灣繁體用詞）。
  static const Map<String, String> _phraseOverrides = <String, String>{
    '标签': '標籤',
    '音乐': '音樂',
    '音频': '音訊',
    '专辑': '專輯',
    '音轨': '音軌',
    '头发': '頭髮',
    '发烧': '發燒',
    '发声': '發聲',
    '发行': '發行',
    '创作': '創作',
    '制作': '製作',
    '后期': '後期',
    '声道': '聲道',
    '采样': '採樣',
    '简体': '簡體',
    '繁体': '繁體',
  };

  /// 分析文字是否含非 UTF-8 亂碼（Big5 / GBK / GB18030 / Shift_JIS / EUC-JP，
  /// 包含 Latin-1/CP1252 誤讀與 Shift_JIS 誤存為 Big5/GBK 雙重亂碼）以及簡體中文字符。
  static TextFixResult analyzeText(String input, {required bool convertS2T}) {
    if (input.isEmpty) {
      return TextFixResult(
        original: input,
        fixed: input,
        detectedEncoding: 'UTF-8',
        encodingRepaired: false,
        hasSimplified: false,
        simplifiedConverted: false,
      );
    }

    var working = input;
    var detectedEncoding = 'UTF-8';
    var encodingRepaired = false;
    var isJapanese = false;

    final singleByteFix = tryRepairLatin1Mojibake(input);
    if (singleByteFix != null) {
      working = singleByteFix.text;
      detectedEncoding = singleByteFix.encoding;
      encodingRepaired = true;
      isJapanese = singleByteFix.isJapanese;
    } else {
      final doubleFix = tryRepairJapaneseDoubleMojibake(input);
      if (doubleFix != null) {
        working = doubleFix.text;
        detectedEncoding = doubleFix.encoding;
        encodingRepaired = true;
        isJapanese = true;
      } else if (_hasJapaneseKana(working)) {
        isJapanese = true;
      }
    }

    // 日文內容跳過簡體偵測與簡轉繁，避免日文漢字（如 声、楽、発）被誤改為繁體中文。
    final hasSimplified = !isJapanese && containsSimplifiedChinese(working);
    var simplifiedConverted = false;
    if (convertS2T && hasSimplified) {
      final converted = toTraditional(working);
      if (converted != working) {
        working = converted;
        simplifiedConverted = true;
      }
    }

    return TextFixResult(
      original: input,
      fixed: working,
      detectedEncoding: detectedEncoding,
      encodingRepaired: encodingRepaired,
      hasSimplified: hasSimplified,
      simplifiedConverted: simplifiedConverted,
      isJapanese: isJapanese,
    );
  }

  /// 判斷字串是否包含明確的簡體專用字（已排除台灣繁體亦使用的字元）。
  static bool containsSimplifiedChinese(String text) {
    for (final rune in text.runes) {
      final ch = String.fromCharCode(rune);
      if (kSimplifiedToTraditionalChars.containsKey(ch)) {
        return true;
      }
    }
    return false;
  }

  /// 將簡體中文轉換為繁體中文。
  static String toTraditional(String input) {
    var text = input;
    for (final entry in _phraseOverrides.entries) {
      if (text.contains(entry.key)) {
        text = text.replaceAll(entry.key, entry.value);
      }
    }

    final buffer = StringBuffer();
    for (final rune in text.runes) {
      final ch = String.fromCharCode(rune);
      buffer.write(kSimplifiedToTraditionalChars[ch] ?? ch);
    }
    return buffer.toString();
  }

  /// 嘗試將誤以 ISO-8859-1（Latin-1）或 Windows-1252（CP1252）解碼的
  /// UTF-8 / Big5 / GBK / GB18030 / Shift_JIS / EUC-JP 位元組還原為正確 UTF-8。
  static ({String text, String encoding, bool isJapanese})?
  tryRepairLatin1Mojibake(String input) {
    final bytes = _toSingleByteList(input);
    if (bytes == null) return null;
    return decodeBestBytes(bytes);
  }

  /// 嘗試修復「Shift_JIS / EUC-JP 位元組誤存為 Big5 / GBK」的雙重亂碼。
  ///
  /// 僅在重新解碼後出現明確的平假名／片假名且無亂碼字元時才認定修復，避免誤傷正常中文。
  static ({String text, String encoding})? tryRepairJapaneseDoubleMojibake(
    String input,
  ) {
    // 若已含假名，視為正常日文文字不處理。
    if (_hasJapaneseKana(input)) return null;

    var hasNonAscii = false;
    for (final rune in input.runes) {
      if (rune >= 0x80) {
        hasNonAscii = true;
        break;
      }
    }
    if (!hasNonAscii) return null;

    final sources = <({String name, Encoding codec})>[
      (name: 'Big5', codec: big5),
      (name: 'GBK', codec: gbk),
    ];

    for (final src in sources) {
      final bytes = _tryEncode(input, src.codec);
      if (bytes == null || bytes.isEmpty) continue;

      final sjisText = _tryDecodeStrict(bytes, shiftJis);
      if (sjisText != null && _isStrongJapaneseMatch(sjisText)) {
        return (text: sjisText, encoding: 'Shift_JIS（${src.name}亂碼修復）');
      }

      // EucJPCodec 內部 allowMalformed 判斷反轉，使用 strict 解碼並自行攔截例外與 U+FFFD。
      final eucText = _tryDecodeEucJpStrict(bytes);
      if (eucText != null && _isStrongJapaneseMatch(eucText)) {
        return (text: eucText, encoding: 'EUC-JP（${src.name}亂碼修復）');
      }
    }

    return null;
  }

  /// 嘗試將未知編碼的原始位元組自動辨識並解碼為 UTF-8 字串（含中／日文）。
  static ({String text, String encoding, bool isJapanese})? decodeBestBytes(
    List<int> bytes,
  ) {
    // 1. 先嘗試嚴格 UTF-8
    final utf8Text = tryDecode(bytes, utf8);
    if (utf8Text != null && _hasMeaningfulNonAscii(utf8Text)) {
      return (
        text: utf8Text,
        encoding: 'UTF-8（亂碼修復）',
        isJapanese: _hasJapaneseKana(utf8Text),
      );
    }

    // 2. 評分候選中文／日文編碼
    ({String text, String encoding, bool isJapanese, int score})? best;

    void consider(String name, String? decoded, bool isJa, int score) {
      if (decoded == null || score <= 0) return;
      if (best == null || score > best!.score) {
        best = (text: decoded, encoding: name, isJapanese: isJa, score: score);
      }
    }

    // 中文候選：Big5 / GBK / GB18030
    for (final candidate in <({String name, Encoding codec})>[
      (name: 'Big5', codec: big5),
      (name: 'GBK', codec: gbk),
      (name: 'GB18030', codec: gb18030),
    ]) {
      final decoded = tryDecode(bytes, candidate.codec);
      if (decoded == null || !verifyRoundTrip(bytes, candidate.codec)) {
        continue;
      }
      final score = _scoreChineseBytes(
        bytes,
        decoded,
        codecName: candidate.name,
      );
      consider(candidate.name, decoded, false, score);
    }

    // 日文候選：Shift_JIS / EUC-JP
    final sjisDecoded = _tryDecodeStrict(bytes, shiftJis);
    if (sjisDecoded != null && _bytesRoundTrip(bytes, sjisDecoded, shiftJis)) {
      consider('Shift_JIS', sjisDecoded, true, _scoreJapaneseText(sjisDecoded));
    }

    final eucDecoded = _tryDecodeEucJpStrict(bytes);
    if (eucDecoded != null) {
      consider('EUC-JP', eucDecoded, true, _scoreJapaneseText(eucDecoded));
    }

    if (best == null) return null;
    return (
      text: best!.text,
      encoding: best!.encoding,
      isJapanese: best!.isJapanese,
    );
  }

  /// 保留給既有呼叫者的相容別名。
  static ({String text, String encoding})? decodeBestChineseBytes(
    List<int> bytes,
  ) {
    final res = decodeBestBytes(bytes);
    if (res == null) return null;
    return (text: res.text, encoding: res.encoding);
  }

  static List<int>? _toSingleByteList(String input) {
    final bytes = <int>[];
    var hasHighByte = false;
    for (final rune in input.runes) {
      if (rune <= 0xFF) {
        if (rune >= 0x80) hasHighByte = true;
        bytes.add(rune);
        continue;
      }
      final mapped = _cp1252ToByte[rune];
      if (mapped == null) return null;
      hasHighByte = true;
      bytes.add(mapped);
    }
    return hasHighByte ? bytes : null;
  }

  static List<int>? _tryEncode(String input, Encoding codec) {
    try {
      return codec.encode(input);
    } catch (_) {
      return null;
    }
  }

  static String? _tryDecodeStrict(List<int> bytes, Encoding codec) {
    try {
      final decoded = codec.decode(bytes);
      for (final rune in decoded.runes) {
        if (rune == 0xFFFD || (rune < 0x20 && rune != 0x09 && rune != 0x0A)) {
          return null;
        }
      }
      return decoded;
    } catch (_) {
      return null;
    }
  }

  static String? _tryDecodeEucJpStrict(List<int> bytes) {
    try {
      // charset 2.0.1 的 EucJPCodec 預設會以 U+FFFD 取代無效序列（allowMalformed 旗標反轉），
      // 故自行檢查 U+FFFD 並驗證位元組 round-trip。
      final decoded = const EucJPCodec().decode(bytes);
      for (final rune in decoded.runes) {
        if (rune == 0xFFFD || (rune < 0x20 && rune != 0x09 && rune != 0x0A)) {
          return null;
        }
      }
      if (!_bytesRoundTrip(bytes, decoded, const EucJPCodec())) {
        return null;
      }
      return decoded;
    } catch (_) {
      return null;
    }
  }

  static bool _bytesRoundTrip(
    List<int> originalBytes,
    String decoded,
    Encoding codec,
  ) {
    try {
      final reEncoded = codec.encode(decoded);
      if (reEncoded.length != originalBytes.length) return false;
      for (var i = 0; i < originalBytes.length; i++) {
        if (reEncoded[i] != originalBytes[i]) return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  static bool _isStrongJapaneseMatch(String text) {
    var fullWidthKanaCount = 0;
    var badCount = 0;
    for (final rune in text.runes) {
      if (rune == 0xFFFD || (rune < 0x20 && rune != 0x09 && rune != 0x0A)) {
        return false;
      }
      if (_isFullWidthKana(rune)) {
        fullWidthKanaCount++;
      } else if (rune == 0x30FC ||
          _isCjkIdeograph(rune) ||
          (rune >= 0x20 && rune <= 0x7E) ||
          (rune >= 0x3000 && rune <= 0x303F)) {
        // 合法全形日文常見字元
      } else {
        // 半形片假名（0xFF66..0xFF9F）在 Big5/GBK 位元組誤解時極易出現，視為異常字元避免誤判中文。
        badCount++;
      }
    }
    return fullWidthKanaCount >= 2 && badCount == 0;
  }

  static int _scoreJapaneseText(String text) {
    var score = 0;
    var fullWidthKanaCount = 0;
    var halfWidthKanaCount = 0;
    var cjkCount = 0;
    for (final rune in text.runes) {
      if (rune == 0xFFFD || (rune < 0x20 && rune != 0x09 && rune != 0x0A)) {
        return -1;
      }
      if (_isFullWidthKana(rune)) {
        fullWidthKanaCount++;
        score += 14;
      } else if (_isHalfWidthKana(rune)) {
        // EUC-JP 與 Big5 的 0xA1..0xDF 位元組常被 Shift_JIS 誤解為半形片假名，降低評分避免誤判。
        halfWidthKanaCount++;
        score -= 8;
      } else if (rune == 0x30FC || rune == 0x30FB) {
        score += 6;
      } else if (_isCjkIdeograph(rune)) {
        cjkCount++;
        score += 8;
      } else if (rune >= 0x20 && rune <= 0x7E) {
        score += 1;
      } else if ((rune >= 0x3000 && rune <= 0x303F) ||
          (rune >= 0xFF00 && rune <= 0xFFEF)) {
        score += 3;
      } else {
        score -= 6;
      }
    }
    if (fullWidthKanaCount == 0 && cjkCount == 0) return -1;
    if (halfWidthKanaCount > fullWidthKanaCount) return -1;
    // 沒有全形假名時保守不搶贏中文常用區判斷（避免純中文被誤認成 Shift_JIS）。
    if (fullWidthKanaCount == 0) return score ~/ 2;
    return score;
  }

  static bool _hasMeaningfulNonAscii(String text) {
    for (final rune in text.runes) {
      if (_isCjkIdeograph(rune) ||
          _isFullWidthKana(rune) ||
          (rune >= 0x3000 && rune <= 0x303F)) {
        return true;
      }
    }
    return false;
  }

  static bool _hasJapaneseKana(String text) {
    for (final rune in text.runes) {
      if (_isFullWidthKana(rune)) return true;
    }
    return false;
  }

  static bool _isFullWidthKana(int rune) {
    // 全形平假名 0x3040..0x309F、全形片假名 0x30A0..0x30FF
    return (rune >= 0x3040 && rune <= 0x309F) ||
        (rune >= 0x30A0 && rune <= 0x30FF);
  }

  static bool _isHalfWidthKana(int rune) {
    // 半形片假名 0xFF66..0xFF9F
    return rune >= 0xFF66 && rune <= 0xFF9F;
  }

  static int _scoreChineseBytes(
    List<int> bytes,
    String decoded, {
    required String codecName,
  }) {
    var cjkCount = 0;
    for (final rune in decoded.runes) {
      if (rune == 0xFFFD || (rune < 0x20 && rune != 0x09 && rune != 0x0A)) {
        return -1;
      }
      if (_isCjkIdeograph(rune)) {
        cjkCount++;
      }
    }
    if (cjkCount == 0) return -1;

    var score = 0;
    var i = 0;
    while (i < bytes.length) {
      final b0 = bytes[i];
      if (b0 < 0x80) {
        if (b0 >= 0x20 && b0 <= 0x7E) score += 1;
        i += 1;
        continue;
      }
      if (i + 1 >= bytes.length) return -1;
      final b1 = bytes[i + 1];

      if (codecName == 'Big5') {
        final inLevel1 =
            b0 >= 0xA4 && b0 <= 0xC6 && !(b0 == 0xC6 && b1 >= 0x7F);
        final inLevel2 = b0 >= 0xC9 && b0 <= 0xF9;
        final inPunct = b0 >= 0xA1 && b0 <= 0xA3;
        if (inLevel1) {
          score += 10;
        } else if (inPunct) {
          score += 3;
        } else if (inLevel2) {
          score += 2;
        } else {
          score -= 4;
        }
      } else {
        final isTrail = b1 >= 0xA1 && b1 <= 0xFE;
        final inLevel1 = b0 >= 0xB0 && b0 <= 0xD7 && isTrail;
        final inLevel2 = b0 >= 0xD8 && b0 <= 0xF7 && isTrail;
        final inPunct = b0 >= 0xA1 && b0 <= 0xA9 && isTrail;
        if (inLevel1) {
          score += 10;
        } else if (inPunct) {
          score += 3;
        } else if (inLevel2) {
          score += 2;
        } else {
          score += 1;
        }
      }
      i += 2;
    }

    if (codecName == 'Big5') score += 1;
    return score;
  }

  static bool _isCjkIdeograph(int rune) {
    return (rune >= 0x4E00 && rune <= 0x9FFF) ||
        (rune >= 0x3400 && rune <= 0x4DBF);
  }
}
