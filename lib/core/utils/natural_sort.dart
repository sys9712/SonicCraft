/// 自然排序（Natural Sort）比較器，確保 `2.mp3` 排在 `10.mp3` 之前。
class NaturalSort {
  const NaturalSort._();

  static final RegExp _tokenRegex = RegExp(r'(\d+|\D+)');

  static int compare(String a, String b) {
    final tokensA = _tokenRegex.allMatches(a).map((m) => m.group(0)!).toList();
    final tokensB = _tokenRegex.allMatches(b).map((m) => m.group(0)!).toList();

    final minLen = tokensA.length < tokensB.length
        ? tokensA.length
        : tokensB.length;

    for (var i = 0; i < minLen; i++) {
      final ta = tokensA[i];
      final tb = tokensB[i];
      if (ta == tb) continue;

      final numA = BigInt.tryParse(ta);
      final numB = BigInt.tryParse(tb);

      if (numA != null && numB != null) {
        final cmp = numA.compareTo(numB);
        if (cmp != 0) return cmp;
        // 數值相同時，前導零較短者優先（如 "2" < "02"）。
        if (ta.length != tb.length) return ta.length.compareTo(tb.length);
      } else {
        final cmp = ta.toLowerCase().compareTo(tb.toLowerCase());
        if (cmp != 0) return cmp;
      }
    }

    return tokensA.length.compareTo(tokensB.length);
  }
}
