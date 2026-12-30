import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/features/ai_models/models/voice_language.dart';
import 'package:noa/features/programs/providers/live_captions_live_provider.dart';
import 'package:noa/features/programs/services/captions/caption_translator.dart';
import 'package:noa/features/programs/simple/components/node_models.dart';
import 'package:noa/features/programs/simple/constants/node_output_keys.dart';
import 'package:noa/features/programs/utils/node_execute_type.dart';
import 'package:noa/services/captions/captions_halo_sender.dart';
import 'package:noa/services/captions/captions_screen.dart';
import 'package:noa/services/halo_device_bus.dart';
import 'package:noa/services/teleprompter/teleprompter_layout.dart';

void main() {
  final m3 = TeleprompterGeometry.of(fontPx: 16, rows: 3);

  group('CaptionsScreen', () {
    test('wraps at the column limit and splits long words', () {
      expect(CaptionsScreen.wrap('the quick brown fox jumps', 12), [
        'the quick',
        'brown fox',
        'jumps',
      ]);
      expect(CaptionsScreen.wrap('supercalifragilistic ok', 8), [
        'supercal',
        'ifragili',
        'stic ok',
      ]);
    });

    test('folds to ASCII and drops scripts Halo cannot draw', () {
      expect(CaptionsScreen.wrap('caf\u00E9 \u65E5\u672C ok', 12), ['cafe ok']);
      expect(CaptionsScreen.wrap('\u65E5\u672C\u8A9E', 12), isEmpty);
    });

    test('words Halo cannot draw show the working mark, not a lone "?"', () {
      final lines = CaptionsScreen.build(
        const [
          CaptionText(CaptionLineKind.done, 'Good morning'),
          // Hindi folds to its "?" only.
          CaptionText(CaptionLineKind.inProgress, '\u0915\u094D\u092F\u093E?'),
          CaptionText(CaptionLineKind.inProgress, '\u0939\u093E\u0901'),
          CaptionText(
            CaptionLineKind.original,
            '\u0928\u092E\u0938\u094D\u0924\u0947',
          ),
        ],
        m3,
        working: 'Translating...',
      );
      expect(lines, const [
        CaptionLine(CaptionLineKind.done, 'Good morning'),
        CaptionLine(CaptionLineKind.inProgress, 'Translating...'),
      ]);
    });

    test('without a working mark undrawable words are left out', () {
      final lines = CaptionsScreen.build(const [
        CaptionText(CaptionLineKind.inProgress, '\u0915\u094D\u092F\u093E?'),
      ], m3);
      expect(lines, isEmpty);
    });

    test('keeps only the newest rows, in progress last', () {
      final lines = CaptionsScreen.build(const [
        CaptionText(CaptionLineKind.done, 'one two three four five six seven'),
        CaptionText(CaptionLineKind.inProgress, 'and then'),
      ], m3);
      expect(lines.length, 3);
      expect(
        lines.last,
        const CaptionLine(CaptionLineKind.inProgress, 'and then'),
      );
      expect(lines.first.kind, CaptionLineKind.done);
    });
  });

  group('CaptionsHaloWire', () {
    test('screen payload carries the block and each line with its kind', () {
      final bytes = CaptionsHaloWire.screen(m3, const [
        CaptionLine(CaptionLineKind.done, 'Hi'),
        CaptionLine(CaptionLineKind.original, 'Ola'),
      ]);
      expect(bytes.sublist(0, 7), [
        16,
        m3.x,
        m3.y,
        m3.width,
        m3.height,
        m3.lineHeight,
        2,
      ]);
      expect(bytes.sublist(7), [
        0,
        2,
        ...'Hi'.codeUnits,
        2,
        3,
        ...'Ola'.codeUnits,
      ]);
      expect(CaptionsHaloWire.leave().first, 0);
    });

    test('the flag is light display traffic', () {
      expect(
        HaloDeviceBus.trafficClassForFlag(
          DeviceProtocolFlags.captionsScreenFlag,
        ),
        BleTrafficClass.displayLight,
      );
    });
  });

  group('CaptionsHaloSender', () {
    test('sends only the newest screen while a write is in flight', () async {
      final sent = <int>[];
      var gate = Completer<void>();
      final sender = CaptionsHaloSender((flag, payload) async {
        sent.add(payload[6]);
        await gate.future;
        return true;
      }, m3);
      sender.show(const [CaptionLine(CaptionLineKind.done, 'a')]);
      sender.show(const [
        CaptionLine(CaptionLineKind.done, 'a'),
        CaptionLine(CaptionLineKind.done, 'b'),
      ]);
      sender.show(const [
        CaptionLine(CaptionLineKind.done, 'a'),
        CaptionLine(CaptionLineKind.done, 'b'),
        CaptionLine(CaptionLineKind.done, 'c'),
      ]);
      await Future<void>.delayed(Duration.zero);
      gate.complete();
      gate = Completer<void>()..complete();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(sent, [1, 3]);
    });

    test('an unchanged screen is not sent again', () async {
      var writes = 0;
      final sender = CaptionsHaloSender((flag, payload) async {
        writes++;
        return true;
      }, m3);
      const lines = [CaptionLine(CaptionLineKind.done, 'same')];
      sender.show(lines);
      await Future<void>.delayed(Duration.zero);
      sender.show(const [CaptionLine(CaptionLineKind.done, 'same')]);
      await Future<void>.delayed(Duration.zero);
      expect(writes, 1);
    });
  });

  group('CaptionTranslator', () {
    test('keeps spoken order when a later sentence returns first', () async {
      final replies = <int, Completer<String>>{};
      final translator = CaptionTranslator(
        translate: (text, seq) => (replies[seq] = Completer<String>()).future,
        onChanged: () {},
      );
      translator.add('one');
      translator.add('two');
      await Future<void>.delayed(Duration.zero);
      replies[2]!.complete('dos');
      await Future<void>.delayed(Duration.zero);
      expect(translator.inOrder.map((e) => e.source), ['one']);
      replies[1]!.complete('uno');
      await Future<void>.delayed(Duration.zero);
      expect(translator.inOrder.map((e) => e.translation), ['uno', 'dos']);
      expect(translator.translatedText, 'uno dos');
    });

    test('a failed sentence shows its original and the rest go on', () async {
      final translator = CaptionTranslator(
        translate: (text, seq) async =>
            seq == 1 ? throw Exception('offline') : 'b',
        onChanged: () {},
      );
      translator.add('a');
      translator.add('x');
      await Future<void>.delayed(Duration.zero);
      expect(translator.entries.first.failed, isTrue);
      expect(translator.translatedText, 'a b');
    });

    test('blank sentences are skipped', () {
      final translator = CaptionTranslator(
        translate: (text, seq) async => text,
        onChanged: () {},
      );
      translator.add('   ');
      expect(translator.entries, isEmpty);
    });
  });

  group('Live Captions and Live Translator nodes', () {
    test('are registered node types with configs and palette entries', () {
      for (final type in [
        NodeTypeIds.liveCaptions,
        NodeTypeIds.liveTranslator,
      ]) {
        expect(ProgramConstants.isCanonicalType(type), isTrue);
        expect(NodeConfigRegistry.getConfig(type), isNotNull);
        expect(NodeExecuteType.producesTextOutput(type), isTrue);
        final info = NodeDisplayRegistry.getNodeInfo(type)!;
        expect(info.description, contains('Hold the Halo'));
      }
      expect(
        NodeDisplayRegistry.getNodeInfo(NodeTypeIds.liveCaptions)!.outputKeys,
        contains(NodeOutputKeys.wordCount),
      );
      expect(
        NodeDisplayRegistry.getNodeInfo(NodeTypeIds.liveTranslator)!
            .primaryOutputKey,
        NodeOutputKeys.translation,
      );
    });

    test('config rules match the backend values', () {
      bool ok(String type, String field, Object value) =>
          NodeConfigRegistry.getConfig(type)!.validationConstraints[field]!
              .every((c) => c.validate(value));
      expect(
        ok(NodeTypeIds.liveCaptions, NodeFieldKeys.idleSeconds, 120),
        isTrue,
      );
      expect(
        ok(NodeTypeIds.liveCaptions, NodeFieldKeys.idleSeconds, 10),
        isFalse,
      );
      expect(
        ok(NodeTypeIds.liveTranslator, NodeFieldKeys.engine, 'cloud'),
        isTrue,
      );
      expect(
        ok(NodeTypeIds.liveTranslator, NodeFieldKeys.engine, 'magic'),
        isFalse,
      );
      final translator = NodeConfigRegistry.getConfig(
        NodeTypeIds.liveTranslator,
      )!;
      expect(translator.optionalFields, contains(NodeFieldKeys.targetLanguage));
      expect(
        translator.optionalFields,
        isNot(contains(NodeFieldKeys.language)),
      );
      expect(TranslationEngine.fromValue('nope'), TranslationEngine.auto);
    });

    test('live state keeps entries, countdown and notice', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final live = container.read(liveCaptionsLiveProvider.notifier);
      live.start(const LiveCaptionsLiveState(translator: true, onHalo: false));
      live.show(
        entries: const [LiveCaptionEntry(source: 'hola', translation: 'hi')],
        inProgress: 'que',
      );
      live.setClosingIn(9);
      live.setNotice('x');
      final state = container.read(liveCaptionsLiveProvider)!;
      expect(state.entries.single.translation, 'hi');
      expect(
        (state.inProgress, state.closingIn, state.notice),
        ('que', 9, 'x'),
      );
      live.setClosingIn(null);
      expect(container.read(liveCaptionsLiveProvider)!.closingIn, isNull);
    });
  });

  group('backend-written configs', () {
    test('a language speech-to-text does not offer reads as not set', () {
      expect(VoiceLanguage.fromCode('ES'), VoiceLanguage.spanish);
      expect(VoiceLanguage.fromCode(' pt-br '), VoiceLanguage.portuguese);
      expect(VoiceLanguage.fromCode('zh_Hans'), VoiceLanguage.chinese);
      expect(VoiceLanguage.fromCode('ar'), isNull);
      expect(VoiceLanguage.fromCode('auto'), isNull);
      expect(VoiceLanguage.fromCode(null), isNull);
    });

    test('a long run without a sentence end is sent in pieces', () {
      final sent = <String>[];
      final translator = CaptionTranslator(
        translate: (text, seq) async {
          sent.add(text);
          return text;
        },
        onChanged: () {},
      );
      final words = List.filled(400, 'word').join(' ');
      translator.add(words);
      expect(sent, hasLength(2));
      expect(sent.every((t) => t.length <= CaptionTranslator.maxChars), isTrue);
      expect(sent.join(' '), words);
    });
  });
}
