import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/overlay_gate.dart';

void main() {
  group('decideOverlayOpen', () {
    test('nothing open → open, whoever asks', () {
      for (final source in OverlayOpenSource.values) {
        expect(
          decideOverlayOpen(
            active: ActiveOverlayKind.none,
            activeBusy: false,
            requested: ActiveOverlayKind.evolution,
            source: source,
          ),
          OverlayGateDecision.open,
        );
      }
    });

    test('same kind already up → alreadyOpen, even when busy', () {
      expect(
        decideOverlayOpen(
          active: ActiveOverlayKind.encounter,
          activeBusy: true,
          requested: ActiveOverlayKind.encounter,
          source: OverlayOpenSource.auto,
        ),
        OverlayGateDecision.alreadyOpen,
      );
    });

    test('idle overlay open → replace', () {
      expect(
        decideOverlayOpen(
          active: ActiveOverlayKind.genesis,
          activeBusy: false,
          requested: ActiveOverlayKind.evolution,
          source: OverlayOpenSource.auto,
        ),
        OverlayGateDecision.replace,
      );
    });

    test('busy overlay: a signal queues, a tap asks', () {
      expect(
        decideOverlayOpen(
          active: ActiveOverlayKind.encounter,
          activeBusy: true,
          requested: ActiveOverlayKind.evolution,
          source: OverlayOpenSource.auto,
        ),
        OverlayGateDecision.queue,
      );
      expect(
        decideOverlayOpen(
          active: ActiveOverlayKind.encounter,
          activeBusy: true,
          requested: ActiveOverlayKind.evolution,
          source: OverlayOpenSource.userTap,
        ),
        OverlayGateDecision.askLeave,
      );
    });
  });
}
