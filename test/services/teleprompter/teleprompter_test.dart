import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/services/halo_device_bus.dart';
import 'package:noa/services/teleprompter/teleprompter_aligner.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/features/programs/providers/teleprompter_live_provider.dart';
import 'package:noa/features/programs/simple/components/node_models.dart';
import 'package:noa/features/programs/simple/constants/node_output_keys.dart';
import 'package:noa/features/programs/utils/node_execute_type.dart';
import 'package:noa/services/teleprompter/teleprompter_cursor.dart';
import 'package:noa/services/teleprompter/teleprompter_halo_sender.dart';
import 'package:noa/services/teleprompter/teleprompter_layout.dart';
import 'package:noa/services/teleprompter/teleprompter_script.dart';

const _script =
    'Good morning everyone, and thank you for coming. Today I want to talk '
    'about something simple: how small habits change a whole year. When we '
    'started this project, nobody believed a pair of glasses could help.';

void main() {
  group('TeleprompterScript', () {
    test('folds to ASCII Halo can draw and keeps the word list in step', () {
      final s = TeleprompterScript.parse(
        'It\u2019s  \u201Cr\u00E9sum\u00E9\u201D \u2014 done\u2026\n\u65E5\u672C ok',
      );
      expect(s.words, ["It's", '"resume"', '-', 'done...', 'ok']);
      expect(s.text, 'It\'s "resume" - done... ok');
      expect(s.keys, ['its', 'resume', '', 'done', 'ok']);
      expect(s.text.codeUnits.every((c) => c >= 0x20 && c <= 0x7E), isTrue);
    });

    test('caps the word count', () {
      final s = TeleprompterScript.parse('a b c d e', maxWords: 3);
      expect(s.words, ['a', 'b', 'c']);
    });
  });

  group('TeleprompterAligner', () {
    late TeleprompterScript script;
    late TeleprompterAligner aligner;

    setUp(() {
      script = TeleprompterScript.parse(_script);
      aligner = TeleprompterAligner(script);
    });

    test('follows a growing transcript word by word', () {
      expect(aligner.update('Good morning')?.read, 2);
      expect(aligner.update('Good morning everyone and')?.read, 4);
      expect(aligner.update('Good morning everyone and thank you')?.read, 6);
    });

    test('takes a half-heard last word and Whisper punctuation', () {
      aligner.update('Good morning, everyone.');
      final hit = aligner.update(
        'Good morning, everyone. And thank you for com',
      );
      expect(hit?.read, 8);
    });

    test('rides over a mis-heard word', () {
      aligner.update('Good morning everyone and thank you for coming');
      expect(aligner.read, 8);
      final hit = aligner.update(
        'for coming today I want to tork about something',
      );
      expect(hit?.read, script.words.indexOf('something') + 1);
    });

    test('one stray word does not move it', () {
      aligner.update('Good morning everyone');
      expect(aligner.update('Good morning everyone um'), isNull);
      expect(aligner.read, 3);
    });

    test('a skip inside the window moves straight there', () {
      aligner.update('Good morning everyone and thank you for coming');
      final hit = aligner.update('nobody believed a pair of glasses');
      expect(hit?.searchedAll, isFalse);
      expect(hit?.read, greaterThan(script.words.indexOf('nobody')));
    });

    test('finds the reader again after a long skip', () {
      final long = TeleprompterScript.parse(
        '${List.generate(40, (i) => 'filler$i').join(' ')} '
        'the quick brown fox jumps over',
      );
      final far = TeleprompterAligner(long);
      TeleprompterAlignment? hit;
      for (var i = 0; i < TeleprompterAligner.missesBeforeSearch; i++) {
        hit = far.update('the quick brown fox jumps over');
        if (i < TeleprompterAligner.missesBeforeSearch - 1) {
          expect(hit, isNull);
        }
      }
      expect(hit?.searchedAll, isTrue);
      expect(hit?.read, long.length);
    });

    test('does not jump far back on a repeated phrase', () {
      aligner.update(
        'Good morning everyone and thank you for coming Today I want to talk '
        'about something simple how small habits',
      );
      final before = aligner.read;
      expect(aligner.update('Good morning everyone'), isNull);
      expect(aligner.read, before);
    });
  });

  group('TeleprompterCursor', () {
    TeleprompterCursor voice({double wps = 2, double lead = 2, int hang = 0}) {
      return TeleprompterCursor(
        wordCount: 100,
        mode: TeleprompterMode.voice,
        wordsPerSecond: wps,
        leadWords: lead,
        hangoverMs: hang,
      );
    }

    test('voice moves it at pace, capped by the lead past confirmed', () {
      final c = voice();
      for (var i = 0; i < 12; i++) {
        c.onVad(voiced: true, frameMs: 100);
      }
      expect(c.position, 2);
      expect(c.currentWord, 3);
    });

    test('by default it stops on the first silent frame', () {
      final c = voice(lead: 10);
      c.onVad(voiced: true, frameMs: 500);
      final atPause = c.position;
      c.onVad(voiced: false, frameMs: 32);
      expect(c.position, atPause);
    });

    test('silence stops it after a set hangover', () {
      final c = voice(lead: 10, hang: 200);
      c.onVad(voiced: true, frameMs: 500);
      final atPause = c.position;
      for (var i = 0; i < 10; i++) {
        c.onVad(voiced: false, frameMs: 100);
      }
      expect(c.position, closeTo(atPause + 0.4, 1e-9));
    });

    test('a confirm snaps forward and pulls an over-run back', () {
      final c = voice();
      expect(c.onConfirmed(5), isTrue);
      expect(c.position, 5);
      c.position = 9;
      c.onConfirmed(6);
      expect(c.position, 8);
      expect(c.lastCorrection, 3);
    });

    test('learns the pace from confirmed words over voiced time', () {
      final c = voice(lead: 100);
      for (var i = 0; i < 20; i++) {
        c.onVad(voiced: true, frameMs: 100);
      }
      c.onConfirmed(6);
      expect(c.wordsPerSecond, closeTo(2 * 0.7 + 3 * 0.3, 1e-9));
    });

    test('pace ticks to the end, and pause freezes it', () {
      final c = TeleprompterCursor(
        wordCount: 4,
        mode: TeleprompterMode.pace,
        wordsPerSecond: 2,
      );
      c.onTick(1000);
      expect(c.currentWord, 3);
      c.paused = true;
      expect(c.onTick(5000), isFalse);
      expect(c.currentWord, 3);
      c.paused = false;
      c.onTick(5000);
      expect(c.finished, isTrue);
      expect(c.currentWord, 5);
      expect(c.wordsRead, 4);
    });

    test('tap only moves on jumpTo; voice ignores ticks', () {
      final tap = TeleprompterCursor(wordCount: 20, mode: TeleprompterMode.tap);
      expect(tap.onTick(10000), isFalse);
      expect(tap.onVad(voiced: true, frameMs: 1000), isFalse);
      expect(tap.jumpTo(6), isTrue);
      expect(tap.currentWord, 7);
      final v = voice();
      expect(v.onTick(10000), isFalse);
      v.jumpTo(10);
      expect(v.confirmed, 10);
    });
  });

  group('TeleprompterGeometry', () {
    test('every size keeps its block inside the battery ring', () {
      for (final font in TeleprompterGeometry.fontSizes) {
        for (var rows = 2; rows <= TeleprompterGeometry.maxRows(font); rows++) {
          final g = TeleprompterGeometry.of(fontPx: font, rows: rows);
          final dx = g.width / 2;
          final dy = g.height / 2;
          expect(
            dx * dx + dy * dy <= 110 * 110,
            isTrue,
            reason: '$font px x $rows rows: ${g.width}x${g.height}',
          );
          expect(g.cols, greaterThanOrEqualTo(4));
        }
      }
    });

    test('known sizes', () {
      final m = TeleprompterGeometry.of(fontPx: 16, rows: 4);
      expect((m.cols, m.lineHeight, m.x, m.y), (12, 20, 32, 88));
      expect(TeleprompterGeometry.of(fontPx: 8, rows: 6).cols, 24);
      expect(TeleprompterGeometry.of(fontPx: 24, rows: 3).cols, 8);
      expect(TeleprompterGeometry.of(fontPx: 32, rows: 3).cols, 5);
    });

    test('unknown size and rows fall back and clamp', () {
      expect(TeleprompterGeometry.normalizeFont(12), 16);
      expect(TeleprompterGeometry.normalizeFont(null), 16);
      expect(TeleprompterGeometry.clampRows(32, 8), 3);
      expect(TeleprompterGeometry.clampRows(8, 1), 2);
      expect(TeleprompterGeometry.clampRows(16, null), 4);
    });
  });

  group('TeleprompterLayout', () {
    final g16 = TeleprompterGeometry.of(fontPx: 16, rows: 4);

    test('wraps words like the Lua view', () {
      final words = TeleprompterScript.parse(
        'Good morning everyone and thank you for coming today I want to talk',
      ).words;
      final layout = TeleprompterLayout.of(words, g16);
      String at(int word) {
        final p = layout.pieces.firstWhere((p) => p.word == word);
        return '${p.text}@${p.line}:${p.col}';
      }

      expect(at(0), 'Good@1:0');
      expect(at(1), 'morning@1:5');
      expect(at(2), 'everyone@2:0');
      expect(at(3), 'and@2:9');
      expect(layout.lineCount, 6);
    });

    test('splits a word longer than a line over lines', () {
      final g = TeleprompterGeometry.of(fontPx: 32, rows: 3);
      final layout = TeleprompterLayout.of(['a', 'presentation', 'ok'], g);
      final pieces = layout.pieces.map((p) => '${p.word}:${p.text}@${p.line}');
      expect(pieces, ['0:a@1', '1:prese@2', '1:ntati@3', '1:on@4', '2:ok@4']);
    });

    test('scrolls with the current word on the second row', () {
      final words = List.generate(60, (i) => 'w$i');
      final layout = TeleprompterLayout.of(words, g16);
      expect(layout.topFor(1), 1);
      final line = layout.lineOf(30);
      expect(layout.topFor(31), line - 1);
      expect(layout.topFor(61), layout.lineCount - 3);
    });

    test('next line start, and the end on the last line', () {
      final words = List.generate(30, (i) => 'w$i');
      final layout = TeleprompterLayout.of(words, g16);
      final second = layout.pieces.firstWhere((p) => p.line == 2).word;
      expect(layout.nextLineStart(1, words.length), second);
      expect(layout.nextLineStart(words.length, words.length), words.length);
    });
  });

  group('Teleprompter node', () {
    test('is a registered node type with its config and palette entry', () {
      expect(NodeTypeIds.all, contains(NodeTypeIds.teleprompter));
      expect(
        ProgramConstants.isCanonicalType(NodeTypeIds.teleprompter),
        isTrue,
      );
      final config = NodeConfigRegistry.getConfig(NodeTypeIds.teleprompter);
      expect(config, isA<TeleprompterNodeConfig>());
      expect(config!.defaultValues[NodeFieldKeys.follow], 'voice');
      final info = NodeDisplayRegistry.getNodeInfo(NodeTypeIds.teleprompter)!;
      expect(info.displayName, 'Teleprompter');
      // The tour and palette show this text: button and auto-close included.
      expect(info.description, contains('hold it to finish'));
      expect(info.description, contains('after a minute'));
      expect(info.outputKeys, contains(NodeOutputKeys.transcript));
      expect(
        NodeExecuteType.producesTextOutput(NodeTypeIds.teleprompter),
        isTrue,
      );
    });

    test('config rules accept the backend values and refuse others', () {
      final rules = TeleprompterNodeConfig().validationConstraints;
      bool ok(String field, Object value) =>
          rules[field]!.every((c) => c.validate(value));
      expect(ok(NodeFieldKeys.follow, 'tap'), isTrue);
      expect(ok(NodeFieldKeys.follow, 'sing'), isFalse);
      expect(ok(NodeFieldKeys.wpm, 240), isTrue);
      expect(ok(NodeFieldKeys.wpm, 300), isFalse);
      expect(ok(NodeFieldKeys.endAction, 'keep'), isTrue);
    });

    test('live state counts down and clears', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final live = container.read(teleprompterLiveProvider.notifier);
      live.setClosingIn(5);
      expect(container.read(teleprompterLiveProvider), isNull);
      live.start(
        const TeleprompterLiveState(
          words: ['a', 'b'],
          currentWord: 1,
          mode: TeleprompterMode.voice,
          fontPx: 16,
          rows: 4,
        ),
      );
      live.setClosingIn(12);
      live.update(currentWord: 2);
      expect(container.read(teleprompterLiveProvider)!.closingIn, 12);
      expect(container.read(teleprompterLiveProvider)!.currentWord, 2);
      live.setClosingIn(null);
      expect(container.read(teleprompterLiveProvider)!.closingIn, isNull);
      live.clear();
      expect(container.read(teleprompterLiveProvider), isNull);
    });

    test('mode from config falls back to voice', () {
      expect(TeleprompterMode.fromValue('pace'), TeleprompterMode.pace);
      expect(TeleprompterMode.fromValue(null), TeleprompterMode.voice);
      expect(TeleprompterMode.fromValue('karaoke'), TeleprompterMode.voice);
    });
  });

  group('TeleprompterHaloWire', () {
    test('script and cursor payloads', () {
      final s = TeleprompterScript.parse('Hi there');
      expect(TeleprompterHaloWire.script(s, fontPx: 8, rows: 6), [
        8,
        6,
        ...'Hi there'.codeUnits,
      ]);
      expect(
        TeleprompterHaloWire.script(s, fontPx: 12, rows: 1).sublist(0, 2),
        [16, 2],
      );
      expect(
        TeleprompterHaloWire.script(s, fontPx: 32, rows: 8).sublist(0, 2),
        [32, 3],
      );
      expect(TeleprompterHaloWire.cursor(0x1234), [0x12, 0x34]);
    });

    test('new flags use display traffic classes', () {
      expect(
        HaloDeviceBus.trafficClassForFlag(
          DeviceProtocolFlags.teleprompterScriptFlag,
        ),
        BleTrafficClass.displayHeavy,
      );
      expect(
        HaloDeviceBus.trafficClassForFlag(
          DeviceProtocolFlags.teleprompterCursorFlag,
        ),
        BleTrafficClass.displayLight,
      );
    });
  });

  group('TeleprompterHaloSender', () {
    test('coalesces moves while a write is in flight', () async {
      final writes = <int>[];
      var gate = Completer<void>();
      final sender = TeleprompterHaloSender((flag, payload) async {
        if (flag == DeviceProtocolFlags.teleprompterCursorFlag) {
          writes.add(payload[0] << 8 | payload[1]);
          await gate.future;
        }
        return true;
      });
      sender.setWord(1);
      sender.setWord(2);
      sender.setWord(3);
      await Future<void>.delayed(Duration.zero);
      gate.complete();
      gate = Completer<void>()..complete();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(writes, [1, 3]);
    });

    test('retries the newest word after the bus skips', () async {
      final writes = <int>[];
      var skip = true;
      final sender = TeleprompterHaloSender((flag, Uint8List payload) async {
        writes.add(payload[1]);
        if (skip) {
          skip = false;
          return false;
        }
        return true;
      });
      sender.setWord(4);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(writes, [4, 4]);
      expect(sender.skipped, 1);
      expect(sender.sent, 1);
    });
  });
}
