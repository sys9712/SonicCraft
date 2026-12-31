import 'dart:io';

import 'package:path/path.dart' as p;

/// 跨平台路徑處理、安全暫存檔命名與原子替換工具。
///
/// 所有路徑操作皆使用 `package:path`，禁止手動拼接分隔符。
class PathUtils {
  const PathUtils._();

  static const String tempMp3Suffix = '.tmp.mp3';

  /// 判斷路徑是否為本工具產生的暫存 MP3 檔案。
  static bool isTempMp3(String filePath) {
    return filePath.toLowerCase().endsWith(tempMp3Suffix);
  }

  /// 判斷路徑是否為合法的 MP3 檔案（排除暫存檔）。
  static bool isMp3File(String filePath) {
    final lower = filePath.toLowerCase();
    return lower.endsWith('.mp3') && !lower.endsWith(tempMp3Suffix);
  }

  /// 產生同目錄下的安全暫存檔路徑（`<stem>.tmp.mp3`）。
  static String buildTempMp3Path(String targetPath) {
    final dir = p.dirname(targetPath);
    final stem = p.basenameWithoutExtension(targetPath);
    return p.join(dir, '$stem$tempMp3Suffix');
  }

  /// 根據輸出目錄與原始檔名產生另存目標路徑。
  static String buildOutputPathInDir(String sourcePath, String outputDir) {
    final name = p.basename(sourcePath);
    return p.join(outputDir, name);
  }

  /// 產生與合併輸出 MP3 同名但副檔名為 `.txt` 的時間紀錄檔路徑。
  static String buildChapterTxtPath(String mergedMp3Path) {
    final dir = p.dirname(mergedMp3Path);
    final stem = p.basenameWithoutExtension(mergedMp3Path);
    return p.join(dir, '$stem.txt');
  }

  /// 將 FFmpeg concat demuxer `list.txt` 中的檔案路徑進行跳脫：
  /// 將單引號 `'` 跳脫為 `'\''`，供 `file '<escaped>'` 使用。
  static String escapeForConcatList(String filePath) {
    final normalized = p.normalize(filePath);
    return normalized.replaceAll("'", r"'\''");
  }

  /// 確認暫存檔存在且大小大於 0 後，以原子方式替換目標檔案。
  ///
  /// 在 POSIX 系統直接使用 `rename` 原子覆蓋；在 Windows 若目標已存在導致
  /// `rename` 失敗，則先安全備份原檔再替換並清理備份，避免原檔損毀。
  static Future<void> atomicReplaceFile({
    required String tempPath,
    required String targetPath,
  }) async {
    final tempFile = File(tempPath);
    if (!await tempFile.exists()) {
      throw FileSystemException('暫存輸出檔不存在，取消覆蓋原檔', tempPath);
    }

    final tempSize = await tempFile.length();
    if (tempSize <= 0) {
      await safeDelete(tempPath);
      throw FileSystemException('暫存輸出檔大小為 0，取消覆蓋原檔', tempPath);
    }

    try {
      await tempFile.rename(targetPath);
      return;
    } on FileSystemException {
      if (!Platform.isWindows) rethrow;
    }

    // Windows 目標檔案存在時的備援安全替換流程。
    final targetFile = File(targetPath);
    final backupPath = p.join(
      p.dirname(targetPath),
      '${p.basename(targetPath)}.bak',
    );
    final backupFile = File(backupPath);

    if (await backupFile.exists()) {
      await backupFile.delete();
    }

    var movedOriginalToBackup = false;
    try {
      if (await targetFile.exists()) {
        await targetFile.rename(backupPath);
        movedOriginalToBackup = true;
      }
      await tempFile.rename(targetPath);
      if (movedOriginalToBackup && await backupFile.exists()) {
        await backupFile.delete();
      }
    } catch (_) {
      if (movedOriginalToBackup &&
          await backupFile.exists() &&
          !await targetFile.exists()) {
        await backupFile.rename(targetPath);
      }
      rethrow;
    }
  }

