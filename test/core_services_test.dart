import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mp3_toolbox/core/models/task_session.dart';
import 'package:mp3_toolbox/core/services/binary_locator.dart';
import 'package:mp3_toolbox/core/services/ffmpeg_service.dart';
import 'package:mp3_toolbox/core/services/session_service.dart';
import 'package:mp3_toolbox/core/utils/natural_sort.dart';
import 'package:mp3_toolbox/core/utils/path_utils.dart';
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
      // 每個片段 1.4 秒，3 個片段合計 4.2 秒（若各自四捨五入會錯算成 3 秒）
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
      );

      expect(args, containsAllInOrder(<String>['-map_metadata', '0']));
      expect(args, containsAllInOrder(<String>['-map', '0:a:0']));
      expect(args, containsAllInOrder(<String>['-map', '0:v?']));
      expect(args, containsAllInOrder(<String>['-c:v', 'copy']));
    });

    test('concat list escapes single quotes and encodes UTF-8 without BOM', () {
      final content = FfmpegService.buildConcatListContent(<String>[
        "/music/It's a Test.mp3",
        '/music/02_主題.mp3',
      ]);

      expect(content, contains(r"file '/music/It'\''s a Test.mp3'"));
      expect(content, contains("file '/music/02_主題.mp3'"));

      final bytes = utf8.encode(content);
      // 確認沒有 UTF-8 BOM (0xEF 0xBB 0xBF)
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
