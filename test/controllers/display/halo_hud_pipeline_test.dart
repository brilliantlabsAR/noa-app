import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/display/display_background_gate.dart';
import 'package:noa/controllers/display/halo_display_kind.dart';
import 'package:noa/controllers/display/halo_hud_coalesce.dart';
import 'package:noa/controllers/display/halo_idle_chrome.dart';
import 'package:noa/controllers/display/hud_text_wrap.dart';
import 'package:noa/controllers/display/tx_hud_chrome.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/constants/speaker_id_constants.dart';
import 'package:noa/services/halo_device_bus.dart';

void main() {
  group('HudTextWrap', () {
    test('wraps at 182×10 Halo body (18 cols, cap 8 lines)', () {
      expect(
        HudTextWrap.maxColsFor(width: HudTextWrap.textBodyWidth, charW: 10),
        18,
      );
      expect(
        HudTextWrap.maxLinesFor(height: HudTextWrap.textBodyHeight, charH: 10),
        8,
      );
    });

    test('smaller cell fits more columns', () {
      expect(
        HudTextWrap.maxColsFor(width: HudTextWrap.textBodyWidth, charW: 9),
        20,
      );
    });

    test('centers with 8px glyphs at default cell 10 (not left-biased)', () {
      const boxX = 37;
      const boxW = 182;
      const chars = 13;
      final x = HudTextWrap.centeredLineX(
        boxX: boxX,
        boxW: boxW,
        charCount: chars,
      );
      expect(x, boxX + ((boxW - chars * 8) ~/ 2));
      final cellBased = boxX + ((boxW - chars * 10) ~/ 2);
      expect(x, greaterThan(cellBased));
    });

    test('word-wraps and clips overflow with ellipsis', () {
      const cols = 8;
      const lines = 2;
      final wrapped = HudTextWrap.wrap(
        'hello there wonderful world',
        maxCols: cols,
        maxLines: lines,
      );
      expect(wrapped.length, 2);
      expect(wrapped.last.endsWith('…'), isTrue);
      expect(wrapped.last.length, lessThanOrEqualTo(cols));
    });
  });

  group('HaloIdleChrome', () {
    test('hybrid idle is empty body + capturing pulse flag', () {
      final hud = HaloIdleChrome.capturing(
        showListeningHint: true,
        capturingDot: true,
      );
      expect(hud.text, isEmpty);
      expect(hud.capturingDot, isTrue);
      expect(hud.kind, HaloDisplayKind.idleChrome);
    });

    test('cloud idle is empty + capturing pulse flag', () {
      final hud = HaloIdleChrome.capturing(
        showListeningHint: false,
        capturingDot: true,
      );
      expect(hud.text, isEmpty);
      expect(hud.capturingDot, isTrue);
      expect(hud.kind, HaloDisplayKind.idleChrome);
    });

    test('status and speech kinds clear the capturing pulse flag', () {
      final status = HaloIdleChrome.status('Listening...');
      expect(status.capturingDot, isFalse);
      expect(status.kind, HaloDisplayKind.statusText);
      expect(status.text, 'Listening...');
      expect(status.persist, isFalse);
    });

    test('model-load status persists until the next HUD', () {
      final status = HaloIdleChrome.status('Loading STT...', persist: true);
      expect(status.persist, isTrue);
      expect(status.capturingDot, isFalse);
      expect(status.text, 'Loading STT...');
    });

    test('enrollment phrase is not the empty capturing idle', () {
      for (var take = 1; take <= 5; take++) {
        final haloText =
            'Take $take of ${SpeakerIdConstants.enrollmentTakeCountMin}\n'
            '${SpeakerIdConstants.displayPromptForTake(take)}';
        expect(HaloIdleChrome.isCapturingIdleHint(haloText), isFalse);
      }
      expect(
        HaloIdleChrome.isCapturingIdleHint(
          InteractionConstants.listeningPrompt,
        ),
        isTrue,
      );
    });
  });

  group('HaloDisplayKind', () {
    test('idleChrome and statusText share TextLayout code (no SET_LAYOUT)', () {
      expect(
        HaloDisplayKind.idleChrome.layoutCode,
        HaloDisplayKind.statusText.layoutCode,
      );
      expect(HaloDisplayKind.idleChrome.isTextLayout, isTrue);
      expect(HaloDisplayKind.statusText.isTextLayout, isTrue);
      expect(HaloDisplayKind.speech.layoutCode, 2);
    });
  });

  group('HaloHudCoalesce', () {
    test('keeps the latest HUD and supersedes earlier generations', () {
      final coalesce = HaloHudCoalesce();
      final first = HaloIdleChrome.status('idle...');
      final second = HaloIdleChrome.status('joining...');
      final latest = HaloIdleChrome.capturing(
        showListeningHint: true,
        capturingDot: true,
      );
      final g1 = coalesce.submit(first);
      final g2 = coalesce.submit(second);
      final g3 = coalesce.submit(latest);
      expect(coalesce.takeIfCurrent(g1), isNull);
      expect(coalesce.takeIfCurrent(g2), isNull);
      expect(coalesce.takeIfCurrent(g3)?.text, latest.text);
    });
  });

  group('TxHudChrome', () {
    test('packs capturingDot then UTF-8; pulse idle is a single flag byte', () {
      final packed = TxHudChrome.pack(capturingDot: true, text: 'Say Hey Noa');
      expect(packed[0], 1);
      expect(String.fromCharCodes(packed.sublist(1)), 'Say Hey Noa');
      final pulse = TxHudChrome.pack(capturingDot: true, text: '');
      expect(pulse.toList(), [1]);
      final empty = TxHudChrome.pack(capturingDot: false, text: '');
      expect(empty.toList(), [0]);
    });
  });

  group('HUD BLE class', () {
    test('0x71 lightStatusFlag is displayLight', () {
      expect(
        HaloDeviceBus.trafficClassForFlag(0x71),
        BleTrafficClass.displayLight,
      );
    });

    test('background gate still blocks only heavy ISB, not HUD', () {
      expect(
        DisplayBackgroundGate.allowsHeavyRaster(isForeground: false),
        isFalse,
      );
      expect(
        DisplayBackgroundGate.allowsHeavyRaster(isForeground: true),
        isTrue,
      );
    });
  });
}