  /// 安全刪除檔案（若不存在則忽略）。
  static Future<void> safeDelete(String filePath) async {
    final file = File(filePath);
    if (await file.exists()) {
      try {
        await file.delete();
      } catch (_) {
        // 忽略無法刪除的殘留暫存檔
      }
    }
  }

  /// 使用系統檔案總管開啟指定資料夾（傳遞參數陣列，禁止拼接 Shell 字串）。
  static Future<void> openFolderInExplorer(String dirPath) async {
    final trimmed = dirPath.trim();
    if (trimmed.isEmpty || !await Directory(trimmed).exists()) return;
    if (Platform.isMacOS) {
      await Process.start('open', <String>[trimmed]);
    } else if (Platform.isWindows) {
      await Process.start('explorer', <String>[trimmed]);
    } else {
      await Process.start('xdg-open', <String>[trimmed]);
    }
  }

  /// 安全重新命名檔案（避免同目錄撞名覆蓋其他檔案）；若名稱未變更則直接回傳原路徑。
  static Future<String> safeRenameFile({
    required String sourcePath,
    required String newFileName,
  }) async {
    final dir = p.dirname(sourcePath);
    final sanitized = newFileName.trim();
    if (sanitized.isEmpty) return sourcePath;

    var targetPath = p.join(dir, sanitized);
    if (targetPath == sourcePath) return sourcePath;

    // 僅大小寫變更時（macOS/Windows 不區分大小寫檔案系統），透過暫存檔中轉。
    if (p.canonicalize(sourcePath).toLowerCase() ==
        p.canonicalize(targetPath).toLowerCase()) {
      final tempPath = p.join(
        dir,
        '.rename_${DateTime.now().microsecondsSinceEpoch}_${p.basename(sourcePath)}',
      );
      await File(sourcePath).rename(tempPath);
      await File(tempPath).rename(targetPath);
      return targetPath;
    }

    if (await File(targetPath).exists()) {
      final stem = p.basenameWithoutExtension(sanitized);
      final ext = p.extension(sanitized);
      var counter = 1;
      while (await File(p.join(dir, '$stem ($counter)$ext')).exists()) {
        counter++;
      }
      targetPath = p.join(dir, '$stem ($counter)$ext');
    }

    await File(sourcePath).rename(targetPath);
    return targetPath;
  }

