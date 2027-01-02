import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:charset/charset.dart' show eucJp, shiftJis;
import 'package:chinese_codec/chinese_codec.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mp3_toolbox/app/theme.dart';
import 'package:mp3_toolbox/core/models/app_settings.dart';
import 'package:mp3_toolbox/core/models/audio_file_item.dart';
import 'package:mp3_toolbox/core/models/task_session.dart';
import 'package:mp3_toolbox/core/services/audio_preview_service.dart';
import 'package:mp3_toolbox/core/services/audio_tools_service.dart';
import 'package:mp3_toolbox/core/services/binary_locator.dart';
import 'package:mp3_toolbox/core/services/ffmpeg_service.dart';
import 'package:mp3_toolbox/core/services/log_service.dart';
import 'package:mp3_toolbox/core/services/session_service.dart';
import 'package:mp3_toolbox/core/services/single_instance_service.dart';
import 'package:mp3_toolbox/core/services/task_engine.dart';
import 'package:mp3_toolbox/core/utils/natural_sort.dart';
import 'package:mp3_toolbox/core/utils/path_utils.dart';
import 'package:mp3_toolbox/core/utils/text_encoding_fixer.dart';
import 'package:mp3_toolbox/core/utils/time_formatter.dart';
import 'package:mp3_toolbox/features/queue/list_filter_toolbar.dart';
import 'package:path/path.dart' as p;

