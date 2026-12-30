/// 時間與檔案大小格式化工具。
class TimeFormatter {
  const TimeFormatter._();

  /// 將毫秒轉換為 `HH:MM:SS` 格式。
  ///
  /// 若 [durationMs] 為 null 或小於 0，回傳 `--:--:--`。
  static String formatDurationMs(int? durationMs) {
    if (durationMs == null || durationMs < 0) {
      return '--:--:--';
    }
    final totalSeconds = durationMs ~/ 1000;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final hh = hours.toString().padLeft(2, '0');
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }

  /// 將位元組數轉換為易讀的檔案大小字串（如 `4.2 MB`）。
  static String formatFileSize(int bytes) {
    if (bytes < 0) return '--';
    if (bytes < 1024) return '$bytes B';
    const units = ['KB', 'MB', 'GB', 'TB'];
    var value = bytes / 1024.0;
    var unitIndex = 0;
    while (value >= 1024 && unitIndex < units.length - 1) {
      value /= 1024.0;
      unitIndex++;
    }
    final decimals = value >= 100 ? 0 : (value >= 10 ? 1 : 2);
    return '${value.toStringAsFixed(decimals)} ${units[unitIndex]}';
  }

  /// 產生 Log 檔案名稱用時間戳記：`YYYY-MM-DD_HHMMSS`。
  static String formatLogFileTimestamp(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    return '$y-$m-${d}_$hh$mm$ss';
  }

  /// 產生 Log 單行前綴時間：`HH:MM:SS`。
  static String formatLogLineTime(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }
}