  /// 安全重新命名資料夾（避免同層撞名覆蓋其他目錄）；若名稱未變更則直接回傳原路徑。
  static Future<String> safeRenameDirectory({
    required String sourceDirPath,
    required String newDirName,
  }) async {
    final parentDir = p.dirname(sourceDirPath);
    final sanitized = newDirName.trim();
    if (sanitized.isEmpty ||
        sanitized == '.' ||
        sanitized == '..' ||
        sanitized.contains('/') ||
        sanitized.contains(r'\')) {
      return sourceDirPath;
    }

    var targetPath = p.join(parentDir, sanitized);
    if (targetPath == sourceDirPath) return sourceDirPath;

    if (p.canonicalize(sourceDirPath).toLowerCase() ==
        p.canonicalize(targetPath).toLowerCase()) {
      final tempPath = p.join(
        parentDir,
        '.renamedir_${DateTime.now().microsecondsSinceEpoch}_${p.basename(sourceDirPath)}',
      );
      await Directory(sourceDirPath).rename(tempPath);
      await Directory(tempPath).rename(targetPath);
      return targetPath;
    }

    if (await FileSystemEntity.type(targetPath) !=
        FileSystemEntityType.notFound) {
      var counter = 1;
      while (await FileSystemEntity.type(
            p.join(parentDir, '$sanitized ($counter)'),
          ) !=
          FileSystemEntityType.notFound) {
        counter++;
      }
      targetPath = p.join(parentDir, '$sanitized ($counter)');
    }

    await Directory(sourceDirPath).rename(targetPath);
    return targetPath;
  }

  /// 支援影片抽音訊的常見副檔名（小寫，含前導點）。
  static const Set<String> videoExtensions = <String>{
    '.mp4',
    '.mkv',
    '.mov',
    '.avi',
    '.webm',
    '.flv',
    '.m4v',
    '.wmv',
  };

  /// 判斷路徑是否為支援的影片檔案。
  static bool isVideoFile(String filePath) {
    final ext = p.extension(filePath).toLowerCase();
    return videoExtensions.contains(ext);
  }

  /// 計算另存至指定輸出目錄時的最終路徑（保留原始資料夾結構或扁平放置）。
  ///
  /// - [preserveStructure] 為 `false` 或 [sourceRootDir] 為 null 時，直接輸出為 `<outputDir>/<targetFileName>`。
  /// - [includeRootFolderName] 預設為 `true`，會從使用者選取／拖入的那一層資料夾開始保留結構。
  /// - [transformFolderSegment] 若有提供，會逐層轉換根資料夾與子資料夾名稱（例如亂碼修復或簡轉繁）。
  static String buildPreservedOutputPath({
    required String sourcePath,
    required String outputDir,
    required String targetFileName,
    String? sourceRootDir,
    bool preserveStructure = true,
    bool includeRootFolderName = true,
    String Function(String segment)? transformFolderSegment,
  }) {
    if (!preserveStructure ||
        sourceRootDir == null ||
        sourceRootDir.trim().isEmpty) {
      return p.join(outputDir, targetFileName);
    }

    String fixSegment(String segment) {
      if (transformFolderSegment == null) return segment;
      final fixed = transformFolderSegment(segment).trim();
      if (fixed.isEmpty ||
          fixed == '.' ||
          fixed == '..' ||
          fixed.contains('/') ||
          fixed.contains(r'\')) {
        return segment;
      }
      return fixed;
    }

    final relDir = p.dirname(p.relative(sourcePath, from: sourceRootDir));
    final safeRelDir = (relDir == '.' || relDir.startsWith('..')) ? '' : relDir;

    final segments = <String>[
      outputDir,
      if (includeRootFolderName) fixSegment(p.basename(sourceRootDir)),
      if (safeRelDir.isNotEmpty)
        for (final part in p.split(safeRelDir))
          if (part != '.' && part != '..') fixSegment(part),
      targetFileName,
    ];
    return p.joinAll(segments);
  }

  static Future<List<({String path, String? sourceRootDir})>>
  _collectMediaEntries(
    Iterable<String> inputPaths,
    bool Function(String filePath) matcher,
  ) async {
    final seen = <String>{};
    final result = <({String path, String? sourceRootDir})>[];

    void addIfValid(String filePath, String? rootDir) {
      if (!matcher(filePath)) return;
      final canonical = p.canonicalize(filePath);
      if (seen.add(canonical)) {
        result.add((
          path: p.normalize(filePath),
          sourceRootDir: rootDir != null ? p.normalize(rootDir) : null,
        ));
      }
    }

    for (final rawPath in inputPaths) {
      final type = await FileSystemEntity.type(rawPath);
      if (type == FileSystemEntityType.file) {
        addIfValid(rawPath, null);
      } else if (type == FileSystemEntityType.directory) {
        final dir = Directory(rawPath);
        await for (final entity in dir.list(
          recursive: true,
          followLinks: false,
        )) {
          if (entity is File) {
            addIfValid(entity.path, rawPath);
          }
        }
      }
    }

    return result;
  }

  /// 遞迴展開拖入的檔案與資料夾路徑，回傳去重後的 `.mp3` `(path, sourceRootDir)` 清單。
  static Future<List<({String path, String? sourceRootDir})>> collectMp3Entries(
    Iterable<String> inputPaths,
  ) {
    return _collectMediaEntries(inputPaths, isMp3File);
  }

  /// 遞迴展開拖入的檔案與資料夾路徑，回傳去重後的影片 `(path, sourceRootDir)` 清單。
  static Future<List<({String path, String? sourceRootDir})>>
  collectVideoEntries(Iterable<String> inputPaths) {
    return _collectMediaEntries(inputPaths, isVideoFile);
  }

  /// 遞迴展開拖入的檔案與資料夾路徑，回傳去重後的 `.mp3` 檔案路徑清單。
  static Future<List<String>> collectMp3Files(
    Iterable<String> inputPaths,
  ) async {
    final entries = await collectMp3Entries(inputPaths);
    return entries.map((e) => e.path).toList();
  }
}
