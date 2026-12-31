import 'dart:convert';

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
  });

  final String original;
  final String fixed;
  final String detectedEncoding;
  final bool encodingRepaired;
  final bool hasSimplified;
  final bool simplifiedConverted;

  bool get changed => original != fixed;
}

/// 純 Dart 文字編碼修復（非 UTF-8 → UTF-8）與簡體轉繁體工具。
class TextEncodingFixer {
  const TextEncodingFixer._();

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

  /// 分析文字是否含非 UTF-8（常見於 ID3v1/v2.3 被誤當 Latin-1 讀入的 Big5/GBK 亂碼）
  /// 以及是否含明確的簡體中文字符。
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

    final mojibake = tryRepairLatin1Mojibake(input);
    if (mojibake != null) {
      working = mojibake.text;
      detectedEncoding = mojibake.encoding;
      encodingRepaired = true;
    }

    final hasSimplified = containsSimplifiedChinese(working);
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

  /// 嘗試將誤以 ISO-8859-1（Latin-1）解碼的 UTF-8 / Big5 / GBK / GB18030 位元組還原為正確 UTF-8。
  ///
  /// 若原始字串本來就包含 > 0xFF 的字元（如正常中文），或全部為 ASCII，則直接回傳 null。
  static ({String text, String encoding})? tryRepairLatin1Mojibake(
    String input,
  ) {
    var hasHighByte = false;
    for (final unit in input.codeUnits) {
      if (unit > 0xFF) return null;
      if (unit >= 0x80) hasHighByte = true;
    }
    if (!hasHighByte) return null;

    final bytes = latin1.encode(input);
    return decodeBestChineseBytes(bytes);
  }

  /// 嘗試將未知編碼的原始位元組自動辨識並解碼為 UTF-8 字串。
  static ({String text, String encoding})? decodeBestChineseBytes(
    List<int> bytes,
  ) {
    // 1. 先嘗試嚴格 UTF-8
    final utf8Text = tryDecode(bytes, utf8);
    if (utf8Text != null && _hasMeaningfulNonAscii(utf8Text)) {
      return (text: utf8Text, encoding: 'UTF-8（亂碼修復）');
    }

    // 2. 評分候選中文編碼：Big5（台灣常見）/ GBK / GB18030
    final candidates = <({String name, Encoding codec})>[
      (name: 'Big5', codec: big5),
      (name: 'GBK', codec: gbk),
      (name: 'GB18030', codec: gb18030),
    ];

    ({String text, String encoding, int score})? best;
    for (final candidate in candidates) {
      final decoded = tryDecode(bytes, candidate.codec);
      if (decoded == null) continue;
      if (!verifyRoundTrip(bytes, candidate.codec)) continue;

      final score = _scoreChineseBytes(
        bytes,
        decoded,
        codecName: candidate.name,
      );
      if (score <= 0) continue;
      if (best == null || score > best.score) {
        best = (text: decoded, encoding: candidate.name, score: score);
      }
    }

    if (best == null) return null;
    return (text: best.text, encoding: best.encoding);
  }

  static bool _hasMeaningfulNonAscii(String text) {
    for (final rune in text.runes) {
      if (_isCjkIdeograph(rune) || (rune >= 0x3000 && rune <= 0x303F)) {
        return true;
      }
    }
    return false;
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
        // Big5 常用一級字：0xA440..0xC67E；次常用二級字：0xC940..0xF9D5。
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
        // GB2312 一級常用漢字：0xB0A1..0xD7F9；二級字：0xD8A1..0xF7FE。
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

    // 分數完全相同時，因目標環境為繁體中文，略微偏好 Big5；其次偏好 GBK。
    if (codecName == 'Big5') score += 1;
    return score;
  }

  static bool _isCjkIdeograph(int rune) {
    return (rune >= 0x4E00 && rune <= 0x9FFF) ||
        (rune >= 0x3400 && rune <= 0x4DBF);
  }
}