void main() {
  group('NaturalSort', () {
    test('sorts 2.mp3 before 10.mp3', () {
      final names = <String>['10.mp3', '2.mp3', '1.mp3', '20.mp3', '3.mp3'];
      names.sort(NaturalSort.compare);
      expect(names, <String>['1.mp3', '2.mp3', '3.mp3', '10.mp3', '20.mp3']);
    });
  });

  group('TimeFormatter & Chapter Timeline', () {
    test('accumulates integer milliseconds without rounding drift', () {
      final timeline = FfmpegService.buildChapterTimeline(const [
        (title: '01_開場', durationMs: 1400),
        (title: '02_主題分享', durationMs: 1400),
        (title: '03_結尾', durationMs: 1400),
      ]);

      expect(timeline.totalDurationMs, 4200);
      expect(timeline.lines, <String>[
        '00:00:00 01_開場',
        '00:00:01 02_主題分享',
        '00:00:02 03_結尾',
      ]);
      expect(TimeFormatter.formatDurationMs(222000), '00:03:42');
    });
  });

  group('FFmpeg command & concat rules', () {
    test('normalize args preserve ID3 metadata and album cover stream', () {
      final args = FfmpegService.buildNormalizeArgs(
        inputPath: '/music/test.mp3',
        outputPath: '/music/test.tmp.mp3',
        loudnormFilter: 'loudnorm=I=-16.0:TP=-1.5:LRA=11.0',
        overrideTags: const <String, String>{'title': '測試歌曲'},
      );

      expect(args, containsAllInOrder(<String>['-map_metadata', '0']));
      expect(args, containsAllInOrder(<String>['-map', '0:a:0']));
      expect(args, containsAllInOrder(<String>['-map', '0:v?']));
      expect(args, containsAllInOrder(<String>['-c:v', 'copy']));
      expect(args, containsAllInOrder(<String>['-metadata', 'title=測試歌曲']));
    });

    test('concat list escapes single quotes and encodes UTF-8 without BOM', () {
      final content = FfmpegService.buildConcatListContent(<String>[
        "/music/It's a Test.mp3",
        '/music/02_主題.mp3',
      ]);

      expect(content, contains(r"file '/music/It'\''s a Test.mp3'"));
      expect(content, contains("file '/music/02_主題.mp3'"));

      final bytes = utf8.encode(content);
      expect(
        bytes.length >= 3 &&
            bytes[0] == 0xEF &&
            bytes[1] == 0xBB &&
            bytes[2] == 0xBF,
        isFalse,
      );
    });

    test('Windows low-priority wrapper includes empty title argument ""', () {
      final win = BinaryLocator.wrapLowPriorityCommand(
        'ffmpeg.exe',
        const <String>['-version'],
        isWindowsOverride: true,
      );

      expect(win.executable, 'cmd');
      expect(win.arguments, <String>[
        '/c',
        'start',
        '""',
        '/B',
        '/WAIT',
        '/BELOWNORMAL',
        'ffmpeg.exe',
        '-version',
      ]);

      final posix = BinaryLocator.wrapLowPriorityCommand(
        'ffmpeg',
        const <String>['-version'],
        isWindowsOverride: false,
      );
      expect(posix.executable, 'nice');
      expect(posix.arguments, <String>['-n', '10', 'ffmpeg', '-version']);
    });

    test('parses English and Traditional Chinese apt-cache policy output', () {
      final en = BinaryLocator.parseAptPolicy('''
ffmpeg:
  Installed: 7:6.1.1-3ubuntu5
  Candidate: 7:6.1.1-3ubuntu6
''');
      expect(en.installed, '7:6.1.1-3ubuntu5');
      expect(en.candidate, '7:6.1.1-3ubuntu6');

      final zh = BinaryLocator.parseAptPolicy('''
ffmpeg:
  已安裝：7:6.1.1-3ubuntu5
  候選：7:6.1.1-3ubuntu5
''');
      expect(zh.installed, '7:6.1.1-3ubuntu5');
      expect(zh.candidate, '7:6.1.1-3ubuntu5');
    });
  });

  group('TextEncodingFixer & Japanese/S2T', () {
    test('detects and repairs Big5/GBK mojibake misread as Latin-1', () {
      final gbkMojibake = latin1.decode(gbk.encode('音乐专辑测试'));
      final gbkRes = TextEncodingFixer.analyzeText(
        gbkMojibake,
        convertS2T: true,
      );
      expect(gbkRes.encodingRepaired, isTrue);
      expect(gbkRes.detectedEncoding, 'GBK');
      expect(gbkRes.hasSimplified, isTrue);
      expect(gbkRes.simplifiedConverted, isTrue);
      expect(gbkRes.fixed, '音樂專輯測試');

      final big5Mojibake = latin1.decode(big5.encode('音樂專輯測試'));
      final big5Res = TextEncodingFixer.analyzeText(
        big5Mojibake,
        convertS2T: true,
      );
      expect(big5Res.encodingRepaired, isTrue);
      expect(big5Res.detectedEncoding, 'Big5');
      expect(big5Res.hasSimplified, isFalse);
      expect(big5Res.fixed, '音樂專輯測試');
    });

    test('repairs Shift_JIS Latin-1, CP1252, and EUC-JP mojibake', () {
      final sjisBytes = shiftJis.encode('こんにちは世界');
      final sjisLatin1 = latin1.decode(sjisBytes);
      final sjisRes = TextEncodingFixer.analyzeText(
        sjisLatin1,
        convertS2T: true,
      );
      expect(sjisRes.encodingRepaired, isTrue);
      expect(sjisRes.detectedEncoding, 'Shift_JIS');
      expect(sjisRes.isJapanese, isTrue);
      expect(sjisRes.fixed, 'こんにちは世界');

      // Windows-1252 映射 0x82 -> U+201A (‚)
      final cp1252Mojibake = sjisBytes
          .map((b) => b == 0x82 ? '\u201A' : String.fromCharCode(b))
          .join();
      final cpRes = TextEncodingFixer.analyzeText(
        cp1252Mojibake,
        convertS2T: true,
      );
      expect(cpRes.encodingRepaired, isTrue);
      expect(cpRes.isJapanese, isTrue);
      expect(cpRes.fixed, 'こんにちは世界');

      final eucBytes = eucJp.encode('ありがとう世界');
      final eucLatin1 = latin1.decode(eucBytes);
      final eucRes = TextEncodingFixer.analyzeText(eucLatin1, convertS2T: true);
      expect(eucRes.encodingRepaired, isTrue);
      expect(eucRes.detectedEncoding, 'EUC-JP');
      expect(eucRes.isJapanese, isTrue);
      expect(eucRes.fixed, 'ありがとう世界');
    });

    test('repairs Shift_JIS double-mojibake mis-saved as Big5 or GBK', () {
      final sjisBytes = shiftJis.encode('こんにちは世界');
      final asGbk = gbk.decode(sjisBytes);
      final res = TextEncodingFixer.analyzeText(asGbk, convertS2T: true);
      expect(res.encodingRepaired, isTrue);
      expect(res.isJapanese, isTrue);
      expect(res.fixed, 'こんにちは世界');
    });

    test('skips S2T conversion for Japanese UTF-8 text containing kanji', () {
      final res = TextEncodingFixer.analyzeText('君の声が聞こえる', convertS2T: true);
      expect(res.encodingRepaired, isFalse);
      expect(res.isJapanese, isTrue);
      expect(res.hasSimplified, isFalse);
      expect(res.changed, isFalse);
      expect(res.fixed, '君の声が聞こえる');
    });

    test('does not false-positive on valid Traditional Taiwanese titles', () {
      final res = TextEncodingFixer.analyzeText('台灣皇后白雲裡面', convertS2T: true);
      expect(res.encodingRepaired, isFalse);
      expect(res.hasSimplified, isFalse);
      expect(res.changed, isFalse);
      expect(res.fixed, '台灣皇后白雲裡面');
    });

    test('respects convertS2T flag for Simplified UTF-8 text', () {
      final off = TextEncodingFixer.analyzeText(
        '我的音乐标签.mp3',
        convertS2T: false,
      );
      expect(off.hasSimplified, isTrue);
      expect(off.changed, isFalse);

      final on = TextEncodingFixer.analyzeText('我的音乐标签.mp3', convertS2T: true);
      expect(on.simplifiedConverted, isTrue);
      expect(on.fixed, '我的音樂標籤.mp3');
    });
  });

  group('Settings & Themes', () {
    test('provides 15 distinct themes (8 dark / 7 light) and persists new AppSettings fields', () async {
      expect(kStudioThemes.length, 15);
      expect(kStudioThemes.map((t) => t.id).toSet().length, 15);
      expect(kStudioThemes.where((t) => !t.isLight).length, 8);
      expect(kStudioThemes.where((t) => t.isLight).length, 7);

      final tempDir = await Directory.systemTemp.createTemp('sc_settings_');
      try {
        final service = SettingsService(baseDirectory: tempDir);
        const input = AppSettings(
          themeId: 'nord_frost',
          uiFontSize: 15.0,
          customFfmpegDir: '/opt/ffmpeg/bin',
          autoConvertS2T: true,
          applyTextFixInTools: true,
          preserveFolderStructure: false,
          minimizeToTrayOnClose: true,
        );
        await service.save(input);
        final loaded = await service.load();
        expect(loaded.themeId, 'nord_frost');
        expect(loaded.uiFontSize, 15.0);
        expect(loaded.customFfmpegDir, '/opt/ffmpeg/bin');
        expect(loaded.autoConvertS2T, isTrue);
        expect(loaded.applyTextFixInTools, isTrue);
        expect(loaded.preserveFolderStructure, isFalse);
        expect(loaded.minimizeToTrayOnClose, isTrue);
        expect(loaded.encodingStatusLabel, '編碼修正：亂碼修復＋簡轉繁');
      } finally {
        await tempDir.delete(recursive: true);
      }
    });
  });

  group('PathUtils folder structure & safeRenameFile', () {
    test(
      'preserves nested folder structure including root layer by default',
      () {
        final defaultRoot = PathUtils.buildPreservedOutputPath(
          sourcePath: '/music/Podcasts/EP1/01.mp3',
          outputDir: '/out',
          targetFileName: '01.mp3',
          sourceRootDir: '/music/Podcasts',
          preserveStructure: true,
        );
        expect(defaultRoot, p.join('/out', 'Podcasts', 'EP1', '01.mp3'));

        final withoutRoot = PathUtils.buildPreservedOutputPath(
          sourcePath: '/music/Podcasts/EP1/01.mp3',
          outputDir: '/out',
          targetFileName: '01.mp3',
          sourceRootDir: '/music/Podcasts',
          preserveStructure: true,
          includeRootFolderName: false,
        );
        expect(withoutRoot, p.join('/out', 'EP1', '01.mp3'));

        final multi = PathUtils.buildPreservedOutputPath(
          sourcePath: '/music/FolderA/EP1/01.mp3',
          outputDir: '/out',
          targetFileName: '01.mp3',
          sourceRootDir: '/music/FolderA',
          preserveStructure: true,
          includeRootFolderName: true,
        );
        expect(multi, p.join('/out', 'FolderA', 'EP1', '01.mp3'));

        final flat = PathUtils.buildPreservedOutputPath(
          sourcePath: '/music/Podcasts/EP1/01.mp3',
          outputDir: '/out',
          targetFileName: '01.mp3',
          sourceRootDir: '/music/Podcasts',
          preserveStructure: false,
        );
        expect(flat, p.join('/out', '01.mp3'));
      },
    );

    test('avoids overwriting existing file on rename collision', () async {
      final tempDir = await Directory.systemTemp.createTemp('sc_rename_');
      try {
        final a = File(p.join(tempDir.path, 'a.mp3'));
        final b = File(p.join(tempDir.path, 'b.mp3'));
        await a.writeAsString('A');
        await b.writeAsString('B');

        final renamed = await PathUtils.safeRenameFile(
          sourcePath: a.path,
          newFileName: 'b.mp3',
        );
        expect(p.basename(renamed), 'b (1).mp3');
        expect(await b.readAsString(), 'B');
        expect(await File(renamed).readAsString(), 'A');
      } finally {
        await tempDir.delete(recursive: true);
      }
    });
  });

  group('SingleInstanceService', () {
    test('blocks second instance and triggers wakeup on first', () async {
      final tempDir = await Directory.systemTemp.createTemp('sc_single_');
      final activated = Completer<void>();
      final first = SingleInstanceService(lockDirectory: tempDir);
      final second = SingleInstanceService(lockDirectory: tempDir);
      try {
        final ok1 = await first.acquireOrNotifyExisting(
          onActivateRequested: () {
            if (!activated.isCompleted) activated.complete();
          },
        );
        expect(ok1, isTrue);

        final ok2 = await second.acquireOrNotifyExisting();
        expect(ok2, isFalse);

        await activated.future.timeout(const Duration(seconds: 2));
      } finally {
        await second.dispose();
        await first.dispose();
        await tempDir.delete(recursive: true);
      }
    });
  });

  group('SessionService crash recovery & atomic replace', () {
    test('cleans leftover .tmp.mp3 and resets processing to pending', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'mp3_toolbox_test_',
      );
      try {
        final audioPath = p.join(tempDir.path, 'song.mp3');
        final tmpAudioPath = PathUtils.buildTempMp3Path(audioPath);
        await File(audioPath).writeAsBytes(const <int>[1, 2, 3]);
        await File(tmpAudioPath).writeAsBytes(const <int>[4, 5, 6]);

        final sessionService = SessionService(baseDirectory: tempDir);
        final now = DateTime.now();
        final session = TaskSession(
          id: 'test_session',
          toolType: ToolType.normalize,
          status: SessionStatus.running,
          createdAt: now,
          updatedAt: now,
          items: <TaskItem>[
            TaskItem(
              id: 'item_1',
              sourcePath: audioPath,
              outputPath: audioPath,
              tempPath: tmpAudioPath,
              status: TaskStatus.processing,
            ),
          ],
        );

        await sessionService.save(session);
        final recovered = await sessionService.recoverUnfinishedSession();

        expect(recovered, isNotNull);
        expect(recovered!.items.single.status, TaskStatus.pending);
        expect(await File(tmpAudioPath).exists(), isFalse);
        expect(await File(audioPath).exists(), isTrue);
      } finally {
        await tempDir.delete(recursive: true);
      }
    });
  });

  group('TaskEngine cancellation', () {
    test('marks active and remaining pending items as cancelled', () async {
      final tempDir = await Directory.systemTemp.createTemp('sc_engine_');
      try {
        final sessionService = SessionService(baseDirectory: tempDir);
        final logService = LogService();
        final engine = TaskEngine(
          sessionService: sessionService,
          logService: logService,
          maxConcurrent: 1,
        );
        final now = DateTime.now();
        final session = TaskSession(
          id: 'cancel_test',
          toolType: ToolType.normalize,
          status: SessionStatus.running,
          createdAt: now,
          updatedAt: now,
          items: <TaskItem>[
            TaskItem(
              id: 'item_1',
              sourcePath: p.join(tempDir.path, '1.mp3'),
              outputPath: p.join(tempDir.path, 'out_1.mp3'),
            ),
            TaskItem(
              id: 'item_2',
              sourcePath: p.join(tempDir.path, '2.mp3'),
              outputPath: p.join(tempDir.path, 'out_2.mp3'),
            ),
          ],
        );

        final result = await engine.runSession(
          session: session,
          executor: (item, isCancelled, registerProcess) async {
            engine.cancel();
          },
        );

        expect(result.status, SessionStatus.cancelled);
        expect(
          result.items.every((item) => item.status == TaskStatus.cancelled),
          isTrue,
        );
      } finally {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'cleans leftover .tmp.mp3 and .bak safely after resumed task completes',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('sc_cleanup_');
        try {
          final target = File(p.join(tempDir.path, 'track.mp3'));
          final tmpFile = File(PathUtils.buildTempMp3Path(target.path));
          final bakFile = File('${target.path}.bak');
          await target.writeAsBytes(const <int>[1, 2, 3, 4]);
          await tmpFile.writeAsBytes(const <int>[9, 9]);
          await bakFile.writeAsBytes(const <int>[5, 6]);

          final missingTarget = p.join(tempDir.path, 'missing.mp3');
          final orphanBak = File('$missingTarget.bak');
          await orphanBak.writeAsBytes(const <int>[7, 8]);

          final sessionService = SessionService(baseDirectory: tempDir);
          final engine = TaskEngine(
            sessionService: sessionService,
            logService: LogService(),
            maxConcurrent: 1,
          );
          final now = DateTime.now();
          final session = TaskSession(
            id: 'resume_ok',
            toolType: ToolType.normalize,
            status: SessionStatus.running,
            createdAt: now,
            updatedAt: now,
            items: <TaskItem>[
              TaskItem(
                id: 'ok_1',
                sourcePath: target.path,
                outputPath: target.path,
                tempPath: tmpFile.path,
              ),
              TaskItem(
                id: 'ok_2',
                sourcePath: missingTarget,
                outputPath: missingTarget,
              ),
            ],
          );

          final result = await engine.runSession(
            session: session,
            executor: (item, isCancelled, registerProcess) async {},
          );

          expect(result.status, SessionStatus.completed);
          expect(await tmpFile.exists(), isFalse);
          expect(await bakFile.exists(), isFalse);
          // 目標檔不存在時，絕不可誤刪唯一備份檔。
          expect(await orphanBak.exists(), isTrue);
        } finally {
          await tempDir.delete(recursive: true);
        }
      },
    );
  });

  group('Folder-name fixing & Phase 2 helpers', () {
    test(
      'transforms root and nested folder segments and persists fixFolderNames',
      () async {
        final out = PathUtils.buildPreservedOutputPath(
          sourcePath: '/music/音乐合集/专辑一/01.mp3',
          outputDir: '/out',
          targetFileName: '01.mp3',
          sourceRootDir: '/music/音乐合集',
          preserveStructure: true,
          transformFolderSegment: (seg) =>
              TextEncodingFixer.analyzeText(seg, convertS2T: true).fixed,
        );
        expect(out, p.join('/out', '音樂合集', '專輯一', '01.mp3'));

        final tempDir = await Directory.systemTemp.createTemp('sc_folder_');
        try {
          final service = SettingsService(baseDirectory: tempDir);
          await service.save(
            const AppSettings(fixFolderNames: true, autoConvertS2T: true),
          );
          final loaded = await service.load();
          expect(loaded.fixFolderNames, isTrue);
          expect(loaded.encodingStatusLabel, contains('含資料夾名稱'));

          final dirA = Directory(p.join(tempDir.path, 'orig'));
          final dirB = Directory(p.join(tempDir.path, 'target'));
          await dirA.create();
          await dirB.create();
          final renamed = await PathUtils.safeRenameDirectory(
            sourceDirPath: dirA.path,
            newDirName: 'target',
          );
          expect(p.basename(renamed), 'target (1)');
        } finally {
          await tempDir.delete(recursive: true);
        }
      },
    );

    test(
      'builds chapter timeline with silence gaps and validates Phase 2 args',
      () {
        final timeline = FfmpegService.buildChapterTimeline(const [
          (title: '01_A', durationMs: 10000),
          (title: '02_B', durationMs: 5000),
          (title: '03_C', durationMs: 4000),
        ], gapMs: 2000);
        // 總長 = 10s + 2s + 5s + 2s + 4s = 23s（最後一首後不加空白）
        expect(timeline.totalDurationMs, 23000);
        expect(timeline.lines, <String>[
          '00:00:00 01_A',
          '00:00:12 02_B',
          '00:00:19 03_C',
        ]);

        expect(PathUtils.isVideoFile('/v/movie.mp4'), isTrue);
        expect(PathUtils.isVideoFile('/v/clip.MKV'), isTrue);
        expect(PathUtils.isVideoFile('/v/song.mp3'), isFalse);

        final extractArgs = FfmpegService.buildExtractAudioArgs(
          inputPath: '/v/movie.mp4',
          outputPath: '/out/movie.tmp.mp3',
          bitrateKbps: 256,
        );
        expect(extractArgs, contains('-vn'));
        expect(extractArgs, containsAllInOrder(<String>['-b:a', '256k']));

        final silenceArgs = FfmpegService.buildSilenceArgs(
          outputPath: '/tmp/silence.mp3',
          durationMs: 1500,
        );
        expect(silenceArgs, contains('anullsrc=r=44100:cl=stereo'));
        expect(silenceArgs, containsAllInOrder(<String>['-t', '1.500']));

        expect(DenoisePreset.lightNoise.audioFilter, contains('afftdn'));
        expect(DenoisePreset.vocalEnhance.audioFilter, contains('acompressor'));
      },
    );
  });

  group('Wave 1 preview, filter/sort, and remembered prefs', () {
    test('builds ffplay and OS fallback commands without shell string', () {
      final ffplayArgs = AudioPreviewService.buildFfplayArgs('/m/a b.mp3');
      expect(ffplayArgs, <String>[
        '-nodisp',
        '-autoexit',
        '-loglevel',
        'quiet',
        '/m/a b.mp3',
      ]);

      final mac = AudioPreviewService.buildSystemOpenCommand(
        '/m/a.mp3',
        isMacOSOverride: true,
        isWindowsOverride: false,
      );
      expect(mac.executable, 'open');
      expect(mac.arguments, <String>['/m/a.mp3']);

      final win = AudioPreviewService.buildSystemOpenCommand(
        r'C:\m\a.mp3',
        isMacOSOverride: false,
        isWindowsOverride: true,
      );
      expect(win.executable, 'cmd');
      expect(win.arguments, <String>['/c', 'start', '""', r'C:\m\a.mp3']);

      final linux = AudioPreviewService.buildSystemOpenCommand(
        '/m/a.mp3',
        isMacOSOverride: false,
        isWindowsOverride: false,
      );
      expect(linux.executable, 'xdg-open');
    });

    test('filters by query/tag and sorts by name, size, duration, status', () {
      final now = DateTime(2026);
      final items = <AudioFileItem>[
        AudioFileItem(
          id: '1',
          path: '/m/10.mp3',
          fileName: '10.mp3',
          sizeBytes: 300,
          modifiedAt: now,
          durationMs: 5000,
          tags: const {'artist': 'Alpha'},
        ),
        AudioFileItem(
          id: '2',
          path: '/m/2.mp3',
          fileName: '2.mp3',
          sizeBytes: 100,
          modifiedAt: now,
          durationMs: 9000,
          tags: const {'artist': 'Beta'},
        ),
      ];

      expect(
        filterAndSortItems(
          items: items,
          query: 'beta',
          sortField: ListSortField.original,
          ascending: true,
        ).map((e) => e.id),
        <String>['2'],
      );
      expect(
        filterAndSortItems(
          items: items,
          query: '',
          sortField: ListSortField.name,
          ascending: true,
        ).map((e) => e.fileName),
        <String>['2.mp3', '10.mp3'],
      );
      expect(
        filterAndSortItems(
          items: items,
          query: '',
          sortField: ListSortField.size,
          ascending: false,
        ).map((e) => e.id),
        <String>['1', '2'],
      );
      expect(
        filterAndSortItems(
          items: items,
          query: '',
          sortField: ListSortField.duration,
          ascending: true,
        ).map((e) => e.id),
        <String>['1', '2'],
      );
      expect(
        filterAndSortItems(
          items: items,
          query: '',
          sortField: ListSortField.status,
          ascending: true,
          statuses: const {'1': TaskStatus.completed, '2': TaskStatus.failed},
        ).map((e) => e.id),
        <String>['2', '1'],
      );
    });

    test('persists remembered tool parameters in AppSettings', () async {
      final tempDir = await Directory.systemTemp.createTemp('sc_prefs_');
      try {
        final service = SettingsService(baseDirectory: tempDir);
        await service.save(
          const AppSettings(
            lastTargetLufs: -14.0,
            lastNormalizeOverwrite: false,
            lastNormalizeOutputDir: '/out/norm',
            lastMergeGapSeconds: 1.5,
            lastMergeNormalizeBefore: true,
            lastExtractBitrateKbps: 256,
            lastExtractSaveBeside: false,
            lastExtractOutputDir: '/out/ext',
            lastDenoisePreset: 'vocalEnhance',
            lastDenoiseOverwrite: false,
            lastDenoiseOutputDir: '/out/denoise',
          ),
        );
        final loaded = await service.load();
        expect(loaded.lastTargetLufs, -14.0);
        expect(loaded.lastNormalizeOverwrite, isFalse);
        expect(loaded.lastNormalizeOutputDir, '/out/norm');
        expect(loaded.lastMergeGapSeconds, 1.5);
        expect(loaded.lastMergeNormalizeBefore, isTrue);
        expect(loaded.lastExtractBitrateKbps, 256);
        expect(loaded.lastExtractSaveBeside, isFalse);
        expect(loaded.lastExtractOutputDir, '/out/ext');
        expect(loaded.lastDenoisePreset, 'vocalEnhance');
        expect(loaded.lastDenoiseOverwrite, isFalse);
        expect(loaded.lastDenoiseOutputDir, '/out/denoise');
      } finally {
        await tempDir.delete(recursive: true);
      }
    });
  });

  group('Wave 2 & Wave 3 AudioToolsService helpers', () {
    test('parses track/title from filename and builds ID3 cover args', () {
      final p1 = AudioToolsService.parseTrackAndTitleFromFilename(
        '01 - Opening Track.mp3',
      );
      expect(p1.trackNumber, 1);
      expect(p1.title, 'Opening Track');

      final p2 = AudioToolsService.parseTrackAndTitleFromFilename(
        '02_主題分享.mp3',
      );
      expect(p2.trackNumber, 2);
      expect(p2.title, '主題分享');

      final p3 = AudioToolsService.parseTrackAndTitleFromFilename('無編號歌曲.mp3');
      expect(p3.trackNumber, isNull);
      expect(p3.title, '無編號歌曲');

      final args = AudioToolsService.buildId3EditArgs(
        inputPath: '/m/a.mp3',
        outputPath: '/out/a.tmp.mp3',
        tags: const {'artist': 'Sonic', 'album': 'Test'},
        coverImagePath: '/img/cover.jpg',
      );
      expect(args, containsAllInOrder(<String>['-i', '/img/cover.jpg']));
      expect(args, containsAllInOrder(<String>['-map', '1:v:0']));
      expect(
        args,
        containsAllInOrder(<String>['-disposition:v:0', 'attached_pic']),
      );
      expect(args, containsAllInOrder(<String>['-metadata', 'artist=Sonic']));
    });

    test(
      'builds convert, trim, silence split, and edit/speed args accurately',
      () {
        final conv = AudioToolsService.buildConvertFormatArgs(
          inputPath: '/m/a.mp3',
          outputPath: '/out/a.tmp.mp3',
          bitrateKbps: 128,
          sampleRateHz: 48000,
          channels: 1,
        );
        expect(conv, containsAllInOrder(<String>['-ar', '48000']));
        expect(conv, containsAllInOrder(<String>['-ac', '1']));
        expect(conv, containsAllInOrder(<String>['-b:a', '128k']));

        final trimFilter = AudioToolsService.buildTrimSilenceFilter(
          thresholdDb: -40,
          minDurationSec: 0.5,
        );
        expect(trimFilter, contains('start_threshold=-40.0dB'));
        expect(trimFilter, contains('areverse'));

        final segments = AudioToolsService.parseSilenceSegments(
          stderr: '''
[silencedetect @ 0x1] silence_start: 5.0
[silencedetect @ 0x1] silence_end: 7.0 | silence_duration: 2.0
[silencedetect @ 0x1] silence_start: 14.0
[silencedetect @ 0x1] silence_end: 16.0 | silence_duration: 2.0
''',
          totalDurationMs: 22000,
        );
        expect(segments.length, 3);
        expect((segments[0].startMs, segments[0].endMs), (0, 5000));
        expect((segments[1].startMs, segments[1].endMs), (7000, 14000));
        expect((segments[2].startMs, segments[2].endMs), (16000, 22000));

        expect(AudioToolsService.parseTimeToSeconds('01:02:03'), 3723.0);
        expect(AudioToolsService.parseTimeToSeconds('02:30'), 150.0);
        expect(AudioToolsService.parseTimeToSeconds('12.5'), 12.5);
        expect(AudioToolsService.buildAtempoFilter(1.5), 'atempo=1.500');
        expect(
          AudioToolsService.buildAtempoFilter(3.0),
          'atempo=2.0,atempo=1.500',
        );

        final lossless = AudioToolsService.buildEditTrimFadeArgs(
          inputPath: '/m/a.mp3',
          outputPath: '/out/a.tmp.mp3',
          startSec: 10,
          endSec: 40,
        );
        expect(lossless, containsAllInOrder(<String>['-c:a', 'copy']));

        final edited = AudioToolsService.buildEditTrimFadeArgs(
          inputPath: '/m/a.mp3',
          outputPath: '/out/a.tmp.mp3',
          startSec: 0,
          endSec: 20,
          fadeInSec: 2,
          fadeOutSec: 3,
          speed: 1.25,
        );
        expect(edited, contains('-af'));
        expect(edited.join(' '), contains('afade=t=in:st=0:d=2.00'));
        expect(edited.join(' '), contains('afade=t=out:st=17.00:d=3.00'));
        expect(edited.join(' '), contains('atempo=1.250'));
      },
    );

    test('exports TXT and escaped CSV health check reports', () {
      const results = <HealthCheckResult>[
        HealthCheckResult(
          filePath: '/m/ok.mp3',
          isHealthy: true,
          issues: <String>[],
          durationMs: 12000,
          sizeBytes: 2048,
        ),
        HealthCheckResult(
          filePath: '/m/"bad",file.mp3',
          isHealthy: false,
          issues: <String>['解碼錯誤'],
          sizeBytes: 0,
        ),
      ];
      final txt = AudioToolsService.buildHealthReportTxt(results);
      expect(txt, contains('正常：1｜異常：1'));
      final csv = AudioToolsService.buildHealthReportCsv(results);
      expect(csv, contains('"/m/""bad"",file.mp3"'));
    });

    test(
      'persists Wave 2/3 tool settings, clear flags, and session options',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('sc_w23_prefs_');
        try {
          final service = SettingsService(baseDirectory: tempDir);
          const initial = AppSettings(
            lastId3Overwrite: true,
            lastId3OutputDir: '/out/id3',
            lastConvertBitrateKbps: 320,
            lastConvertSampleRateHz: 48000,
            lastConvertChannels: 1,
            lastConvertOverwrite: true,
            lastConvertOutputDir: '/out/convert',
            lastTrimThresholdDb: -35.0,
            lastTrimMinDurationSec: 1.0,
            lastTrimOverwrite: true,
            lastTrimOutputDir: '/out/trim',
            lastSplitThresholdDb: -45.0,
            lastSplitMinSilenceSec: 2.0,
            lastSplitOutputDir: '/out/split',
            lastEditFadeInSec: 2.0,
            lastEditFadeOutSec: 3.0,
            lastEditSpeed: 1.5,
            lastEditOverwrite: true,
            lastEditOutputDir: '/out/edit',
          );
          await service.save(initial);
          final loaded = await service.load();
          expect(loaded.lastId3Overwrite, isTrue);
          expect(loaded.lastId3OutputDir, '/out/id3');
          expect(loaded.lastConvertBitrateKbps, 320);
          expect(loaded.lastConvertSampleRateHz, 48000);
          expect(loaded.lastConvertChannels, 1);
          expect(loaded.lastConvertOverwrite, isTrue);
          expect(loaded.lastConvertOutputDir, '/out/convert');
          expect(loaded.lastTrimThresholdDb, -35.0);
          expect(loaded.lastTrimMinDurationSec, 1.0);
          expect(loaded.lastTrimOverwrite, isTrue);
          expect(loaded.lastTrimOutputDir, '/out/trim');
          expect(loaded.lastSplitThresholdDb, -45.0);
          expect(loaded.lastSplitMinSilenceSec, 2.0);
          expect(loaded.lastSplitOutputDir, '/out/split');
          expect(loaded.lastEditFadeInSec, 2.0);
          expect(loaded.lastEditFadeOutSec, 3.0);
          expect(loaded.lastEditSpeed, 1.5);
          expect(loaded.lastEditOverwrite, isTrue);
          expect(loaded.lastEditOutputDir, '/out/edit');

          final cleared = loaded.copyWith(
            clearLastConvertSampleRate: true,
            clearLastConvertChannels: true,
          );
          expect(cleared.lastConvertSampleRateHz, isNull);
          expect(cleared.lastConvertChannels, isNull);

          final sessionService = SessionService(baseDirectory: tempDir);
          final now = DateTime.now();
          await sessionService.save(
            TaskSession(
              id: 'w3_resume',
              toolType: ToolType.convertFormat,
              status: SessionStatus.running,
              createdAt: now,
              updatedAt: now,
              items: const <TaskItem>[
                TaskItem(
                  id: 't1',
                  sourcePath: '/in/song.mp3',
                  outputPath: '/out/convert/song.mp3',
                  status: TaskStatus.processing,
                ),
              ],
              options: const <String, dynamic>{
                'bitrateKbps': 320,
                'sampleRateHz': 48000,
                'channels': 2,
                'overwriteOriginal': false,
                'outputDir': '/out/convert',
              },
            ),
          );
          final recovered = await sessionService.recoverUnfinishedSession();
          expect(recovered?.toolType, ToolType.convertFormat);
          expect(recovered?.options['bitrateKbps'], 320);
          expect(recovered?.options['sampleRateHz'], 48000);
          expect(recovered?.options['outputDir'], '/out/convert');
        } finally {
          await tempDir.delete(recursive: true);
        }
      },
    );

    test(
      'supports 4 surface styles, distinct decorations, and persists choice',
      () async {
        expect(StudioSurfaceStyle.values.length, 4);
        expect(
          resolveStudioSurfaceStyle('unknown_style'),
          StudioSurfaceStyle.standard,
        );
        expect(resolveStudioSurfaceStyle('glass'), StudioSurfaceStyle.glass);
        expect(
          resolveStudioSurfaceStyle('neumorphism'),
          StudioSurfaceStyle.neumorphism,
        );
        expect(resolveStudioSurfaceStyle('clay'), StudioSurfaceStyle.clay);

        final dark = resolveStudioTheme('dark_studio');
        expect(StudioSurfaceStyle.standard.blurSigma, 0);
        expect(StudioSurfaceStyle.glass.blurSigma, greaterThan(0));
        expect(
          StudioSurfaceStyle.standard.panelDecoration(dark).boxShadow,
          isNull,
        );
        expect(
          StudioSurfaceStyle.neumorphism
              .panelDecoration(dark)
              .boxShadow
              ?.length,
          2,
        );
        expect(
          StudioSurfaceStyle.clay.panelDecoration(dark).gradient,
          isNotNull,
        );
        expect(
          StudioSurfaceStyle.clay.cardRadius,
          greaterThan(StudioSurfaceStyle.standard.cardRadius),
        );

        final tempDir = await Directory.systemTemp.createTemp('sc_surface_');
        try {
          final service = SettingsService(baseDirectory: tempDir);
          await service.save(const AppSettings(surfaceStyle: 'clay'));
          final loaded = await service.load();
          expect(loaded.surfaceStyle, 'clay');
        } finally {
          await tempDir.delete(recursive: true);
        }
      },
    );
  });
}
