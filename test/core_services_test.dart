import 'dart:convert';
import 'dart:io';

import 'package:chinese_codec/chinese_codec.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mp3_toolbox/app/theme.dart';
import 'package:mp3_toolbox/core/models/app_settings.dart';
import 'package:mp3_toolbox/core/models/task_session.dart';
import 'package:mp3_toolbox/core/services/binary_locator.dart';
import 'package:mp3_toolbox/core/services/ffmpeg_service.dart';
import 'package:mp3_toolbox/core/services/session_service.dart';
import 'package:mp3_toolbox/core/utils/natural_sort.dart';
import 'package:mp3_toolbox/core/utils/path_utils.dart';
import 'package:mp3_toolbox/core/utils/text_encoding_fixer.dart';
import 'package:mp3_toolbox/core/utils/time_formatter.dart';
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
  });

  group('TextEncodingFixer & S2T', () {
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
    test(
      'provides 10 distinct themes and persists AppSettings atomically',
      () async {
        expect(kStudioThemes.length, 10);
        expect(kStudioThemes.map((t) => t.id).toSet().length, 10);

        final tempDir = await Directory.systemTemp.createTemp('sc_settings_');
        try {
          final service = SettingsService(baseDirectory: tempDir);
          const input = AppSettings(
            themeId: 'nord_frost',
            uiFontSize: 15.0,
            customFfmpegDir: '/opt/ffmpeg/bin',
            autoConvertS2T: true,
            minimizeToTrayOnClose: true,
          );
          await service.save(input);
          final loaded = await service.load();
          expect(loaded.themeId, 'nord_frost');
          expect(loaded.uiFontSize, 15.0);
          expect(loaded.customFfmpegDir, '/opt/ffmpeg/bin');
          expect(loaded.autoConvertS2T, isTrue);
          expect(loaded.minimizeToTrayOnClose, isTrue);
        } finally {
          await tempDir.delete(recursive: true);
        }
      },
    );
  });

  group('PathUtils safeRenameFile', () {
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
}
